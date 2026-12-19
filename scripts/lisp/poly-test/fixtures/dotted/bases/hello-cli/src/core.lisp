(defpackage #:com.fx.hello-cli.core
  (:use #:cl)
  (:import-from #:com.fx.hello.ifc #:greet))

(in-package #:com.fx.hello-cli.core)

(defun main ()
  (com.fx.hello.core::greet "world"))
