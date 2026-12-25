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
  "Return after kill or Ctrl-C."
  #+sbcl (dolist (signal (list sb-unix:sigterm sb-unix:sigint))
           (sb-sys:enable-interrupt signal (lambda (signal info context)
                                             (declare (ignore signal info context))
                                             (setf *told-to-stop* t))))
  ;; Else ECL opens its debugger, in a thread of its own, at Ctrl-C.
  #+ecl (dolist (signal (list ext:+sigterm+ ext:+sigint+))
          (ext:catch-signal signal :catch)
          (ext:set-signal-handler signal (lambda () (setf *told-to-stop* t))))
  (loop until *told-to-stop* do (sleep 1/10)))

(defun run (settings)
  "Serve with SETTINGS until told to stop."
  (mapc #'log-line (settings:report settings))
  (let* ((host (settings:setting settings :host))
         (server (start :host host :port (settings:setting settings :port))))
    (log-line "Listening on http://~a:~d" host (port server))
    (wait-until-told)
    (stop server)
    (log-line "Stopped.")))

(defun main ()
  "What the binary does. Its settings are in components/settings/src/table.lisp."
  (handler-case (progn (run (settings:read-settings))
                       (uiop:quit 0 nil))
    (settings:wrong-settings (c) (mapc #'log-line (settings:wrong-settings-problems c)))
    (usocket:address-in-use-error () (log-line "Another program uses this PORT already."))
    (error (c) (log-line "~a" c)))
  (uiop:quit 1 nil))
