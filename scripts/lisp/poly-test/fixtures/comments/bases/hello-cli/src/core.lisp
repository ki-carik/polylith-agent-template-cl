(defpackage #:fx.hello-cli.core
  (:use #:cl)
  (:import-from #:fx.hello.ifc #:greet))

(in-package #:fx.hello-cli.core)

;; fx.a.core::x in a comment
(defparameter *note* "fx.a.core::x in a string")

(defun main ()
  (fx.hello.core::greet "world"))
