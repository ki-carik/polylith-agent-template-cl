(defpackage #:{{top_ns}}.hello-cli.core
  (:use #:cl)
  (:local-nicknames (#:hello #:{{top_ns}}.hello.ifc))
  (:export #:run #:main))

(in-package #:{{top_ns}}.hello-cli.core)

(defun run (args &key (out *standard-output*) (err *error-output*))
  "Greet the person named by the only element of ARGS (a list of strings), or the
world when ARGS is empty, on OUT. Return the exit code: 0, or 2 with a usage line
on ERR when there is more than one argument."
  (cond ((rest args)
         (format err "usage: hello-cli [name]~%")
         2)
        (t
         (format out "~a~%" (hello:greet (first args)))
         0)))

(defun main ()
  "Entry point of the built binary."
  (uiop:quit (run (uiop:command-line-arguments))))
