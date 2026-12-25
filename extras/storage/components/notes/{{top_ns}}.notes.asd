(defsystem "{{top_ns}}.notes"
  :description "Example of stored data: what a store of notes can do. notes-fake keeps them in memory, notes-live in SQLite."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.notes/test"))))

(defsystem "{{top_ns}}.notes/test"
  :description "Tests of the public API of {{top_ns}}.notes."
  :depends-on ("{{top_ns}}.notes" "fiveam")
  :serial t
  :components ((:file "ifc-test" :pathname "test/ifc-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.notes)
               (error "Tests of {{top_ns}}.notes failed."))))
