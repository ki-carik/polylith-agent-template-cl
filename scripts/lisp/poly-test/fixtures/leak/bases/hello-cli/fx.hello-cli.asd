(defsystem "fx.hello-cli"
  :description "Command-line entry point."
  :depends-on ("fx.hello")
  :pathname "src/"
  :components ((:file "core"))
  :in-order-to ((test-op (test-op "fx.hello-cli/test"))))

(defsystem "fx.hello-cli/test"
  :description "Tests of fx.hello-cli."
  :depends-on ("fx.hello-cli" "fiveam")
  :pathname "test/"
  :components ((:file "core-test"))
  :perform (test-op (o c) (uiop:symbol-call :fiveam :run! :fx.hello-cli)))
