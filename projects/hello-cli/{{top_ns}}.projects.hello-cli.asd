;;;; Deployable project: a base plus the components it needs, built into one
;;;; binary by `scripts/gate.sh --release` (asdf:make, on SBCL).
;;;; Add a component's live implementation here; development/ uses the fakes.

(defsystem "{{top_ns}}.projects.hello-cli"
  :description "The hello-cli binary."
  :depends-on ("{{top_ns}}.hello-cli")
  :build-operation "program-op"
  :build-pathname "bin/hello-cli"
  :entry-point "{{top_ns}}.hello-cli.core:main")
