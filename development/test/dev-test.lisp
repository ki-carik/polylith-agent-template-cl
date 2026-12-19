(defpackage #:{{top_ns}}.dev-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:dev #:{{top_ns}}.dev)))

(in-package #:{{top_ns}}.dev-test)

(def-suite :{{top_ns}}.development :description "The development lifecycle.")
(in-suite :{{top_ns}}.development)

(defun recording-parts (log &key fail-on)
  "Parts :a :b :c that push (:start key) and (:stop key) onto the list in the cons
LOG; the part named FAIL-ON signals an error when started."
  (loop for key in '(:a :b :c)
        collect (let ((key key))
                  (list key
                        (lambda (config)
                          (when (eq key fail-on) (error "boom"))
                          (push (list :start key) (car log))
                          (list :part key :port (getf config :port)))
                        (lambda (value)
                          (push (list :stop (getf value :part)) (car log)))))))

(defmacro with-clean-system (&body body)
  `(unwind-protect (progn (dev:stop) ,@body) (dev:stop)))

(test start-runs-parts-in-order-with-merged-config
  (with-clean-system
    (let ((log (list nil)))
      (is (equal '(:running t :parts (:a :b :c) :config (:port 1234))
                 (dev:start :port 1234 :parts (recording-parts log))))
      (is (equal '((:start :a) (:start :b) (:start :c)) (reverse (car log)))))))

(test stop-runs-in-reverse-and-is-idempotent
  (with-clean-system
    (let ((log (list nil)))
      (dev:start :port 1 :parts (recording-parts log))
      (setf (car log) nil)
      (is (equal '(:running nil :parts () :config ()) (dev:stop)))
      (is (equal '((:stop :c) (:stop :b) (:stop :a)) (reverse (car log))))
      (setf (car log) nil)
      (dev:stop)
      (is (null (car log))))))

(test failed-start-stops-started-parts-and-rethrows
  (with-clean-system
    (let ((log (list nil)))
      (signals error (dev:start :port 1 :parts (recording-parts log :fail-on :c)))
      (is (equal '((:start :a) (:start :b) (:stop :b) (:stop :a)) (reverse (car log))))
      (is (null (getf (dev:status) :running))))))

(test failed-stop-is-reported-and-the-others-still-stop
  (with-clean-system
    (let ((log (list nil))
          (*error-output* (make-string-output-stream)))
      (dev:start :port 1
                 :parts (list (first (recording-parts log))
                              (list :bad (lambda (c) c) (lambda (v) (declare (ignore v)) (error "stuck")))))
      (dev:stop)
      (is (equal '((:start :a) (:stop :a)) (reverse (car log))))
      (is (search "stopping BAD failed: stuck"
                  (get-output-stream-string *error-output*))))))

(test default-config-reads-port-from-the-environment
  (is (integerp (getf (dev:default-config) :port))))
