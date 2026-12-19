(defpackage #:{{top_ns}}.hello.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:hello #:{{top_ns}}.hello.ifc)))

(in-package #:{{top_ns}}.hello.ifc-test)

(def-suite :{{top_ns}}.hello :description "Public API of the hello component.")
(in-suite :{{top_ns}}.hello)

(test greet-names-the-person
  (is (string= "Hello, Ada!" (hello:greet "Ada"))))

(test greet-trims-surrounding-whitespace
  (is (string= "Hello, Ada!" (hello:greet (format nil " Ada~c " #\Tab)))))

(test greet-falls-back-to-world
  (is (string= "Hello, world!" (hello:greet nil)))
  (is (string= "Hello, world!" (hello:greet "")))
  (is (string= "Hello, world!" (hello:greet "   "))))

(test greet-rejects-non-strings
  (signals type-error (hello:greet 42)))
