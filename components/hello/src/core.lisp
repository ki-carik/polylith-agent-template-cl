(defpackage #:{{top_ns}}.hello.core
  (:use #:cl)
  (:documentation "Implementation of the hello component. Other bricks never use
this package: they use {{top_ns}}.hello.ifc."))

(in-package #:{{top_ns}}.hello.core)

(defparameter *blank* '(#\Space #\Tab #\Newline #\Return #\Page)
  "Characters trimmed from both ends of a name.")

(defun greet (name)
  "Return \"Hello, NAME!\" for NAME (a string or NIL), trimmed of surrounding
whitespace; a NIL or blank NAME greets the world. Signals TYPE-ERROR for any
other NAME."
  (check-type name (or null string))
  (let ((trimmed (and name (string-trim *blank* name))))
    (format nil "Hello, ~a!"
            (if (or (null trimmed) (string= trimmed "")) "world" trimmed))))
