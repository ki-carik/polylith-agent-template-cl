(defsystem "fx.other"
  :description "Component other."
  :depends-on ("fx.hello")
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "fx.other/test"))))

(defsystem "fx.other/test"
  :description "Tests of fx.other."
  :depends-on ("fx.other" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :fx.other)))
