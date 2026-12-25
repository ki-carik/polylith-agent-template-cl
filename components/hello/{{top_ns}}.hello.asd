;;;; Reference component: copy this layout for every new component.
;;;; src/core.lisp holds the code; src/ifc.lisp is only the defpackage that
;;;; re-exports the public symbols. Other bricks use {{top_ns}}.hello.ifc only.

(defsystem "{{top_ns}}.hello"
  :description "Greets a person by name."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.hello/test"))))

(defsystem "{{top_ns}}.hello/test"
  :description "Tests of the public API of {{top_ns}}.hello."
  :depends-on ("{{top_ns}}.hello" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.hello)
               (error "Tests of {{top_ns}}.hello failed."))))
