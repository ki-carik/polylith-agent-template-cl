(defpackage #:com.fx.hello.core
  (:use #:cl)
  (:documentation "Implementation of hello."))

(in-package #:com.fx.hello.core)

(defun greet (name)
  "Return a greeting for NAME."
  (format nil "Hello, ~a!" name))
