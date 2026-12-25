(defpackage #:{{top_ns}}.settings.core
  (:use #:cl)
  (:documentation "Reads the settings that table.lisp names from the environment, and checks them.")
  (:export #:read-settings #:setting #:report #:reveal #:wrong-settings #:wrong-settings-problems))

(in-package #:{{top_ns}}.settings.core)

(define-condition wrong-settings (error)
  ((problems :initarg :problems :reader wrong-settings-problems))
  (:documentation "Some settings cannot be used. PROBLEMS has a sentence for each, with the name of
the variable and what it must be, never its value.")
  (:report (lambda (c stream) (format stream "~{~a~^~%~}" (wrong-settings-problems c)))))

;;; A secret is in a box that hides it, so that no log and no error message shows it.

(defstruct (secret (:constructor make-secret (text)) (:copier nil) (:predicate nil))
  (text "" :type string :read-only t))

(defmethod print-object ((secret secret) stream)
  (print-unreadable-object (secret stream)
    (write-string "a secret" stream)))

(defun reveal (secret)
  "The text of SECRET, or NIL for NIL. Call it only where the text is needed."
  (and secret (secret-text secret)))

;;; Types. Each has what the text must be, in words, and how it is read: the value, and true when
;;; the text is right.

(defun type-in-words (type)
  (destructuring-bind (name &rest arguments) (uiop:ensure-list type)
    (ecase name
      (:text "a text")
      (:yes-no "true or false")
      (:number (format nil "a number from ~d to ~d" (first arguments) (second arguments)))
      (:one-of (format nil "one of ~{~a~^, ~}" arguments))
      (:secret (format nil "~d characters or more" (first arguments))))))

(defun read-text (type text)
  (destructuring-bind (name &rest arguments) (uiop:ensure-list type)
    (ecase name
      (:text (values text t))
      (:yes-no (values (string= text "true")
                       (member text '("true" "false") :test #'string=)))
      (:number (let ((number (and (every (lambda (char) (find char "-0123456789")) text)
                                  (ignore-errors (parse-integer text)))))
                 (values number (and number (<= (first arguments) number (second arguments))))))
      (:one-of (values (intern (string-upcase text) :keyword)
                       (member text arguments :test #'string=)))
      (:secret (values (make-secret text) (<= (first arguments) (length text)))))))

;;; Reading

(defvar *table*)

(defun value-and-problem (row text development)
  "The value of the setting ROW for TEXT, which is NIL or empty when it is not set; or NIL and what
is wrong."
  (destructuring-bind (key &key env type default required test-only about) row
    (declare (ignore key about))
    (if (plusp (length text))
        (multiple-value-bind (value right) (read-text type text)
          (cond ((not right) (values nil (format nil "~a must be ~a." env (type-in-words type))))
                ((and test-only (not development) (not (equal value default)))
                 (values nil (format nil "~a is only for tests: it needs DEVELOPMENT=true." env)))
                (t value)))
        (values default
                (and required
                     (format nil "~a is missing. It must be ~a." env (type-in-words type)))))))

(defun read-settings (&key (environment nil environment-p) (table *table*))
  "The settings of TABLE, for SETTING, from the environment of the program, or from ENVIRONMENT, an
alist of names and texts. What is not set, or empty, has its default. Signals WRONG-SETTINGS with
all that is wrong."
  (flet ((text (name)
           (if environment-p
               (cdr (assoc name environment :test #'string=))
               (uiop:getenv name))))
    (let ((problems '()) (settings '())
          (development (equal "true" (text "DEVELOPMENT"))))
      (dolist (row table)
        (multiple-value-bind (value problem)
            (value-and-problem row (text (getf (rest row) :env)) development)
          (when problem (push problem problems))
          (push (cons (first row) value) settings)))
      (when problems (error 'wrong-settings :problems (nreverse problems)))
      (nreverse settings))))

(defun setting (settings key)
  "The value of KEY in SETTINGS, as READ-SETTINGS returns them. An error for a KEY there is not."
  (cdr (or (assoc key settings) (error "There is no setting ~s: see the table of settings." key))))

(defun in-words (value)
  (case value
    ((t) "true")
    ((nil) "false")
    (t (if (keywordp value) (string-downcase value) (princ-to-string value)))))

(defun report (settings &key (table *table*))
  "Lines for the log at the start: a warning for each setting that is only for tests, then what
differs from the default. Secrets are not shown."
  (loop with warnings = '() and changed = '()
        for (key . row) in table
        for value = (setting settings key)
        for env = (getf row :env)
        do (unless (equal value (getf row :default))
             (push (format nil "~a=~a" env (in-words value)) changed)
             (when (getf row :test-only)
               (push (format nil "WARNING: ~a is set: ~a. Never on a real server!" env
                             (getf row :about))
                     warnings)))
        finally (return (append (nreverse warnings)
                                (list (format nil "Settings: ~:[all as they come~;~:*~{~a~^, ~}~]."
                                              (nreverse changed)))))))
