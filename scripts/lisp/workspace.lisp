;;;; Bootstrap for every Lisp process scripts/ starts (scripts/lisp.sh).
;;;; Loaded right after .qlot/setup.lisp: registers this workspace's bricks with
;;;; ASDF, ignoring ~/common-lisp and other global source registries, and defines
;;;; the WS helpers the scripts call.

(defpackage #:ws
  (:use #:cl)
  (:export #:*root* #:run-toplevel #:check #:build))

(in-package #:ws)

(defparameter *root*
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-parent-directory-pathname
    (uiop:pathname-directory-pathname *load-truename*)))
  "The workspace root directory.")

(defparameter *brick-dirs* '("components/" "bases/" "development/" "projects/")
  "Directories searched (recursively) for the workspace's .asd files.")

(asdf:initialize-source-registry
 `(:source-registry
   ,@(loop for dir in *brick-dirs*
           for path = (merge-pathnames dir *root*)
           when (uiop:directory-exists-p path)
             collect `(:tree ,path))
   :ignore-inherited-configuration))

(defun quit (code)
  (finish-output *standard-output*)
  (finish-output *error-output*)
  (uiop:quit code))

(defun run-toplevel (thunk)
  "Call THUNK; exit 0 when it returns, 1 with a one-line message when it signals an error."
  (handler-case (progn (funcall thunk) (quit 0))
    (error (e)
      (format *error-output* "~&ERROR: ~a~%" e)
      (quit 1))))

(defun suite-name (system)
  "The FiveAM suite of SYSTEM: a keyword spelled like the system, e.g. :acme.hello."
  (intern (string-upcase system) :keyword))

(defun load-quietly (system)
  "Load SYSTEM with Quicklisp, which fetches a missing library at the version
pinned in qlfile.lock, keeping compiler chatter out of the output unless the
load fails. System names must be lowercase: quickload lowercases them."
  (let ((log (make-string-output-stream))
        (ok nil))
    (unwind-protect
         (let ((*standard-output* log)
               (*compile-verbose* nil) (*compile-print* nil) (*load-verbose* nil))
           (uiop:symbol-call :ql :quickload system :silent t)
           (setf ok t))
      (unless ok
        (write-string (get-output-stream-string log) *error-output*)))))

(defun check (system)
  "Load SYSTEM in this fresh image and run its FiveAM suite from SYSTEM/test, if
that test system exists. Exits 0 only when every test passes."
  (let ((test-system (concatenate 'string system "/test")))
    (cond ((asdf:find-system test-system nil)
           (load-quietly test-system)
           (let ((suite (suite-name system)))
             (unless (uiop:symbol-call :fiveam :get-test suite)
               (error "~a defines no FiveAM suite named ~s" test-system suite))
             (quit (if (uiop:symbol-call :fiveam :run! suite) 0 1))))
          (t
           (load-quietly system)
           (format t "~&~a loaded; it has no test system.~%" system)
           (quit 0)))))

(defun build (system)
  "Load SYSTEM and run its :build-operation (asdf:make), e.g. a project's binary."
  (load-quietly system)
  (asdf:make system))
