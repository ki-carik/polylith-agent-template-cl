;;;; A real server on a free port, asked over a socket.

(in-package #:{{top_ns}}.web-test)

(in-suite :{{top_ns}}.web)

(defvar *inside* (bt:make-semaphore) "Signalled when WAIT-HERE runs.")
(defvar *go-on* (bt:make-semaphore) "Lets WAIT-HERE end.")

(defun size-here (request)
  (web:text 200 (format nil "~a ~a ~a" (length (getf request :body)) (getf request :peer)
                        (web:header request "x-some"))))

(defun wait-here (request)
  (declare (ignore request))
  (bt:signal-semaphore *inside*)
  (bt:wait-on-semaphore *go-on* :timeout 10)
  (web:text 200 "waited"))

(defun accents (request)
  (declare (ignore request))
  (list 200 '(("Set-Cookie" . "a=1") ("Set-Cookie" . "b=2")) (string (code-char 233))))

(defparameter *served*
  '((:get "/" size-here) (:post "/" size-here) (:get "/wait" wait-here) (:get "/accents" accents)))

(defmacro with-server ((port &key (server (gensym "SERVER"))) &body body)
  `(let* ((,server (web:start :host "127.0.0.1" :port 0 :routes *served*)) (,port (web:port ,server)))
     (unwind-protect (progn ,@body)
       (web:stop ,server))))

(defun send (port lines &optional (body "") end)
  "A socket on which LINES and BODY were sent; with END nothing more will come."
  (let* ((socket (usocket:socket-connect "127.0.0.1" port :element-type '(unsigned-byte 8)))
         (stream (usocket:socket-stream socket)))
    (ignore-errors
     (write-sequence (octets (format nil "~{~a~c~c~}~c~c~a"
                                     (loop for line in lines append (list line #\Return #\Newline))
                                     #\Return #\Newline body))
                     stream)
     (finish-output stream)
     (when end (usocket:socket-shutdown socket :output)))
    socket))

(defun answer (socket)
  "All that comes until the server closes, a character for each octet."
  (unwind-protect
       (with-output-to-string (out)
         (loop for octet = (ignore-errors (read-byte (usocket:socket-stream socket) nil))
               while octet do (write-char (code-char octet) out)))
    (usocket:socket-close socket)))

(defun status (answer)
  (and (< 12 (length answer)) (parse-integer answer :start 9 :end 12)))

(defun post (port &rest arguments)
  (answer (apply #'send port arguments)))

(test a-request-and-its-answer-cross-the-wire
  (with-server (port)
    (let ((answer (post port '("POST /?q HTTP/1.1" "Host: x" "X-Some: thing" "Content-Length: 5")
                        "12345")))
      (is (eql 200 (status answer)))
      (is (search "5 127.0.0.1 thing" answer))
      (is (search "nosniff" answer))
      (is (not (search "Server:" answer)) "~a" answer))
    (is (search "7 127.0.0.1" (post port '("POST / HTTP/1.1" "Host: x" "Transfer-Encoding: chunked")
                                    (format nil "4~c~%1234~c~%3~c~%567~c~%0~c~%~c~%" #\Return #\Return
                                            #\Return #\Return #\Return #\Return))))
    (let ((answer (answer (send port '("GET /accents HTTP/1.1" "Host: x")))))
      (is (search (format nil "~a~a" (code-char #xC3) (code-char #xA9)) answer))
      (is (search "a=1" answer))
      (is (search "b=2" answer)))
    (let ((answer (answer (send port '("HEAD / HTTP/1.1" "Host: x")))))
      (is (eql 200 (status answer)))
      (is (not (search "127.0.0.1" answer))))))

(test a-body-has-a-limit
  (with-server (port)
    (flet ((size (size) (post port (list "POST / HTTP/1.1" "Host: x" (format nil "Content-Length: ~d" size))
                              (make-string size :initial-element #\a))))
      (is (search "1048576 127" (size web::*max-body*)))
      (is (eql 413 (status (size (1+ web::*max-body*))))))
    ;; In chunks, which do not say how much will come.
    (is (eql 413 (status (post port '("POST / HTTP/1.1" "Host: x" "Transfer-Encoding: chunked")
                               (format nil "180000~c~%~a~c~%0~c~%~c~%" #\Return
                                       (make-string #x180000 :initial-element #\a)
                                       #\Return #\Return #\Return)))))))

(test a-size-that-is-only-claimed-takes-no-memory
  (with-server (port)
    (is (eql 413 (status (post port '("POST / HTTP/1.1" "Host: x" "Content-Length: 900000000000000")
                               "abc" t))))
    (is (eql 200 (status (answer (send port '("GET / HTTP/1.1" "Host: x"))))))))

(test a-body-whose-size-is-not-clear-is-refused
  (with-server (port)
    (dolist (lines '(("Content-Length: 3" "Transfer-Encoding: chunked") ("Content-Length: -3")
                     ("Content-Length: 3x") ("Content-Length:") ("Transfer-Encoding: gzip")
                     ("Content-Length: 5")))
      (is (eql 400 (status (post port (list* "POST / HTTP/1.1" "Host: x" lines) "abc" t)))
          "~a" lines))))

(test what-follows-a-request-is-no-second-one
  (with-server (port)
    (let ((answer (post port '("POST / HTTP/1.1" "Host: x" "Content-Length: 3")
                        (format nil "abcGET /accents HTTP/1.1~c~%Host: x~c~%~c~%" #\Return #\Return
                                #\Return))))
      (is (search "3 127.0.0.1" answer))
      (is (not (search "a=1" answer))))))

(test a-body-that-drips-is-given-up
  (let ((before web::*body-seconds*))
    (unwind-protect
         (with-server (port)
           (setf web::*body-seconds* 1/2)
           (let* ((socket (send port '("POST / HTTP/1.1" "Host: x" "Content-Length: 900")))
                  (stream (usocket:socket-stream socket)))
             (loop repeat 8 do (sleep 1/10)
                               (ignore-errors (write-byte 97 stream) (finish-output stream)))
             (is (eql 408 (status (answer socket))))))
      (setf web::*body-seconds* before))))

(test stop-waits-for-a-request-and-frees-the-port
  (let ((left nil) (port nil) (answer nil))
    (with-server (port-now :server server)
      (setf port port-now)
      (let* ((socket (send port '("GET /wait HTTP/1.1" "Host: x")))
             (asking (bt:make-thread (lambda () (setf answer (answer socket))))))
        (bt:wait-on-semaphore *inside* :timeout 10)
        (let ((stopping (bt:make-thread (lambda () (web:stop server)))))
          (sleep 1/5)
          (is (bt:thread-alive-p stopping) "it did not wait")
          (bt:signal-semaphore *go-on*)
          (setf left (bt:join-thread stopping))
          (bt:join-thread asking))))
    (is (eq t left))
    (is (search "waited" answer))
    (signals error (send port '("GET / HTTP/1.1")))))
