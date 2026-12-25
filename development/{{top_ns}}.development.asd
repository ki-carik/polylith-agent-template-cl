;;;; The development project: every brick in one image, for REPL work and for
;;;; the workspace-level tests. Add each new brick to :depends-on; for an
;;;; external service, depend on its fake system, never the live one.

(defsystem "{{top_ns}}.development"
  :description "Every brick plus the REPL lifecycle in {{top_ns}}.dev."
  :depends-on ("{{top_ns}}.hello"
               "{{top_ns}}.hello-cli")
  :pathname "src/"
  :components ((:file "dev"))
  :in-order-to ((test-op (test-op "{{top_ns}}.development/test"))))

(defsystem "{{top_ns}}.development/test"
  :description "Tests of the development lifecycle."
  :depends-on ("{{top_ns}}.development" "fiveam")
  :pathname "test/"
  :components ((:file "dev-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.development)
               (error "Tests of {{top_ns}}.development failed."))))
