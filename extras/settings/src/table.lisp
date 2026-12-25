(in-package #:{{top_ns}}.settings.core)

;;; Every setting of this program. Add yours here; README.md says how to choose the words.

(defparameter *table*
  '((:host :env "HOST" :type :text :default "localhost"
     :about "the address the server listens at; localhost is reached only from this computer")
    (:port :env "PORT" :type (:number 1 65535) :default 8080
     :about "the port the server listens at")
    (:development :env "DEVELOPMENT" :type :yes-no :default nil :test-only t
     :about "this is a computer to develop at, where settings only for tests are allowed"))
  "(key :env variable :type type :default value :required t :test-only t :about words) for each.")
