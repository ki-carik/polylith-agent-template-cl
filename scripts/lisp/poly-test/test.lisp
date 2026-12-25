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
           (is (equal '("fx.a" "fx.development") (ws.poly:affected-systems root nil)))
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

(test poly-test-reads-half-a-character
  ;; ECL prints U+D800 as three octets that are no UTF-8. One such line must not end the whole run.
  (let* ((root (make-temp-repo "clean")) (script (merge-pathnames "scripts/check.sh" root)))
    (unwind-protect
         (progn
           (ensure-directories-exist script)
           (with-open-file (out script :direction :output)
             (format out "#!/bin/sh~%printf 'got \\355\\240\\200\\nFAIL fx.a (ecl): 1 failed\\n'; exit 1~%"))
           (uiop:run-program (list "chmod" "+x" (namestring script)))
           (is (equal '("FAIL fx.a (ecl): 1 failed" nil)
                      (multiple-value-list (ws.poly.cli::run-check root "fx.a" "ecl")))))
      (cleanup root))))

(test a-log-takes-half-a-character
  ;; A failing check prints the values it compared, whatever is in them: U+D800 alone has no UTF-8.
  (let ((path (ws::log-path "poly-test" "half-a-character")))
    (finishes (ws::with-log ("poly-test" "half-a-character")
                (format ws::*log* "é~aafter" (code-char #xD800))))
    (let ((text (uiop:read-file-string path :external-format :latin-1)))
      (is (uiop:string-prefix-p (map 'string #'code-char '(#xC3 #xA9)) text))
      (is (uiop:string-suffix-p text "after")))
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
  ;; compares file times, in whole seconds. Only a check (scripts/check.sh) has a log
  ;; open and such a folder; asdf:test-system on its own has neither.
  (if (typep ws::*log* 'broadcast-stream)
      (skip "not run by scripts/check.sh")
      (let ((fasl (first (asdf:output-files (asdf:make-operation 'asdf:compile-op)
                                            (asdf:find-component "ws.poly" "model")))))
        (is (uiop:subpathp fasl (merge-pathnames "target/fasls/" ws:*root*))))))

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

;;; What a system loads: providers, development/ and undeclared dependencies

(defun write-text (root file control &rest args)
  (let ((path (merge-pathnames file root)))
    (ensure-directories-exist path)
    (with-open-file (out path :direction :output :if-exists :supersede :if-does-not-exist :create)
      (format out "~?~%" control args))))

(defun write-component (root name deps &key uses test-deps test-uses)
  "Write component NAME to ROOT. DEPS and TEST-DEPS are the bricks its system and its
test system depend on; USES and TEST-USES those whose ifc its code and its test use."
  (flet ((file (control &rest args) (format nil "components/~a/~?" name control args))
         (code (package bricks)
           (format nil "(defpackage #:fx.~a.~a~%  (:use #:cl)~{~%  (:import-from #:fx.~a.ifc)~})"
                   name package bricks)))
    (write-text root (file "fx.~a.asd" name)
                "(defsystem \"fx.~a\"~%  :depends-on (~{\"fx.~a\"~^ ~}))
(defsystem \"fx.~:*~:*~a/test\"~%  :depends-on (\"fx.~:*~a\" \"fiveam\"~*~{ \"fx.~a\"~}))"
                name deps test-deps)
    (write-text root (file "src/core.lisp") "~a" (code "core" uses))
    (write-text root (file "src/ifc.lisp") "(defpackage #:fx.~a.ifc (:use))" name)
    (write-text root (file "test/ifc-test.lisp") "~a" (code "ifc-test" test-uses))))

(defun write-system (root file name deps)
  (write-text root file "(defsystem \"~a\"~%  :depends-on (~{\"fx.~a\"~^ ~}))" name deps))

(defun write-development (root &rest deps)
  (write-system root "development/fx.development.asd" "fx.development" deps))

(defun write-project (root &rest deps)
  (write-system root "projects/hello-cli/fx.projects.hello-cli.asd" "fx.projects.hello-cli" deps))

(defmacro with-workspace ((root) &body body)
  "Run BODY with ROOT a copy of the clean fixture, deleted afterwards."
  `(let ((,root (make-temp-repo "clean")))
     (unwind-protect (progn ,@body)
       (cleanup ,root))))

(defun write-payment (root &key (live t))
  "The payment service of the guide, Section 7, and a shop that calls it."
  (write-component root "payment" '())
  (write-component root "payment-fake" '("payment") :uses '("payment"))
  (when live (write-component root "payment-live" '("payment") :uses '("payment")))
  (write-component root "shop" '("payment") :uses '("payment") :test-deps '("payment-fake"))
  (write-development root "hello" "hello-cli" "shop" "payment-fake")
  (write-project root "hello-cli" "shop" "payment-live"))

(test a-service-wired-as-the-guide-says-is-fine
  ;; The shop's test system loads the fake; the project does not load test systems.
  (with-workspace (root)
    (write-payment root)
    (is (equal '() (ws.poly:check-workspace root)))))

(test a-project-with-the-fake-and-the-live-provider-is-reported
  (with-workspace (root)
    (write-payment root)
    (write-project root "hello-cli" "shop" "payment-fake" "payment-live")
    (is (equal '("projects/hello-cli/fx.projects.hello-cli.asd:1: provider: fx.projects.hello-cli loads the fake fx.payment-fake; a project ships fx.payment-live only")
               (ws.poly:check-workspace root)))))

(test a-fake-that-another-brick-brings-is-reported-with-the-way-it-came
  (with-workspace (root)
    (write-payment root)
    (write-component root "shop" '("payment" "payment-fake") :uses '("payment"))
    (is (equal '("projects/hello-cli/fx.projects.hello-cli.asd:1: provider: fx.projects.hello-cli loads the fake fx.payment-fake (fx.shop -> fx.payment-fake); a project ships fx.payment-live only")
               (ws.poly:check-workspace root)))))

(test a-project-without-the-live-provider-is-reported
  (with-workspace (root)
    (write-payment root)
    (write-project root "hello-cli" "shop")
    (is (equal '("projects/hello-cli/fx.projects.hello-cli.asd:1: provider: fx.projects.hello-cli loads fx.payment without a provider: add fx.payment-live to its :depends-on")
               (ws.poly:check-workspace root)))))

(test a-live-provider-that-is-not-written-yet-is-not-asked-for
  (with-workspace (root)
    (write-payment root :live nil)
    (write-project root "hello-cli" "shop")
    (is (equal '() (ws.poly:check-workspace root)))
    ;; The fake stays out of a project all the same.
    (write-project root "hello-cli" "shop" "payment-fake")
    (is (search "loads the fake fx.payment-fake" (or (violation-for root "provider") "")))))

(test a-project-that-does-not-use-the-service-needs-no-provider
  (with-workspace (root)
    (write-payment root)
    (write-project root "hello-cli")
    (is (equal '() (ws.poly:check-workspace root)))))

(test a-live-provider-in-development-is-reported
  (with-workspace (root)
    (write-payment root)
    (write-development root "hello" "hello-cli" "shop" "payment-fake" "payment-live")
    (is (equal '("development/fx.development.asd:1: provider: fx.development loads the live fx.payment-live; development loads fx.payment-fake only")
               (ws.poly:check-workspace root)))))

(test a-name-that-only-ends-in-live-is-no-provider
  ;; A service is a component with a -fake that depends on it.
  (with-workspace (root)
    (write-component root "chat" '())
    (write-component root "chat-live" '("chat"))
    (write-development root "hello" "hello-cli" "chat" "chat-live")
    (write-project root "hello-cli" "chat")
    (is (equal '() (ws.poly:check-workspace root)))))

(test a-brick-that-development-does-not-load-is-reported
  (with-workspace (root)
    (write-component root "shop" '())
    (is (equal '("development/fx.development.asd:1: development: fx.shop is not loaded: add it to :depends-on")
               (ws.poly:check-workspace root)))
    ;; Its test system does not count: (dev:reload) does not load that.
    (append-line (merge-pathnames "development/fx.development.asd" root)
                 "(defsystem \"fx.development/test\" :depends-on (\"fx.shop\"))")
    (is (stringp (violation-for root "development")))
    ;; Loaded through another brick is loaded.
    (write-component root "cart" '("shop"))
    (write-development root "hello-cli" "cart")
    (is (equal '() (ws.poly:check-workspace root)))))

(test a-base-that-development-does-not-load-is-reported
  (with-workspace (root)
    (write-development root "hello")
    (is (equal '("development/fx.development.asd:1: development: fx.hello-cli is not loaded: add it to :depends-on")
               (ws.poly:check-workspace root)))))

(test a-workspace-without-development-is-fine
  (with-workspace (root)
    (uiop:delete-directory-tree (merge-pathnames "development/" root) :validate t)
    (is (equal '() (ws.poly:check-workspace root)))))

(test a-brick-used-without-being-declared-is-reported
  ;; It compiles as long as another dependency happens to load it.
  (with-workspace (root)
    (write-component root "shop" '())
    (write-component root "cart" '("shop") :uses '("shop"))
    (write-component root "till" '("cart") :uses '("cart" "shop"))
    (write-development root "hello-cli" "till")
    (is (equal '("components/till/src/core.lisp:4: undeclared: uses fx.shop.ifc: add fx.shop to :depends-on of fx.till")
               (ws.poly:check-workspace root)))))

(test a-brick-used-twice-in-a-file-is-reported-once
  (with-workspace (root)
    (write-component root "shop" '())
    (write-component root "till" '() :uses '("shop"))
    (append-line (merge-pathnames "components/till/src/core.lisp" root) "(fx.shop.ifc:pay)")
    (write-development root "hello-cli" "till" "shop")
    (is (= 1 (length (ws.poly:check-workspace root))))))

(test what-only-a-test-uses-may-be-declared-by-the-test-system
  (with-workspace (root)
    (write-component root "shop" '())
    (write-component root "till" '() :test-deps '("shop") :test-uses '("shop"))
    (write-development root "hello-cli" "till" "shop")
    (is (equal '() (ws.poly:check-workspace root)))
    ;; The code itself cannot count on the test system.
    (write-component root "till" '() :uses '("shop") :test-deps '("shop"))
    (is (equal '("components/till/src/core.lisp:3: undeclared: uses fx.shop.ifc: add fx.shop to :depends-on of fx.till")
               (ws.poly:check-workspace root)))
    (write-component root "till" '() :test-uses '("shop"))
    (is (equal '("components/till/test/ifc-test.lisp:3: undeclared: uses fx.shop.ifc: add fx.shop to :depends-on of fx.till/test")
               (ws.poly:check-workspace root)))))
