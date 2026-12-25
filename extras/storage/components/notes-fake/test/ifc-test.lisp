(defpackage #:{{top_ns}}.notes-fake.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:notes #:{{top_ns}}.notes.ifc)
                    (#:notes-fake #:{{top_ns}}.notes-fake.ifc)))

(in-package #:{{top_ns}}.notes-fake.ifc-test)

(def-suite :{{top_ns}}.notes-fake :description "The store of notes in memory.")
(in-suite :{{top_ns}}.notes-fake)

(test it-does-what-every-store-must
  (notes-cases:check-store
   (lambda () (notes:open-store (make-instance 'notes-fake:memory-store) "not used"))))

(test loading-it-sets-the-store
  (is (typep notes:*store* 'notes-fake:memory-store)))
