(defsystem "com.fx.development"
  :description "Development system."
  :depends-on ("com.fx.hello" "com.fx.hello-cli")
  :pathname "src/"
  :components ((:file "dev"))
  :in-order-to ((test-op (test-op "com.fx.development/test"))))

(defsystem "com.fx.development/test"
  :description "Tests of com.fx.development."
  :depends-on ("com.fx.development" "fiveam")
  :pathname "test/"
  :components ((:file "dev-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :com.fx.development)))
