(defsystem "fx.projects.hello-cli"
  :description "The hello-cli binary."
  :depends-on ("fx.hello-cli")
  :build-operation "program-op"
  :build-pathname "bin/hello-cli"
  :entry-point "fx.hello-cli.core:main")
