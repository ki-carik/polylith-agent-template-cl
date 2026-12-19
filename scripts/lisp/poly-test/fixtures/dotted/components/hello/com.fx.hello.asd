(defsystem "com.fx.hello"
  :description "Greets a person by name."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "com.fx.hello/test"))))

(defsystem "com.fx.hello/test"
  :description "Tests of com.fx.hello."
  :depends-on ("com.fx.hello" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :com.fx.hello)))
