(defpackage #:com.fx.hello.ifc
  (:use)
  (:documentation "Public API of hello.")
  (:import-from #:com.fx.hello.core #:greet)
  (:export #:greet))
