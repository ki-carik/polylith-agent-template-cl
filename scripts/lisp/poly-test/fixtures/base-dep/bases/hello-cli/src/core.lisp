(defpackage #:fx.hello-cli.core
  (:use #:cl)
  (:import-from #:fx.hello.ifc #:greet))

(in-package #:fx.hello-cli.core)

(defun main ()
  (format t "~a~%" (greet "world")))
