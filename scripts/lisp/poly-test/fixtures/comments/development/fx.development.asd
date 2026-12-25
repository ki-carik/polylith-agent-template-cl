(defsystem "fx.development"
  :description "Development system."
  :depends-on ("fx.a" "fx.hello" "fx.hello-cli")
  :pathname "src/"
  :components ((:file "dev"))
  :in-order-to ((test-op (test-op "fx.development/test"))))

(defsystem "fx.development/test"
  :description "Tests of fx.development."
  :depends-on ("fx.development" "fiveam")
  :pathname "test/"
  :components ((:file "dev-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :fx.development)))
