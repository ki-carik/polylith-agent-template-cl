;;;; Every setting of the program, in one place: src/table.lisp. Its guide is README.md in this
;;;; folder.

(defsystem "{{top_ns}}.settings"
  :description "The program's settings, read from the environment and checked."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "table")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.settings/test"))))

(defsystem "{{top_ns}}.settings/test"
  :description "Tests of the settings and of the examples in README.md."
  :depends-on ("{{top_ns}}.settings" "fiveam")
  :pathname "test/"
  :serial t
  :components ((:file "ifc-test")
               (:file "guide-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.settings)
               (error "Tests of {{top_ns}}.settings failed."))))
