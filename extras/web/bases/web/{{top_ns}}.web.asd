;;;; The web base: pages and JSON over HTTP. Its guide is README.md in this folder.

;; The folder static/ as one component. Its files are compiled into the program, so a
;; changed, new or removed one compiles what reads them again.
(defclass static-folder (asdf:static-file) ())

(defmethod asdf:input-files ((operation asdf:compile-op) (folder static-folder))
  (labels ((walk (directory)
             (cons directory (append (uiop:directory-files directory)
                                     (mapcan #'walk (uiop:subdirectories directory))))))
    (walk (asdf:component-pathname folder))))

(defsystem "{{top_ns}}.web"
  :description "Web entry point: routes, static files and the server."
  :depends-on ("{{top_ns}}.settings"
               "bordeaux-threads" "com.inuoe.jzon" "flexi-streams" "hunchentoot" "usocket")
  :components ((:static-folder "static" :pathname "static/")
               (:module "src"
                :depends-on ("static")
                :serial t
                :components ((:file "http")
                             (:file "static")
                             (:file "server")
                             (:file "core"))))
  :in-order-to ((test-op (test-op "{{top_ns}}.web/test"))))

(defsystem "{{top_ns}}.web/test"
  :description "Tests of the web base and of the examples in its README.md."
  :depends-on ("{{top_ns}}.web" "bordeaux-threads" "com.inuoe.jzon" "fiveam" "flexi-streams" "usocket")
  :pathname "test/"
  :serial t
  :components ((:file "http-test")
               (:file "server-test")
               (:file "guide-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.web)
               (error "Tests of {{top_ns}}.web failed."))))
