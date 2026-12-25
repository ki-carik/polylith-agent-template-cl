(in-package #:{{top_ns}}.web.core)

(defparameter *max-body* (* 1024 1024) "The largest body of a request, in octets.")
(defparameter *body-seconds* 30 "The longest a body may take to arrive.")
(defparameter *wait-seconds* 10 "The longest the other side may send, or read, nothing.")
(defparameter *max-threads* 100 "Requests at once; each has a thread. 20 more wait, the others get a 503.")

(defclass acceptor (hunchentoot:acceptor)
  ((respond :initarg :respond :reader acceptor-respond))
  (:documentation "Hunchentoot, which calls RESPOND with each request, as described at the function
of that name."))

(defun body-size (request)
  "The octets the body of REQUEST says it has, :CHUNKED when it does not say, or NIL without one."
  (let ((size (hunchentoot:header-in :content-length request))
        (encoding (hunchentoot:header-in :transfer-encoding request)))
    (cond ((and encoding (or size (string-not-equal encoding "chunked")))
           (refuse 400 "The size of the body is not clear."))
          (encoding :chunked)
          ((null size) nil)
          ((and (plusp (length size)) (every #'digit-char-p size)) (parse-integer size))
          (t (refuse 400 "The size of the body is not clear.")))))

(defun read-octets (stream size)
  "SIZE octets of STREAM, or all when SIZE is :CHUNKED. Of what is too large, as much again is read
and thrown away, so that most senders are done and see why it was refused."
  (let ((end (+ (get-internal-real-time) (* *body-seconds* internal-time-units-per-second)))
        (body (make-array 1024 :element-type '(unsigned-byte 8) :adjustable t :fill-pointer 0))
        (count 0))
    (loop until (or (eql count size) (= count (* 2 *max-body*)))
          do (let ((octet (ignore-errors (read-byte stream nil))))
               (when (> (get-internal-real-time) end) (refuse 408 "The body took too long."))
               (unless octet (return))
               (when (< count *max-body*) (vector-push-extend octet body))
               (incf count)))
    (when (> (if (integerp size) size count) *max-body*) (refuse 413 "This is too large."))
    (when (and (integerp size) (< count size)) (refuse 400 "The body is not complete."))
    (coerce body '(simple-array (unsigned-byte 8) (*)))))

(defun read-body (request)
  "The octets of the body, or NIL."
  ;; Hunchentoot would read the body before it answers, into an array as large as the request says
  ;; it is: a few octets from a stranger could use up the memory. T tells it that this is done, and
  ;; so does a stream that somebody took.
  (setf (slot-value request 'hunchentoot:raw-post-data) t)
  (let ((size (body-size request)))
    (when size
      (setf (slot-value request 'hunchentoot:raw-post-data) nil)
      (read-octets (hunchentoot:raw-post-data :request request :want-stream t) size))))

(defun request-plist (request)
  (let* ((uri (hunchentoot:request-uri request)) (query (position #\? uri)))
    (unless (uiop:string-prefix-p "/" uri) (refuse 400 "The address cannot be read."))
    (list :method (hunchentoot:request-method request)
          :path (subseq uri 0 query)
          :query (and query (subseq uri (1+ query)))
          :headers (loop for (name . value) in (hunchentoot:headers-in request)
                         collect (cons (string-downcase name) value))
          :body (read-body request)
          :peer (hunchentoot:remote-addr request))))

(defmethod hunchentoot:acceptor-dispatch-request ((acceptor acceptor) request)
  (destructuring-bind (status headers body)
      (handler-case (funcall (acceptor-respond acceptor) (request-plist request))
        (refusal (c) (complete (text (refusal-status c) (refusal-message c)))))
    (setf (hunchentoot:return-code*) status
          (slot-value hunchentoot:*reply* 'hunchentoot:headers-out)
          (cons '(:server)              ; without a value: do not say what runs here
                (loop for (name . value) in headers
                      collect (cons (intern (string-upcase name) :keyword) value))))
    (if (stringp body) (flex:string-to-octets body :external-format :utf-8) body)))

(defun serve (respond host port)
  "Start a server at HOST and PORT that answers with the function RESPOND."
  (hunchentoot:start
   (make-instance 'acceptor
                  :respond respond :address host :port port
                  :access-log-destination nil
                  ;; One request for each connection: what is left of a refused body is never taken
                  ;; for the next request, and no idle browser holds a thread.
                  :persistent-connections-p nil
                  :read-timeout *wait-seconds* :write-timeout *wait-seconds*
                  :taskmaster (make-instance 'hunchentoot:one-thread-per-connection-taskmaster
                                             :max-thread-count *max-threads*
                                             :max-accept-count (+ *max-threads* 20)))))

(defun port (server)
  "The port SERVER listens on."
  (hunchentoot:acceptor-port server))

(defun stop (server &key (seconds 5))
  "Take no more requests, wait at most SECONDS for those that run, and close the port. Returns true
when all of them ended. Twice is fine."
  (or (not (hunchentoot:started-p server))
      (let ((thread (bt:make-thread (lambda () (hunchentoot:stop server :soft t)) :name "stop")))
        (loop repeat (* 20 seconds) while (bt:thread-alive-p thread) do (sleep 1/20))
        (not (bt:thread-alive-p thread)))))
