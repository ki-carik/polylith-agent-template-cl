(defsystem "fx.hello"
  :description "Greets a person by name."
  :depends-on ("fx.hello-cli")
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "fx.hello/test"))))

(defsystem "fx.hello/test"
  :description "Tests of fx.hello."
  :depends-on ("fx.hello" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :fx.hello)))
