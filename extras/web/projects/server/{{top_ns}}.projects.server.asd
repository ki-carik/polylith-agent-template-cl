;;;; The web server as one program, built by `scripts/gate.sh --release`. The files of
;;;; static/ are inside it. Add the live implementation of each external service here.

(defsystem "{{top_ns}}.projects.server"
  :description "The web server binary."
  :depends-on ("{{top_ns}}.web")
  :build-operation "program-op"
  :build-pathname "bin/server"
  :entry-point "{{top_ns}}.web.core:main")
