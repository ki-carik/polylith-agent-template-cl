(defpackage #:fx.hello-cli.core-test
  (:use #:cl #:fiveam)
  (:import-from #:fx.hello-cli.core #:main))

(in-package #:fx.hello-cli.core-test)

(def-suite :fx.hello-cli)
(in-suite :fx.hello-cli)
