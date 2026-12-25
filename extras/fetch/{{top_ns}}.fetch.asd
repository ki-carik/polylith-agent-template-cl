;;;; Optional component: fetches a page from an address that someone else chose.
;;;; To use it, see README.md in this folder.

(defsystem "{{top_ns}}.fetch"
  :description "Fetches an outside https address safely: public hosts only, bounded in time and size."
  :depends-on ("babel" "bordeaux-threads" "cl+ssl" "quri" "usocket")
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.fetch/test"))))

(defsystem "{{top_ns}}.fetch/test"
  :description "Tests of the public API of {{top_ns}}.fetch."
  :depends-on ("{{top_ns}}.fetch" "babel" "bordeaux-threads" "fiveam" "flexi-streams" "usocket")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.fetch)
               (error "Tests of {{top_ns}}.fetch failed."))))
