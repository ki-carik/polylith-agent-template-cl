(defpackage #:ws.poly.test
  (:use #:cl #:fiveam))

(in-package #:ws.poly.test)

(def-suite :ws.poly :description "Tests of the ws.poly workspace tool.")
(in-suite :ws.poly)

(defun fixture (name)
  (asdf:system-relative-pathname "ws.poly" (format nil "poly-test/fixtures/~a/" name)))

(defun first-or-empty (list)
  (or (first list) ""))

(defun violation-for (root rule)
  (find-if (lambda (v) (search (format nil ": ~a: " rule) v))
           (ws.poly:check-workspace root)))

(test clean-workspace-has-no-violations
  (is (null (ws.poly:check-workspace (fixture "clean")))))

(test core-leak-is-a-boundary-violation
  (is (find-if (lambda (v) (search ": boundary: " v)) (ws.poly:check-workspace (fixture "leak")))))

(test component-on-base-is-reported
  (is (find-if (lambda (v) (search ": base-dependency: " v)) (ws.poly:check-workspace (fixture "base-dep")))))

(test dependency-cycle-is-reported
  (let* ((vs (ws.poly:check-workspace (fixture "cycle")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search ": cycle: " v))
    (is (search "fx.hello -> fx.other -> fx.hello" v))))

(test missing-ifc-is-reported
  (let* ((vs (ws.poly:check-workspace (fixture "ifc-shape")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search "components/hello/src/ifc.lisp:1: ifc-shape: " v))))

(test ifc-with-extra-form-is-reported
  (let* ((vs (ws.poly:check-workspace (fixture "ifc-shape-extra")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search "components/hello/src/ifc.lisp:1: ifc-shape: " v))))

(test system-name-outside-top-package-is-reported
  (let* ((vs (ws.poly:check-workspace (fixture "system-name")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search "components/hello/other.hello.asd:1: system-name: " v))))

(test system-name-file-mismatch-is-reported
  (let* ((vs (ws.poly:check-workspace (fixture "system-name-file")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search "components/hello/wrong.asd:1: system-name: " v))))

(test comments-and-strings-mentioning-core-are-ignored
  (let* ((vs (ws.poly:check-workspace (fixture "comments")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search "bases/hello-cli/src/core.lisp:11: boundary: " v))
    (is (not (search "fx.a.core" v)))))

(test violations-carry-relative-file-and-line
  (let ((v (violation-for (fixture "leak") "boundary")))
    (is (search "bases/hello-cli/src/core.lisp:8: boundary: " (or v "")))))

(test dotted-top-package-is-handled
  (let* ((vs (ws.poly:check-workspace (fixture "dotted")))
         (v (first-or-empty vs)))
    (is (= 1 (length vs)))
    (is (search "bases/hello-cli/src/core.lisp:8: boundary: " v))
    (is (search "com.fx.hello.core::greet" v))))

(defparameter *repo-counter* 0)

(defun copy-dir-tree (from to)
  (ensure-directories-exist to)
  (dolist (file (uiop:directory-files from))
    (uiop:copy-file file (merge-pathnames (file-namestring file) to)))
  (dolist (dir (uiop:subdirectories from))
    (let ((name (car (last (pathname-directory dir)))))
      (copy-dir-tree dir (merge-pathnames (concatenate 'string name "/") to)))))

(defun run-git (root &rest args)
  (multiple-value-bind (out err code)
      (uiop:run-program (append (list "git" "-C" (namestring root)) args)
                        :output :string :error-output :output :ignore-error-status t)
    (declare (ignore err))
    (values out code)))

(defun make-temp-repo (fixture-name)
  (incf *repo-counter*)
  (let* ((base (merge-pathnames "target/poly-test/" (uiop:getcwd)))
         (root (merge-pathnames (format nil "~a-~d-~d/" fixture-name *repo-counter* (get-universal-time)) base)))
    (copy-dir-tree (fixture fixture-name) root)
    (run-git root "init" "-q")
    (run-git root "add" ".")
    (run-git root "-c" "user.name=Test" "-c" "user.email=test@example.com" "commit" "-qm" "initial")
    root))

(defun append-line (path line)
  (with-open-file (out path :direction :output :if-exists :append :if-does-not-exist :create)
    (write-line line out)))

(test affected-systems-follows-component-and-base-changes
  (let* ((root (make-temp-repo "comments"))
         (all '("fx.a" "fx.development" "fx.hello" "fx.hello-cli" "fx.projects.hello-cli")))
    (unwind-protect
         (progn
           (is (equal all (ws.poly:affected-systems root nil)))
           (run-git root "tag" "stable-x")
           (append-line (merge-pathnames "components/hello/src/core.lisp" root) ";; changed")
           (is (equal '("fx.development" "fx.hello" "fx.hello-cli" "fx.projects.hello-cli")
                      (ws.poly:affected-systems root nil)))
           (run-git root "checkout" "--" "components/hello/src/core.lisp")
           (append-line (merge-pathnames "bases/hello-cli/src/core.lisp" root) ";; changed")
           (is (equal '("fx.development" "fx.hello-cli" "fx.projects.hello-cli")
                      (ws.poly:affected-systems root nil)))
           (run-git root "checkout" "--" "bases/hello-cli/src/core.lisp")
           (append-line (merge-pathnames "workspace.sexp" root) ";; changed")
           (is (equal all (ws.poly:affected-systems root nil)))
           (run-git root "checkout" "--" "workspace.sexp")
           (with-open-file (out (merge-pathnames "components/a/src/extra.lisp" root)
                                :direction :output :if-exists :supersede :if-does-not-exist :create)
             (write-line ";; new" out))
           (is (equal '("fx.a") (ws.poly:affected-systems root nil)))
           (is (equal all (ws.poly:affected-systems root t))))
      (ignore-errors
        (uiop:delete-directory-tree root :validate t :if-does-not-exist :ignore)))))

;;; Review additions

(defun cleanup (root)
  (ignore-errors (uiop:delete-directory-tree root :validate t :if-does-not-exist :ignore)))

(test affected-systems-sees-a-file-moved-out-of-a-component
  (let ((root (make-temp-repo "comments")))
    (unwind-protect
         (progn
           (run-git root "tag" "stable-x")
           (run-git root "mv" "components/hello/src/core.lisp" "components/a/src/moved.lisp")
           (is (member "fx.hello" (ws.poly:affected-systems root nil) :test #'string=)))
      (cleanup root))))

(test asd-naming-a-package-that-is-not-loaded-is-readable
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (append-line (merge-pathnames "components/hello/fx.hello.asd" root)
                        "(defparameter *x* (not-loaded-pkg:thing 1 'other-pkg::sym))")
           (is (null (handler-case (ws.poly:check-workspace root)
                       (error (e) (list (princ-to-string e)))))))
      (cleanup root))))

(test brick-without-asd-is-reported
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (delete-file (merge-pathnames "components/hello/fx.hello.asd" root))
           (let ((v (violation-for root "system-name")))
             (is (stringp v))
             (is (search "components/hello/:1: system-name: " (or v "")))))
      (cleanup root))))

(test map-prints-each-function-as-a-call-form
  (is (member "  (greet name)  Return a greeting for NAME."
              (ws.poly:map-ifc (fixture "clean") "hello")
              :test #'string=)))

(test asd-with-a-nested-block-comment-is-readable
  ;; A lone quote after the inner |# must not hide the next form's package prefix.
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (append-line (merge-pathnames "components/hello/fx.hello.asd" root)
                        "#| outer #| inner |# a lone \" quote |#")
           (append-line (merge-pathnames "components/hello/fx.hello.asd" root)
                        "(defparameter *y* (not-loaded-pkg:thing 1))")
           (is (null (handler-case (ws.poly:check-workspace root)
                       (error (e) (list (princ-to-string e)))))))
      (cleanup root))))

(test affected-systems-tests-everything-after-a-toolchain-change
  (let* ((root (make-temp-repo "comments"))
         (all '("fx.a" "fx.development" "fx.hello" "fx.hello-cli" "fx.projects.hello-cli")))
    (unwind-protect
         (progn
           (run-git root "tag" "stable-x")
           (dolist (file '("qlfile" ".lisp-versions" "scripts/check.sh" "scripts/lisp.sh"))
             (let ((path (merge-pathnames file root)))
               (ensure-directories-exist path)
               (append-line path "# changed")
               (is (equal all (ws.poly:affected-systems root nil)) "after changing ~a" file)
               (delete-file path))))
      (cleanup root))))

;;; Bases have no ifc: development/ and projects/ wire them through their core
;;; package. Components and bases still may not use another component's core.

(test development-may-use-a-base-package
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (append-line (merge-pathnames "development/src/dev.lisp" root)
                        "(defun wire () (fx.hello-cli.core:main))")
           (is (null (handler-case (ws.poly:check-workspace root)
                       (error (e) (list (princ-to-string e)))))))
      (cleanup root))))

(test development-still-may-not-use-a-component-core
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (append-line (merge-pathnames "development/src/dev.lisp" root)
                        "(defun leak () (fx.hello.core:greet \"x\"))")
           (is (stringp (violation-for root "boundary"))))
      (cleanup root))))

(test project-may-use-a-base-package
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (let ((path (merge-pathnames "projects/hello-cli/src/main.lisp" root)))
             (ensure-directories-exist path)
             (with-open-file (out path :direction :output :if-exists :supersede
                                       :if-does-not-exist :create)
               (write-line "(defun wire () (fx.hello-cli.core:main))" out)))
           (is (null (handler-case (ws.poly:check-workspace root)
                       (error (e) (list (princ-to-string e)))))))
      (cleanup root))))

(test a-log-is-kept-when-its-body-is-left-early
  ;; check.sh leaves the body of with-log through quit, on success and on failure.
  (let ((path (ws::log-path "poly-test" "left-early")))
    (catch 'left
      (ws::with-log ("poly-test" "left-early")
        (write-string "kept" ws::*log*)
        (throw 'left nil)))
    (is (equal "kept" (and (probe-file path) (uiop:read-file-string path))))
    (uiop:delete-file-if-exists path)))

#+sbcl
(defun load-varying-system (name dir root)
  "Load a system in ROOT/DIR whose package exports more than its defpackage says, with
ROOT as the workspace. Returns :LOADED or :REFUSED."
  (let ((path (merge-pathnames (format nil "~a/~a/" dir name) root))
        (ws::*root* root))
    (ensure-directories-exist path)
    (flet ((file (file-name control)
             (with-open-file (out (merge-pathnames file-name path) :direction :output)
               (format out control name))))
      (file (format nil "~a.asd" name)
            "(asdf:defsystem \"~a\" :components ((:file \"code\")))")
      (file "code.lisp" "(defpackage #:~a (:use #:cl))
(export (intern \"MORE\" '#:~:*~a) '#:~:*~a)
(defpackage #:~:*~a (:use #:cl))"))
    (asdf:load-asd (merge-pathnames (format nil "~a.asd" name) path))
    (unwind-protect
         (let ((*error-output* (make-broadcast-stream)))
           (handler-case (handler-bind ((warning #'muffle-warning))
                           (asdf:load-system name)
                           :loaded)
             (error () :refused)))
      (asdf:clear-system name))))

#+sbcl
(test only-bricks-must-keep-to-their-defpackage
  ;; Some libraries export more after their defpackage; that must not stop a build.
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (progn
           (is (eq :loaded (load-varying-system "fx-varying-library" "libraries" root)))
           (is (eq :refused (load-varying-system "fx-varying-brick" "components" root))))
      (cleanup root))))

(test a-check-compiles-into-its-own-folder
  ;; Else a brick's compiled file from before an edit could pass for up to date: ASDF
  ;; compares file times, in whole seconds.
  (let ((fasl (first (asdf:output-files (asdf:make-operation 'asdf:compile-op)
                                        (asdf:find-component "ws.poly" "model")))))
    (is (uiop:subpathp fasl (merge-pathnames "target/fasls/" ws:*root*)))))

(defun strict-lines (root code)
  "What a check says about a brick in ROOT whose only file, components/fx/src/core.lisp, has CODE."
  (let ((path (merge-pathnames "components/fx/src/core.lisp" root)) (ws::*root* root) (lines '()))
    (ensure-directories-exist path)
    (with-open-file (out path :direction :output :if-exists :supersede) (write-string code out))
    (let ((*error-output* (make-broadcast-stream)) (*standard-output* (make-broadcast-stream)))
      (handler-bind ((warning (lambda (w)
                                (push (ws::warning-line w) lines)
                                (let ((r (find-restart 'muffle-warning w))) (when r (invoke-restart r))))))
        (uiop:delete-file-if-exists (compile-file path))))
    (reverse lines)))

(test a-warning-names-its-file
  (let ((root (make-temp-repo "clean")))
    (unwind-protect
         (let ((lines (strict-lines root "(defun f (x) 1)
(defun g () (h-that-nobody-wrote))")))
           (is (find-if (lambda (line) (and (search "components/fx/src/core.lisp: " line) (search "X" line))) lines)
               "~s" lines)
           (is (notany (lambda (line) (search (uiop:native-namestring root) line)) lines))
           ;; Without a file being compiled there is none to name.
           (is (equal "WARNING: odd"
                      (ws::warning-line (make-condition 'simple-warning :format-control "odd")))))
      (cleanup root))))
