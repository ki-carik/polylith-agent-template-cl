(defpackage #:fx.hello.ifc
  (:use)
  (:documentation "Public API of hello.")
  (:import-from #:fx.hello.core #:greet)
  (:export #:greet))

(in-package #:fx.hello.ifc)
