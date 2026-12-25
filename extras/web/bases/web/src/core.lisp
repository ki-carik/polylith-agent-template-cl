(in-package #:{{top_ns}}.web.core)

;;; This program's routes. What they do belongs in components; a handler reads the request,
;;; calls a component's ifc and makes the answer.

(defun home (request)
  (static-file request "index.html"))

(defun health (request)
  "For the program that watches this one: cheap, and tells nothing."
  (declare (ignore request))
  (text 200 "ok"))

(defparameter *routes*
  '((:get "/" home)
    (:get "/health" health)
    (:get "/static/*" static-file))
  "(method pattern handler): the first that fits is called with the request and the parts of the
path that :name and, at the end, * stand for.")

(defun start (&key (host "localhost") (port 8080) (routes '*routes*))
  "Start the server; returns it, for STOP and PORT. A PORT of 0 takes a free one. ROUTES is a list or
the name of a variable, which is read at each request, so that a route changed at the REPL counts."
  (serve (lambda (request) (respond request (if (symbolp routes) (symbol-value routes) routes)))
         host port))

;;; The program

(defvar *told-to-stop* nil "Set by kill and Ctrl-C.")

(defun wait-until-told ()
  "Return after kill or Ctrl-C. With ECL, kill ends the program at once."
  #+sbcl (dolist (signal (list sb-unix:sigterm sb-unix:sigint))
           (sb-sys:enable-interrupt signal (lambda (signal info context)
                                             (declare (ignore signal info context))
                                             (setf *told-to-stop* t))))
  (handler-case (loop until *told-to-stop* do (sleep 1/10))
    #+ecl (ext:interactive-interrupt () nil)))

(defun port-setting (text)
  "The port that TEXT names, 8080 without one, or NIL when it names none."
  (let ((port (if text (ignore-errors (parse-integer text)) 8080)))
    (and port (<= 1 port 65535) port)))

(defun main ()
  "What the binary does: serve at HOST (localhost) and PORT (8080) of the environment."
  (let ((host (or (uiop:getenvp "HOST") "localhost"))
        (port (port-setting (uiop:getenvp "PORT"))))
    (handler-case
        (let ((server (start :host host :port (or port (error "PORT must be from 1 to 65535.")))))
          (log-line "Listening on http://~a:~d" host port)
          (wait-until-told)
          (stop server)
          (log-line "Stopped.")
          (uiop:quit 0 nil))
      (usocket:address-in-use-error ()
        (log-line "Another program uses port ~d already." port))
      (error (c) (log-line "~a" c)))
    (uiop:quit 1 nil)))
