(defsystem "{{top_ns}}.notes-fake"
  :description "The store of notes in memory, for development and tests."
  :depends-on ("{{top_ns}}.notes" "bordeaux-threads")
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.notes-fake/test"))))

(defsystem "{{top_ns}}.notes-fake/test"
  :description "Tests of the public API of {{top_ns}}.notes-fake."
  :depends-on ("{{top_ns}}.notes-fake" "{{top_ns}}.notes" "bordeaux-threads" "fiveam")
  :serial t
  :components ((:file "cases" :pathname "../notes/test/cases") (:file "ifc-test" :pathname "test/ifc-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.notes-fake)
               (error "Tests of {{top_ns}}.notes-fake failed."))))
