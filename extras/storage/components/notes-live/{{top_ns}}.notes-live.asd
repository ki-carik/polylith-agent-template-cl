(defsystem "{{top_ns}}.notes-live"
  :description "The store of notes in SQLite."
  :depends-on ("{{top_ns}}.notes" "{{top_ns}}.db")
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.notes-live/test"))))

(defsystem "{{top_ns}}.notes-live/test"
  :description "Tests of the public API of {{top_ns}}.notes-live."
  :depends-on ("{{top_ns}}.notes-live" "{{top_ns}}.notes" "{{top_ns}}.db" "bordeaux-threads" "fiveam")
  :serial t
  :components ((:file "cases" :pathname "../notes/test/cases") (:file "ifc-test" :pathname "test/ifc-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.notes-live)
               (error "Tests of {{top_ns}}.notes-live failed."))))
