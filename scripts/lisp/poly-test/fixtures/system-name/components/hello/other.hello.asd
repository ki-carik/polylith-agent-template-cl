(defsystem "other.hello"
  :description "Greets a person by name."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "other.hello/test"))))

(defsystem "other.hello/test"
  :description "Tests of other.hello."
  :depends-on ("other.hello" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :other.hello)))
