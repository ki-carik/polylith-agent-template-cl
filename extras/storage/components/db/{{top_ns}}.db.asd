(defsystem "{{top_ns}}.db"
  :description "One SQLite file: statements, transactions, steps of its tables, backups."
  :depends-on ("bordeaux-threads" "cffi" "sqlite")
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.db/test"))))

(defsystem "{{top_ns}}.db/test"
  :description "Tests of the public API of {{top_ns}}.db."
  :depends-on ("{{top_ns}}.db" "bordeaux-threads" "fiveam")
  :serial t
  :components ((:file "ifc-test" :pathname "test/ifc-test") (:file "guide-test" :pathname "test/guide-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.db)
               (error "Tests of {{top_ns}}.db failed."))))
