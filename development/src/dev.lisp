(defpackage #:{{top_ns}}.dev
  (:use #:cl)
  (:documentation "REPL lifecycle for the development project:
(start), (stop), (status), (reload).

The system is an ordered list of parts, each (key start-fn stop-fn): START-FN
takes the config plist and returns the running value (a server, a store, a
scheduler); STOP-FN takes that value. Parts start in order and stop in reverse;
if one fails to start, the ones already started are stopped and the error is
re-signalled, so the image never holds a half-started system.")
  (:export #:*parts* #:default-config #:start #:stop #:status #:reload))

(in-package #:{{top_ns}}.dev)

(defparameter *parts* '()
  "The parts START uses when it is not given :parts. Empty until a base exists;
wire one in as e.g. (list :http #'web:start #'web:stop).")

(defvar *system* nil
  "The running system, (:config plist :started ((key stop-fn value) ...)) with the
newest part first, or NIL.")

(defun env-port ()
  (let ((port (uiop:getenv "PORT")))
    (and port (every #'digit-char-p port) (plusp (length port))
         (parse-integer port))))

(defun default-config ()
  "The config START merges its options over: :port from $PORT, else 3000."
  (list :port (or (env-port) 3000)))

(defun merge-config (options)
  (let ((config (default-config)))
    (loop for (key value) on options by #'cddr
          unless (eq key :parts)
            do (setf (getf config key) value))
    config))

(defun stop-parts (started)
  "Stop STARTED (newest first), reporting a failing part and going on."
  (loop for (key stop-fn value) in started
        do (handler-case (funcall stop-fn value)
             (error (e)
               (format *error-output* "~&dev: stopping ~a failed: ~a~%" key e)))))

(defun status ()
  "(:running bool :parts (key ...) :config plist) of the current system."
  (list :running (and *system* t)
        :parts (mapcar #'first (reverse (getf *system* :started)))
        :config (getf *system* :config)))

(defun start (&rest options &key (parts *parts*) &allow-other-keys)
  "Stop any running system, then start PARTS in order with (default-config)
overridden by OPTIONS. Returns STATUS."
  (stop)
  (let ((config (merge-config options))
        (started '())
        (ok nil))
    (unwind-protect
         (progn
           (loop for (key start-fn stop-fn) in parts
                 do (push (list key stop-fn (funcall start-fn config)) started))
           (setf ok t))
      (unless ok (stop-parts started)))
    (setf *system* (list :config config :started started))
    (status)))

(defun stop ()
  "Stop the running system, if any. Returns STATUS."
  (when *system*
    (stop-parts (getf *system* :started))
    (setf *system* nil))
  (status))

(defun reload ()
  "Recompile and load whatever changed in the development project's bricks."
  (asdf:load-system "{{top_ns}}.development"))
