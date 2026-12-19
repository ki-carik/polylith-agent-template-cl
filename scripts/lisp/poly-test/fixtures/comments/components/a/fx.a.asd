(defsystem "fx.a"
  :description "Component a."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "fx.a/test"))))

(defsystem "fx.a/test"
  :description "Tests of fx.a."
  :depends-on ("fx.a" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :fx.a)))
