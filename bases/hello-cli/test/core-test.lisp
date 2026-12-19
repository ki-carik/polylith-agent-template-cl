(defpackage #:{{top_ns}}.hello-cli.core-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:cli #:{{top_ns}}.hello-cli.core)))

(in-package #:{{top_ns}}.hello-cli.core-test)

(def-suite :{{top_ns}}.hello-cli :description "The hello command line.")
(in-suite :{{top_ns}}.hello-cli)

(defun run-cli (&rest args)
  "Run the CLI on ARGS; return its exit code, standard output and error output."
  (let* ((out (make-string-output-stream))
         (err (make-string-output-stream))
         (code (cli:run args :out out :err err)))
    (values code (get-output-stream-string out) (get-output-stream-string err))))

(test greets-the-named-person
  (multiple-value-bind (code out err) (run-cli "Ada")
    (is (eql 0 code))
    (is (string= (format nil "Hello, Ada!~%") out))
    (is (string= "" err))))

(test greets-the-world-without-arguments
  (multiple-value-bind (code out) (run-cli)
    (is (eql 0 code))
    (is (string= (format nil "Hello, world!~%") out))))

(test rejects-extra-arguments-with-usage
  (multiple-value-bind (code out err) (run-cli "Ada" "Lovelace")
    (is (eql 2 code))
    (is (string= "" out))
    (is (search "usage: hello-cli [name]" err))))
