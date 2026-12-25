;;;; Reference base: a thin entry point that wires a transport (here the command
;;;; line) to component ifc packages. Bases have no ifc: nothing depends on a base.

(defsystem "{{top_ns}}.hello-cli"
  :description "Command-line entry point: prints a greeting."
  :depends-on ("{{top_ns}}.hello")
  :pathname "src/"
  :components ((:file "core"))
  :in-order-to ((test-op (test-op "{{top_ns}}.hello-cli/test"))))

(defsystem "{{top_ns}}.hello-cli/test"
  :description "Tests of the hello-cli base."
  :depends-on ("{{top_ns}}.hello-cli" "fiveam")
  :pathname "test/"
  :components ((:file "core-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.hello-cli)
               (error "Tests of {{top_ns}}.hello-cli failed."))))
