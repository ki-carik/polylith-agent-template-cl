(defpackage #:{{top_ns}}.fetch.core
  (:use #:cl)
  (:documentation "Implementation of the fetch component. It speaks HTTP itself, as an HTTP library
looks the host up again when it connects, after its address was checked."))

(in-package #:{{top_ns}}.fetch.core)

(defparameter *max-octets* (* 1024 1024) "The most that is read of one answer, its headers included.")
(defparameter *max-seconds* 10 "The longest one fetch may take, redirects included.")
(defparameter *max-redirects* 3 "How often an answer may send us on.")

(define-condition fetch-refused (error)
  ((reason :initarg :reason :reader fetch-refused-reason))
  (:documentation "An address was not fetched; its reason is a text of ours that users may read.")
  (:report (lambda (c stream) (format stream "Not fetched: ~a." (fetch-refused-reason c)))))

(defun refuse (reason)
  (error 'fetch-refused :reason reason))

(defparameter *not-public*
  '((8 0) (8 10) (10 100 64) (8 127) (16 169 254) (12 172 16) (24 192 0 0) (24 192 0 2)
    (24 192 88 99) (16 192 168) (15 198 18) (24 198 51 100) (24 203 0 113) (4 224) (4 240))
  "IPv4 networks that are not on the public internet: (prefix-bits octet...).")

(defparameter *not-public-6*
  '((23 #x20 #x01 0) (32 #x20 #x01 #x0d #xb8) (16 #x20 #x02) (20 #x3f #xff 0))
  "The same inside 2000::/3, the only part of IPv6 that is public.")

(defun in-network-p (address bits &rest network)
  (flet ((prefix (octets)
           (let ((n 0))
             (dotimes (i (length address) (ash n (- bits (* 8 (length address)))))
               (setf n (+ (* 256 n) (if (< i (length octets)) (elt octets i) 0)))))))
    (= (prefix address) (prefix network))))

(defun public-address-p (address)
  "True when ADDRESS, the 4 or 16 octets of an IP address, is on the public internet."
  (flet ((in-any-p (networks)
           (some (lambda (network) (apply #'in-network-p address network)) networks)))
    (case (length address)
      (4 (not (in-any-p *not-public*)))
      (16 (and (in-network-p address 3 #x20) (not (in-any-p *not-public-6*)))))))

(defun check-url (url resolve)
  "The parsed URL and a public address of its host. Refuses anything but https on its usual port,
and a host with even one address that is not public."
  (let* ((uri (or (and (every (lambda (char) (char< #\Space char #\Rubout)) url)
                       (ignore-errors (quri:uri url)))
                  (refuse "not a web address")))
         (host (quri:uri-host uri)))
    (unless (and (equal (quri:uri-scheme uri) "https") host (eql (quri:uri-port uri) 443))
      (refuse "only https addresses on the usual port are fetched"))
    (let ((addresses (ignore-errors (funcall resolve host))))
      (unless addresses (refuse "the host is unknown"))
      (unless (every #'public-address-p addresses) (refuse "the host is not public"))
      (values uri (first addresses)))))

(defun connect (host address)
  "A TLS stream to ADDRESS, the one that was checked: looking HOST up again could give another.
The certificate must be valid and for HOST."
  (let ((stream (usocket:socket-stream
                 (usocket:socket-connect address 443 :element-type '(unsigned-byte 8)
                                                     #-ecl :timeout #-ecl *max-seconds*)))
        (secure nil))
    (cl+ssl:ensure-initialized)
    (unwind-protect
         (cl+ssl:with-global-context ((cl+ssl:make-context :verify-mode cl+ssl:+ssl-verify-peer+
                                                           :verify-location :default)
                                      :auto-free-p t)
           (setf secure (cl+ssl:make-ssl-client-stream stream :hostname host :verify :required)))
      ;; A handshake that fails leaves the connection open, and strangers can make it fail.
      (unless secure (close stream :abort t)))))

(defun send-request (stream uri)
  (let ((crlf (coerce '(#\Return #\Newline) 'string)))
    (write-sequence
     (babel:string-to-octets
      (format nil "GET ~a~@[?~a~] HTTP/1.1~aHost: ~a~aAccept-Encoding: identity~aConnection: close~a~a"
              (or (quri:uri-path uri) "/") (quri:uri-query uri)
              crlf (quri:uri-host uri) crlf crlf crlf crlf)
      :encoding :us-ascii)
     stream)
    (finish-output stream)))

(defun read-answer (stream)
  "The status, the headers (an alist, names in small letters) and the octets of the body."
  (let ((room *max-octets*) (headers '()))
    (labels ((next ()
               (when (minusp (decf room)) (refuse "the answer is too big"))
               (read-byte stream nil))
             (octet () (or (next) (error "The answer ends too early.")))
             (line ()
               (with-output-to-string (line)
                 (loop for octet = (octet)
                       until (= octet 10)
                       unless (= octet 13) do (write-char (code-char octet) line))))
             (header (line)
               (let ((colon (position #\: line)))
                 (cons (string-downcase (subseq line 0 colon))
                       (string-trim " " (subseq line (1+ colon))))))
             (value (name) (cdr (assoc name headers :test #'string=)))
             (chunks ()
               (loop for size = (parse-integer (line) :radix 16 :junk-allowed t)
                     until (= size 0)
                     nconc (loop repeat size collect (octet))
                     do (line)))
             (body ()
               (cond ((value "transfer-encoding") (chunks))
                     ((value "content-length")
                      (loop repeat (parse-integer (value "content-length")) collect (octet)))
                     (t (loop for octet = (next) while octet collect octet)))))
      (let ((status (parse-integer (line) :start 9 :end 12)))
        (setf headers (loop for line = (line) until (string= line "") collect (header line)))
        (values status headers (coerce (body) '(vector (unsigned-byte 8))))))))

(defun ask (uri address connect)
  (let ((stream (funcall connect (quri:uri-host uri) address)))
    (unwind-protect (progn (send-request stream uri) (read-answer stream))
      (ignore-errors (close stream :abort t)))))

(defun follow (url resolve connect)
  (loop repeat (1+ *max-redirects*)
        do (multiple-value-bind (uri address) (check-url url resolve)
             (multiple-value-bind (status headers body) (ask uri address connect)
               (let ((location (cdr (assoc "location" headers :test #'string=))))
                 (cond ((= status 200) (return body))
                       ((and (<= 300 status 399) location)
                        (setf url (quri:render-uri (quri:merge-uris location uri))))
                       (t (refuse "the other side did not answer with a page"))))))
        finally (refuse "too many redirects")))

(defmacro within ((seconds) &body body)
  "Run BODY, but no longer than SECONDS: a server that sends one octet at a time never trips a
limit on each wait."
  #+sbcl `(sb-sys:with-deadline (:seconds ,seconds) ,@body)
  ;; An error may not leave WITH-TIMEOUT: its timer would stay, and interrupt this thread later.
  #-sbcl `(destructuring-bind (value problem)
              (bt2:with-timeout (,seconds)
                (handler-case (list (progn ,@body) nil)
                  (error (condition) (list nil condition))))
            (if problem (error problem) value)))

(defun fetch (url &key (resolve #'usocket:get-hosts-by-name) (connect #'connect))
  "The octets at URL, an https address that someone else chose. Signals FETCH-REFUSED, whose text
may be shown to users. Tests give their own RESOLVE and CONNECT."
  (check-type url string)
  (handler-case (within (*max-seconds*) (follow url resolve connect))
    (fetch-refused (condition) (error condition))
    (#+sbcl sb-sys:deadline-timeout #-sbcl bt2:timeout () (refuse "it took too long"))
    (error () (refuse "the other side could not be reached"))))
