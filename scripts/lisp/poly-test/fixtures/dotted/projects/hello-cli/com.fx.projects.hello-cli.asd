(defsystem "com.fx.projects.hello-cli"
  :description "The hello-cli binary."
  :depends-on ("com.fx.hello-cli")
  :build-operation "program-op"
  :build-pathname "bin/hello-cli"
  :entry-point "com.fx.hello-cli.core:main")
