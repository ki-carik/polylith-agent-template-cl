(defpackage #:fx.hello.ifc-test
  (:use #:cl #:fiveam)
  (:import-from #:fx.hello.core #:greet)
  (:local-nicknames (#:hello #:fx.hello.ifc)))

(in-package #:fx.hello.ifc-test)

(def-suite :fx.hello)
(in-suite :fx.hello)

(test greet-names-the-person
  (is (string= "Hello, Ada!" (hello:greet "Ada"))))
