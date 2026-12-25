(defsystem "ws.poly"
  :description "Workspace tool: boundary check, info, map and affected systems."
  :depends-on ("uiop")
  :pathname "poly/"
  :serial t
  :components ((:file "package")
               (:file "util")
               (:file "model")
               (:file "scan")
               (:file "wiring")
               (:file "check")
               (:file "info")
               (:file "map")
               (:file "affected")
               (:file "cli"))
  :in-order-to ((test-op (test-op "ws.poly/test"))))

(defsystem "ws.poly/test"
  :description "Tests of the ws.poly workspace tool."
  :depends-on ("ws.poly" "fiveam" "uiop")
  :pathname "poly-test/"
  :components ((:file "test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :ws.poly)
               (error "Tests of ws.poly failed."))))
