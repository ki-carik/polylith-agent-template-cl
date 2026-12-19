(defpackage #:com.fx.hello-cli.core-test
  (:use #:cl #:fiveam)
  (:import-from #:com.fx.hello-cli.core #:main))

(in-package #:com.fx.hello-cli.core-test)

(def-suite :com.fx.hello-cli)
(in-suite :com.fx.hello-cli)
