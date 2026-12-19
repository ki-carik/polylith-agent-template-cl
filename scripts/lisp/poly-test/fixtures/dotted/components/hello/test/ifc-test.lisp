(defpackage #:com.fx.hello.ifc-test
  (:use #:cl #:fiveam)
  (:import-from #:com.fx.hello.core #:greet)
  (:local-nicknames (#:hello #:com.fx.hello.ifc)))

(in-package #:com.fx.hello.ifc-test)

(def-suite :com.fx.hello)
(in-suite :com.fx.hello)

(test greet-names-the-person
  (is (string= "Hello, Ada!" (hello:greet "Ada"))))
