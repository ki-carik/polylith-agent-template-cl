(defsystem "com.fx.hello-cli"
  :description "Command-line entry point."
  :depends-on ("com.fx.hello")
  :pathname "src/"
  :components ((:file "core"))
  :in-order-to ((test-op (test-op "com.fx.hello-cli/test"))))

(defsystem "com.fx.hello-cli/test"
  :description "Tests of com.fx.hello-cli."
  :depends-on ("com.fx.hello-cli" "fiveam")
  :pathname "test/"
  :components ((:file "core-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :com.fx.hello-cli)))
