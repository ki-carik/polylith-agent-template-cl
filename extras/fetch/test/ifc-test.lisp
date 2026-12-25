(defpackage #:{{top_ns}}.fetch.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:fetch #:{{top_ns}}.fetch.ifc)))

(in-package #:{{top_ns}}.fetch.ifc-test)

(def-suite :{{top_ns}}.fetch :description "Public API of the fetch component.")
(in-suite :{{top_ns}}.fetch)

(defvar *sent* nil "The stream that holds the request a test sent last.")

(defun answer (&rest lines)
  "A CONNECT for FETCH: every connection answers with LINES."
  (lambda (host address)
    (declare (ignore host address))
    (setf *sent* (flexi-streams:make-in-memory-output-stream))
    (make-two-way-stream
     (flexi-streams:make-in-memory-input-stream
      (babel:string-to-octets (format nil "~{~a~^~%~}" lines)))
     *sent*)))

(defun nobody (host address)
  (error "~a at ~a was connected to." host address))

(defun fetch-with (url connect &optional (addresses '(#(93 184 216 34))))
  "FETCH, where every host has ADDRESSES."
  (fetch:fetch url :resolve (lambda (host) (declare (ignore host)) addresses) :connect connect))

(defun reason (url &key (addresses '(#(93 184 216 34))) (connect #'nobody))
  "Why URL is refused when its host has ADDRESSES, or NIL when it is fetched."
  (handler-case (progn (fetch-with url connect addresses) nil)
    (fetch:fetch-refused (c) (fetch:fetch-refused-reason c))))

(test only-public-addresses
  (dolist (address '(#(127 0 0 1) #(10 1 2 3) #(169 254 169 254) #(172 31 0 1) #(192 168 1 1)
                     #(100 64 0 1) #(0 0 0 0) #(224 0 0 1) #(255 255 255 255)
                     #(0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1)               ; ::1
                     #(0 0 0 0 0 0 0 0 0 0 255 255 127 0 0 1)         ; ::ffff:127.0.0.1
                     #(#xfe #x80 0 0 0 0 0 0 0 0 0 0 0 0 0 1)
                     #(#xfd 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1)
                     #(#x20 #x02 127 0 0 1 0 0 0 0 0 0 0 0 0 1)
                     #()))
    (is (not (fetch:public-address-p address)) "~a" address))
  (dolist (address '(#(93 184 216 34) #(172 32 0 1) #(100 128 0 1) #(192 0 1 1)
                     #(#x26 #x06 #x47 0 0 0 0 0 0 0 0 0 0 0 #x11 #x11)))
    (is-true (fetch:public-address-p address) "~a" address)))

(test one-private-address-among-public-ones-is-refused
  (is (search "not public" (reason "https://a.example/" :addresses '(#(93 184 216 34) #(10 0 0 1))))))

(test only-https-on-its-port
  (dolist (url '("http://a.example/" "file:///etc/passwd" "https://a.example:22/" "ftp://a.example/"
                 "" "https://"))
    (is (search "only https" (or (reason url) "")) "~a" url)))

(test every-redirect-is-checked
  (flet ((to (location) (answer "HTTP/1.1 302 Found" (format nil "Location: ~a" location) "" "")))
    (is (search "only https" (reason "https://a.example/" :connect (to "http://a.example/"))))
    (is (search "too many" (reason "https://a.example/" :connect (to "/again"))))
    (is (search "not public"
                (handler-case (fetch:fetch "https://a.example/"
                                           :resolve (lambda (host)
                                                      (if (equal host "a.example")
                                                          '(#(93 184 216 34))
                                                          '(#(127 0 0 1))))
                                           :connect (to "https://b.example/"))
                  (fetch:fetch-refused (c) (fetch:fetch-refused-reason c)))))))

(test the-checked-address-is-the-one-connected-to
  (let* ((seen nil)
         (body (fetch-with "https://a.example/x?y=1"
                           (lambda (host address)
                             (setf seen (list host address))
                             (funcall (answer "HTTP/1.1 200 OK" "Content-Length: 2" "" "ok, and more")
                                      host address)))))
    (is (equalp #(111 107) body))
    (is (equalp '("a.example" #(93 184 216 34)) seen))
    (is (search (format nil "GET /x?y=1 HTTP/1.1~c~%Host: a.example~c~%" #\Return #\Return)
                (babel:octets-to-string
                 (coerce (flexi-streams:get-output-stream-sequence *sent*)
                         '(vector (unsigned-byte 8))))))))

(test a-page-in-chunks-is-put-together
  (is (equalp #(111 107 33)
              (fetch-with "https://a.example/"
                          (answer "HTTP/1.1 200 OK" "Transfer-Encoding: chunked" "" "2;x=y" "ok" "1" "!"
                                  "0" "")))))

(test no-line-can-be-added-to-the-request
  (is (equal "not a web address" (reason (format nil "https://a.example/~%Cookie: x")))))

(test the-size-is-capped-headers-included
  (flet ((size-reason (&rest lines) (reason "https://a.example/" :connect (apply #'answer lines))))
    (let ((big (make-string (* 1024 1024) :initial-element #\a)))
      (is (search "too big" (size-reason "HTTP/1.1 200 OK" "" big)))
      (is (search "too big" (size-reason "HTTP/1.1 200 OK" (format nil "X: ~a" big) "" ""))))
    (is (null (size-reason "HTTP/1.1 200 OK" "" (make-string 1000000 :initial-element #\a))))))

(test library-errors-stay-inside
  (dolist (connect (list #'nobody
                         (answer "")
                         (answer "nonsense")
                         (answer "HTTP/1.1 200 OK" "Content-Length: 9" "" "cut")
                         (answer "HTTP/1.1 200 OK" "Transfer-Encoding: chunked" "" "2" "ok" "")))
    (is (equal "the other side could not be reached" (reason "https://a.example/" :connect connect))))
  (is (search "did not answer"
              (reason "https://a.example/" :connect (answer "HTTP/1.1 404 No" "" ""))))
  (is (search "unknown" (reason "https://a.example/" :addresses '()))))

(test the-whole-fetch-has-a-time-limit
  ;; A server that accepts the connection and never answers. The limit is no part of the API.
  (let ((server (usocket:socket-listen "127.0.0.1" 0 :element-type '(unsigned-byte 8)))
        ({{top_ns}}.fetch.core::*max-seconds* 1))
    (unwind-protect
         (is (search "too long"
                     (reason "https://a.example/"
                             :connect (lambda (host address)
                                        (declare (ignore host address))
                                        (usocket:socket-stream
                                         (usocket:socket-connect "127.0.0.1"
                                                                 (usocket:get-local-port server)
                                                                 :element-type '(unsigned-byte 8)))))))
      (usocket:socket-close server))))

(test a-refusal-leaves-no-timer
  ;; One that is left would interrupt this thread later, whatever it does then.
  (reason "https://a.example/")
  (sleep 1/10)
  (is (null (remove-if-not (lambda (thread) (search "TIMEOUT" (bt2:thread-name thread)))
                           (bt2:all-threads)))))
