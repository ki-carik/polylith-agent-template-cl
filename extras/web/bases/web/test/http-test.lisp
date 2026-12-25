;;;; Requests, answers and routes, without a server.

(defpackage #:{{top_ns}}.web-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:bt #:bordeaux-threads-2)
                    (#:web #:{{top_ns}}.web.core)))

(in-package #:{{top_ns}}.web-test)

(def-suite :{{top_ns}}.web :description "The web base.")
(in-suite :{{top_ns}}.web)

(defun octets (text)
  (flexi-streams:string-to-octets text :external-format :utf-8))

(defun ask (routes method path &key query headers body)
  "The status, the body and the headers of the answer."
  (destructuring-bind (status headers body)
      (let ((*error-output* (make-broadcast-stream)))
        (web:respond (list :method method :path path :query query :headers headers
                           :body (and body (octets body)) :peer "192.0.2.1")
                     routes))
    (values status body headers)))

(defun value (name headers)
  (cdr (assoc name headers :test #'string-equal)))

(defun echo (request &rest parts)
  (web:text 200 (format nil "~(~a~) ~s" (getf request :method) parts)))

(defparameter *echo*
  '((:get "/" echo) (:get "/notes/new" echo) (:get "/notes/:id" echo) (:post "/notes" echo)
    (:delete "/notes/:id" echo) (:get "/files/*" echo) (:get "/notes/:id/lines/:line" echo)))

(test the-first-route-that-fits-answers
  (flet ((body (method path) (nth-value 1 (ask *echo* method path))))
    (is (equal "get NIL" (body :get "/")))
    (is (equal "get NIL" (body :get "/notes/new")))
    (is (equal "get (\"7\")" (body :get "/notes/7")))
    (is (equal "delete (\"7\")" (body :delete "/notes/7")))
    (is (equal "get (\"7\" \"2\")" (body :get "/notes/7/lines/2")))
    (is (equal "get (\"css/a.css\")" (body :get "/files/css/a.css")))
    (is (equal "head NIL" (body :head "/")))))

(test an-address-without-a-route-is-refused
  (dolist (path '("/no" "/notes/7/" "/notes/7/lines" "//" "/files"))
    (is (eql 404 (ask *echo* :get path)) "~a" path))
  (multiple-value-bind (status body headers) (ask *echo* :post "/notes/7")
    (declare (ignore body))
    (is (eql 405 status))
    (is (equal "GET, DELETE" (value "Allow" headers)))))

(test a-part-of-a-path-is-decoded-after-it-is-cut
  (flet ((body (path) (nth-value 1 (ask *echo* :get path))))
    (is (equal (format nil "get (\"caf~a b\")" (code-char 233)) (body "/notes/caf%C3%A9%20b")))
    (is (equal "get (\"a/b\")" (body "/notes/a%2Fb")))
    (is (equal "get (\"a+b\")" (body "/notes/a+b"))))
  (is (eql 400 (ask *echo* :get "/notes/%zz"))))

(test a-query-is-read
  (let ((request '(:query "a=1&b=x+y%26z&a=2&empty=&bare")))
    (is (equal "1" (web:query-value request "a")))
    (is (equal "x y&z" (web:query-value request "b")))
    (is (equal "" (web:query-value request "empty")))
    (is (equal "" (web:query-value request "bare")))
    (is (null (web:query-value request "c")))
    (is (null (web:query-value '(:query nil) "a")))))

(defun sum (request)
  (let ((numbers (web:read-json request)))
    (unless (and (vectorp numbers) (every #'integerp numbers)) (web:refuse 422 "Send numbers."))
    (web:json 200 (reduce #'+ numbers))))

(test json-is-read-only-when-it-says-so
  (flet ((status (type body)
           (ask '((:post "/sum" sum)) :post "/sum" :body body
                                                   :headers (and type (list (cons "content-type" type))))))
    (is (equal "6" (nth-value 1 (status "application/json" "[1,2,3]"))))
    (is (eql 200 (status "Application/JSON; charset=utf-8" "[1]")))
    (is (eql 415 (status nil "[1]")))
    (is (eql 415 (status "text/plain" "[1]")))
    (is (eql 415 (status "application/x-www-form-urlencoded" "[1]")))
    (is (eql 422 (status "application/json" "{}")))
    (dolist (body (list nil "" "[1" "[1] 2" "#.(quit)" (make-string 5000 :initial-element #\[)))
      (is (eql 400 (status "application/json" body)) "~a" body))))

(defun fail-here (request)
  (declare (ignore request))
  (error "the password is~%swordfish"))

(test an-error-goes-to-the-log-and-not-to-the-user
  (let* ((answer nil)
         (log (with-output-to-string (*error-output*)
                (setf answer (web:respond '(:method :get :path "/x") '((:get "/x" fail-here)))))))
    (is (eql 500 (first answer)))
    (is (not (search "swordfish" (third answer))))
    (is (search "GET /x" log))
    (is (search "the password is swordfish" log) "one line: ~a" log)))

(defun framed (request)
  (declare (ignore request))
  (list 200 '(("cache-control" . "max-age=60")) "x"))

(test every-answer-has-the-safe-headers
  (dolist (path '("/" "/no"))
    (let ((headers (nth-value 2 (ask *echo* :get path))))
      (is (equal "nosniff" (value "X-Content-Type-Options" headers)))
      (is (search "default-src 'self'" (value "Content-Security-Policy" headers)))
      (is (equal "no-cache" (value "Cache-Control" headers)))))
  (is (equal '("max-age=60")
             (loop for (name . value) in (nth-value 2 (ask '((:get "/" framed)) :get "/"))
                   when (string-equal name "Cache-Control") collect value))))

(test the-files-of-static-are-served-and-no-others
  (flet ((get-it (path) (ask web::*routes* :get path)))
    (multiple-value-bind (status body headers) (get-it "/static/css/style.css")
      (is (eql 200 status))
      (is (search (octets ":root") body))
      (is (equal "text/css; charset=utf-8" (value "Content-Type" headers))))
    (is (eql 200 (get-it "/")))
    (is (eql 200 (get-it "/health")))
    (dolist (path '("/static/" "/static/no.css" "/static/../src/core.lisp"
                    "/static/%2e%2e/src/core.lisp" "/static/css" "/static//etc/passwd"))
      (is (eql 404 (get-it path)) "~a" path))))

(test a-port-is-a-number-that-can-be-one
  (is (equal '(8080 80 65535) (mapcar #'web::port-setting '(nil "80" "65535"))))
  (is (equal '(nil nil nil nil) (mapcar #'web::port-setting '("" "0" "65536" "80a")))))
