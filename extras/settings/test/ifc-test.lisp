(defpackage #:{{top_ns}}.settings.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:settings #:{{top_ns}}.settings.ifc)))

(in-package #:{{top_ns}}.settings.ifc-test)

(def-suite :{{top_ns}}.settings :description "Public API of the settings component.")
(in-suite :{{top_ns}}.settings)

(defparameter *secret* "0123456789abcdef0123456789abcdef")

(defparameter *table*
  '((:name :env "NAME" :type :text :default "Shop" :about "x")
    (:workers :env "WORKERS" :type (:number -1 64) :default 4 :about "x")
    (:mail :env "MAIL" :type :yes-no :default t :about "x")
    (:store :env "STORE" :type (:one-of "memory" "sqlite") :default :memory :about "x")
    (:key :env "KEY" :type (:secret 32) :required t :about "x")
    (:hint :env "HINT" :type (:secret 4) :about "x")
    (:open-door :env "OPEN_DOOR" :type :yes-no :default nil :test-only t :about "nobody signs in")
    (:development :env "DEVELOPMENT" :type :yes-no :default nil :test-only t :about "for work")))

(defun read-these (&rest names-and-texts)
  (settings:read-settings
   :table *table*
   :environment (append (loop for (name text) on names-and-texts by #'cddr collect (cons name text))
                        (list (cons "KEY" *secret*)))))

(defun value (key &rest names-and-texts)
  (settings:setting (apply #'read-these names-and-texts) key))

(defun problems (&rest names-and-texts)
  (handler-case (progn (apply #'read-these names-and-texts) nil)
    (settings:wrong-settings (c) (settings:wrong-settings-problems c))))

(test what-is-not-set-or-empty-has-its-default
  (is (equal '("Shop" 4 t :memory nil nil)
             (mapcar #'value '(:name :workers :mail :store :hint :open-door))))
  (is (equal "Shop" (value :name "NAME" "")))
  (is (eql 4 (value :workers "WORKERS" ""))))

(test a-text-is-read-by-its-type
  (is (equal " a b " (value :name "NAME" " a b ")))
  (is (eql 64 (value :workers "WORKERS" "64")))
  (is (eql -1 (value :workers "WORKERS" "-1")))
  (is (eq :sqlite (value :store "STORE" "sqlite")))
  (is (null (value :mail "MAIL" "false")))
  (is (eq t (value :mail "MAIL" "true"))))

(test a-wrong-text-is-never-guessed
  (dolist (text '("False" "no" "0" "1" "yes" " true"))
    (is (equal '("MAIL must be true or false.") (problems "MAIL" text)) "~s" text))
  (dolist (text '("65" "-2" "4.0" "4 " "+4" "four" "-" "#.(quit)" "99999999999999999999"))
    (is (equal '("WORKERS must be a number from -1 to 64.") (problems "WORKERS" text)) "~s" text))
  (is (equal '("STORE must be one of memory, sqlite.") (problems "STORE" "SQLite"))))

(test all-that-is-wrong-is-said-at-once
  (is (equal '("WORKERS must be a number from -1 to 64." "MAIL must be true or false."
               "KEY must be 32 characters or more.")
             (problems "KEY" "swordfish" "MAIL" "x" "WORKERS" "x")))
  (is (equal '("KEY is missing. It must be 32 characters or more.") (problems "KEY" ""))))

(test a-secret-does-not-show-itself
  (let ((settings (read-these "HINT" "swordfish")))
    (is (equal *secret* (settings:reveal (settings:setting settings :key))))
    (is (null (settings:reveal nil)))
    (dolist (text (list (format nil "~a ~s" settings settings)
                        (let ((*print-readably* nil) (*print-pretty* t)) (prin1-to-string settings))
                        (format nil "~{~a~}" (settings:report settings :table *table*))
                        (format nil "~{~a~}" (problems "KEY" "swordfish"))))
      (is (not (search *secret* text)))
      (is (not (search "swordfish" text))))))

(test what-is-only-for-tests-needs-development
  (is (equal '("OPEN_DOOR is only for tests: it needs DEVELOPMENT=true.")
             (problems "OPEN_DOOR" "true")))
  (is (equal '("OPEN_DOOR is only for tests: it needs DEVELOPMENT=true.")
             (problems "OPEN_DOOR" "true" "DEVELOPMENT" "false")))
  (is (null (problems "OPEN_DOOR" "false")))
  (is (eq t (value :open-door "OPEN_DOOR" "true" "DEVELOPMENT" "true"))))

(test the-report-warns-and-says-what-was-changed
  (flet ((report (&rest arguments)
           (settings:report (apply #'read-these arguments) :table *table*)))
    (is (equal '("Settings: WORKERS=9, MAIL=false, STORE=sqlite, KEY=#<a secret>.")
               (report "WORKERS" "9" "MAIL" "false" "STORE" "sqlite")))
    (is (equal '("WARNING: OPEN_DOOR is set: nobody signs in. Never on a real server!"
                 "WARNING: DEVELOPMENT is set: for work. Never on a real server!"
                 "Settings: KEY=#<a secret>, OPEN_DOOR=true, DEVELOPMENT=true.")
               (report "OPEN_DOOR" "true" "DEVELOPMENT" "true")))))

(test a-key-that-is-not-there-is-an-error
  (signals error (settings:setting (read-these) :wrokers)))

(test the-table-of-the-program-can-be-read
  (let ((settings (settings:read-settings :environment '())))
    (is (equal "localhost" (settings:setting settings :host)))
    (is (eql 8080 (settings:setting settings :port)))
    (is (equal '("Settings: all as they come.") (settings:report settings))))
  (dolist (row {{top_ns}}.settings.core::*table*)
    (is (and (getf (rest row) :env) (getf (rest row) :about)
             (stringp ({{top_ns}}.settings.core::type-in-words (getf (rest row) :type))))
        "~s needs :env, :type and :about" (first row))))
