(defpackage #:{{top_ns}}.web.core
  (:use #:cl)
  (:local-nicknames (#:bt #:bordeaux-threads-2)
                    (#:jzon #:com.inuoe.jzon)
                    (#:settings #:{{top_ns}}.settings.ifc))
  (:documentation "The web base. A request is a plist, an answer is (status headers body), and
RESPOND makes one from the other without a server, so tests need no port.
http.lisp: requests, answers and routes. static.lisp: the files of static/. server.lisp: the
server. core.lisp: this program's routes, and its start and end.")
  (:export #:respond #:header #:query-value #:read-json #:refuse
           #:text #:html #:json #:escape
           #:start #:stop #:port #:main))

(in-package #:{{top_ns}}.web.core)

;;; Refusing

(define-condition refusal (error)
  ((status :initarg :status :reader refusal-status)
   (message :initarg :message :reader refusal-message))
  (:documentation "A request that is not served; its message is a text of ours that users may read.")
  (:report (lambda (c stream) (format stream "~d: ~a" (refusal-status c) (refusal-message c)))))

(defun refuse (status message)
  "End the request with STATUS (400 to 599) and MESSAGE, which the user sees."
  (error 'refusal :status status :message message))

;;; Answers

(defun text (status body)
  (list status '(("Content-Type" . "text/plain; charset=utf-8")) body))

(defun html (status body)
  "BODY is HTML: every text in it that is not yours goes through ESCAPE."
  (list status '(("Content-Type" . "text/html; charset=utf-8")) body))

(defun json (status value)
  "VALUE as JSON: hash tables, vectors, strings, numbers, T, NIL (false) and 'NULL."
  (list status '(("Content-Type" . "application/json")) (jzon:stringify value)))

(defun escape (text)
  "TEXT as it can stand in HTML, between tags or in a quoted attribute."
  (hunchentoot:escape-for-html text))

(defparameter *every-answer*
  '(("Cache-Control" . "no-cache")
    ("Content-Security-Policy"
     . "default-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'")
    ("X-Content-Type-Options" . "nosniff"))
  "Headers of every answer that does not set them itself.")

(defun complete (answer)
  (destructuring-bind (status headers body) answer
    (list status
          (append headers (remove-if (lambda (header)
                                       (assoc (car header) headers :test #'string-equal))
                                     *every-answer*))
          body)))

;;; What a request holds

(defun header (request name)
  "The value of the header NAME, in small letters, or NIL."
  (cdr (assoc name (getf request :headers) :test #'string=)))

(defun decode (text &key plus)
  "TEXT without its %20 and the like, and with PLUS a + as a space."
  (handler-case (hunchentoot:url-decode text (flex:make-external-format :utf-8) plus)
    (error () (refuse 400 "The address cannot be read."))))

(defun query-value (request name)
  "The first value of NAME in the query, a string, or NIL."
  (dolist (pair (uiop:split-string (or (getf request :query) "") :separator "&"))
    (let ((end (or (position #\= pair) (length pair))))
      (when (string= name (decode (subseq pair 0 end) :plus t))
        (return (decode (subseq pair (min (length pair) (1+ end))) :plus t))))))

(defun read-json (request)
  "The JSON of the body: objects are hash tables with strings as keys. Refuses a body that says it
is something else, which also keeps out forms that other sites send in a user's name."
  (let ((type (or (header request "content-type") "")))
    (unless (string-equal "application/json" (string-trim " " (subseq type 0 (position #\; type))))
      (refuse 415 "Send JSON, with the Content-Type application/json.")))
  (handler-case (jzon:parse (or (getf request :body) ""))
    (error () (refuse 400 "The body is not JSON."))))

;;; Routes

(defun match (pattern segments)
  "True when SEGMENTS, the parts of a path, fit PATTERN; and the parts that :name and * stand for."
  (loop with captured = '()
        for (part . more) on (uiop:split-string pattern :separator "/")
        for rest = segments then (rest rest)
        do (cond ((and (string= part "*") (null more) rest)
                  (return (values t (reverse (cons (format nil "~{~a~^/~}" rest) captured)))))
                 ((null rest) (return nil))
                 ((uiop:string-prefix-p ":" part) (push (first rest) captured))
                 ((string/= part (first rest)) (return nil)))
        finally (return (and (null (rest rest)) (values t (reverse captured))))))

(defun call-route (request routes)
  (let ((segments (mapcar #'decode (uiop:split-string (getf request :path) :separator "/")))
        (method (if (eq (getf request :method) :head) :get (getf request :method)))
        (allowed '()))
    (loop for (route-method pattern handler) in routes
          do (multiple-value-bind (matched captured) (match pattern segments)
               (cond ((and matched (eq method route-method))
                      (return-from call-route (apply handler request captured)))
                     (matched (pushnew (string route-method) allowed :test #'string=)))))
    (if allowed
        (list 405 `(("Allow" . ,(format nil "~{~a~^, ~}" (reverse allowed)))
                    ("Content-Type" . "text/plain; charset=utf-8"))
              "This address does not take that method.")
        (refuse 404 "There is nothing at this address."))))

(defun log-line (control &rest arguments)
  "One line on *ERROR-OUTPUT*, whatever is in ARGUMENTS."
  (format *error-output* "~&~a~%"
          (substitute-if #\Space (lambda (char) (char< char #\Space))
                         (apply #'format nil control arguments)))
  (finish-output *error-output*))

(defun respond (request routes)
  "The answer to REQUEST, (status headers body): that of the first of ROUTES that fits. REQUEST is a
plist: :method, :path (as sent: still encoded, without the query), :query, :headers (an alist, names
in small letters), :body (octets or NIL) and :peer (the address of the other side). An error in a
handler goes to the log, and the user learns only that there was one."
  (complete
   (handler-case (call-route request routes)
     (refusal (c) (text (refusal-status c) (refusal-message c)))
     (serious-condition (c)
       (log-line "error: ~a ~a: ~a: ~a" (getf request :method) (getf request :path) (type-of c) c)
       (text 500 "Something went wrong here. Please try again later.")))))
