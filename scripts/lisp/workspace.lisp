;;;; Bootstrap for every Lisp process scripts/ starts (scripts/lisp.sh).
;;;; Loaded right after .qlot/setup.lisp: registers this workspace's bricks with
;;;; ASDF, ignoring ~/common-lisp and other global source registries, and defines
;;;; the WS helpers the scripts call. Output is kept short on purpose: agents read
;;;; it, and every line costs tokens. Full details go to target/<tool>/<lisp>/<system>.log.

(defpackage #:ws
  (:use #:cl)
  (:export #:*root* #:run-toplevel #:check #:build #:expand #:serve-swank))

(in-package #:ws)

(defparameter *root*
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-parent-directory-pathname
    (uiop:pathname-directory-pathname *load-truename*)))
  "The workspace root directory.")

(defparameter *brick-dirs* '("components/" "bases/" "development/" "projects/")
  "Directories searched (recursively) for the workspace's .asd files.")

(defparameter *max-lines* 30
  "Most problem lines a tool prints; the rest are only in its log file.")

(asdf:initialize-source-registry
 `(:source-registry
   ,@(loop for dir in *brick-dirs*
           for path = (merge-pathnames dir *root*)
           when (uiop:directory-exists-p path)
             collect `(:tree ,path))
   (:directory ,(merge-pathnames "scripts/lisp/" *root*))
   :ignore-inherited-configuration))

;; ECL: keep the UIOP that came with its ASDF. Otherwise a "uiop" in .qlot/ (qlot
;; installs one when any .asd depends on "uiop") is compiled by ECL's ASDF 3.1.8,
;; which warns that the release lacks contrib/debug.lisp: a strict-compile failure.
#+ecl (asdf:register-immutable-system "uiop")

;; qlot's project-system-searcher walks the whole repository, fixtures included.
;; The source registry above is the only place systems may be found.
(let* ((sym (find-symbol "*SYSTEM-DEFINITION-SEARCH-FUNCTIONS*" "ASDF"))
       (value (and sym (boundp sym) (symbol-value sym))))
  (when (listp value)
    (setf (symbol-value sym)
          (remove-if (lambda (fn)
                       (let ((name (and (symbolp fn) (symbol-name fn))))
                         (and name (search "PROJECT-SYSTEM-SEARCHER" name))))
                     value))))

;; Redefining a package differently from its defpackage is an error, not a warning, in
;; this workspace's bricks. Libraries only warn: some (trivial-utf-8, through mgl-pax)
;; export more after their defpackage, which varies when their fresh fasl is loaded.
#+sbcl
(defmethod asdf:perform :around ((op asdf:operation) (component asdf:cl-source-file))
  (let ((sb-ext:*on-package-variance*
          (if (some (lambda (dir)
                      (uiop:subpathp (asdf:component-pathname component) (merge-pathnames dir *root*)))
                    *brick-dirs*)
              '(:error t)
              '(:warn t))))
    (call-next-method)))

(defvar *log* (make-broadcast-stream)
  "The current tool's full log (target/<tool>/<system>.log).")

;;; Small helpers

(defun one-line (text &optional (max 300))
  "TEXT with each whitespace run collapsed to one space, cut to MAX characters."
  (let ((words (uiop:split-string (substitute-if #\Space (lambda (c) (member c '(#\Tab #\Newline #\Return #\Page))) text))))
    (let ((line (format nil "~{~a~^ ~}" (remove "" words :test #'string=))))
      (if (> (length line) max) (concatenate 'string (subseq line 0 (- max 3)) "...") line))))

(defun print-limited (lines &optional (stream *standard-output*))
  "Print at most *MAX-LINES* of LINES, then how many were left out."
  (loop for line in lines for i from 0
        while (< i *max-lines*)
        do (format stream "~a~%" line))
  (when (> (length lines) *max-lines*)
    (format stream "... ~d more (see the log)~%" (- (length lines) *max-lines*))))

(defun tail-lines (text n)
  (let ((lines (uiop:split-string (string-right-trim '(#\Newline) text) :separator '(#\Newline))))
    (last lines n)))

(defparameter *lisp* #+sbcl "sbcl" #+ecl "ecl" #-(or sbcl ecl) "lisp"
  "This Lisp's name, as in :lisps: summary lines and log folders carry it.")

(defun log-path (tool system)
  (let ((path (merge-pathnames (format nil "target/~a/~a/~a.log" tool *lisp*
                                       (substitute #\_ #\/ system))
                               *root*)))
    (ensure-directories-exist path)
    path))

(defmacro with-log ((tool system) &body body)
  "Run BODY with *LOG* writing to target/TOOL/<lisp>/SYSTEM.log. The log is kept
when BODY is left early, as by QUIT or an error; WITH-OPEN-FILE would delete it."
  `(let ((*log* (open (log-path ,tool ,system) :direction :output
                                               :if-exists :supersede :if-does-not-exist :create
                                               ;; Failing checks print any value, also half a
                                               ;; character (U+D800), where SBCL would stop.
                                               :external-format #+sbcl '(:utf-8 :replacement #\?)
                                                                #-sbcl :default)))
     (unwind-protect (progn ,@body)
       (close *log*))))

(defun fiveam (name)
  "The FiveAM symbol NAME (FiveAM is only loaded with the test systems)."
  (or (uiop:find-symbol* name :fiveam nil)
      (error "FiveAM has no symbol ~a" name)))

;;; Compiled files of this workspace

(defvar *own-fasls* nil
  "The folder of compiled files that is this process's own, or NIL.")

(defun use-fresh-fasls ()
  "Compile this workspace's systems into a new folder, never using a file compiled
earlier. ASDF compares file times in whole seconds, so after a quick edit, or when an
older file is put back, it would take an outdated compiled file for a current one.
The folder is WS_FASLS (scripts/gate.sh and scripts/poly test make one for all their
steps) or this process's own, deleted when it quits. Libraries keep the usual cache."
  (let* ((shared (uiop:getenvp "WS_FASLS"))
         (dir (if shared
                  (uiop:ensure-directory-pathname shared)
                  (uiop:ensure-directory-pathname
                   (format nil "~atarget/fasls/~36r-~36r" (uiop:native-namestring *root*)
                           (get-universal-time) (random (expt 36 8) (make-random-state t)))))))
    (unless shared (setf *own-fasls* dir))
    (asdf:initialize-output-translations
     `(:output-translations
       ,@(loop for source in (cons "scripts/lisp/" *brick-dirs*)
               collect (list (uiop:wilden (merge-pathnames source *root*))
                             (uiop:wilden
                              (merge-pathnames (format nil "~a/~a" *lisp* source) dir))))
       :inherit-configuration))))

(defun delete-own-fasls ()
  (when *own-fasls*
    (uiop:delete-directory-tree *own-fasls* :if-does-not-exist :ignore
                                            :validate (lambda (dir)
                                                        (uiop:subpathp dir (merge-pathnames "target/fasls/" *root*))))
    (setf *own-fasls* nil)))

;;; Process control

(defun quit (code)
  (delete-own-fasls)
  (finish-output *log*)
  (finish-output *standard-output*)
  (finish-output *error-output*)
  (uiop:quit code))

(defun run-toplevel (thunk)
  "Call THUNK; exit 0 when it returns, 1 with a one-line message when it signals an error."
  (handler-case (progn (funcall thunk) (quit 0))
    (error (e)
      (format t "~&ERROR: ~a~%" (one-line (princ-to-string e)))
      (quit 1))))

;;; Loading

(defmacro capturing-output ((var) &body body)
  "Run BODY with standard and error output captured in VAR (a string stream), then
copy it to the log; if BODY exits non-locally (an error), also print its last lines."
  (let ((ok (gensym "OK")))
    `(let ((,var (make-string-output-stream))
           (,ok nil))
       (unwind-protect
            (multiple-value-prog1
                (let ((*standard-output* ,var)
                      (*error-output* ,var)
                      (*compile-verbose* nil) (*compile-print* nil) (*load-verbose* nil))
                  ,@body)
              (setf ,ok t))
         (let ((text (get-output-stream-string ,var)))
           (write-string text *log*)
           (unless ,ok
             (print-limited (tail-lines text *max-lines*))))))))

(defun load-quietly (system)
  "Load SYSTEM with Quicklisp, which fetches a missing library at the version
pinned in qlfile.lock. Its warnings are not ours to fix: they go to the log only.
System names must be lowercase: quickload lowercases them."
  (capturing-output (out)
    (handler-bind ((warning (lambda (w)
                              (format *log* "~&; ignored warning: ~a~%" w)
                              (let ((r (find-restart 'muffle-warning w)))
                                (when r (invoke-restart r))))))
      (uiop:symbol-call :ql :quickload system :silent t))))

(defun dependency-name (spec)
  "The system name in an ASDF :depends-on SPEC, or NIL for one we do not follow."
  (cond ((or (stringp spec) (symbolp spec)) (string-downcase (string spec)))
        ((and (consp spec) (eq (first spec) :version)) (dependency-name (second spec)))
        ((and (consp spec) (eq (first spec) :feature))
         (and (uiop:featurep (second spec)) (dependency-name (third spec))))
        (t nil)))

(defun dependencies (systems)
  "Every system the SYSTEMS depend on directly, except the SYSTEMS themselves."
  (let ((names '()))
    (dolist (system systems (nreverse names))
      (dolist (spec (asdf:system-depends-on (asdf:find-system system)))
        (let ((name (dependency-name spec)))
          (when (and name
                     (not (member name systems :test #'string-equal))
                     (not (member name names :test #'string-equal)))
            (push name names)))))))

(defun source-files (component)
  (cond ((typep component 'asdf:module)
         (mapcan #'source-files (copy-list (asdf:component-children component))))
        ((typep component 'asdf:cl-source-file) (list component))))

(defun delete-fasls (system)
  "Delete SYSTEM's compiled files, so loading it compiles every file again and
shows every warning. (ASDF's :force would also reload the .asd files.)"
  (let ((compile (asdf:make-operation 'asdf:compile-op)))
    (dolist (file (source-files (asdf:find-system system)))
      (mapc #'uiop:delete-file-if-exists (asdf:output-files compile file)))))

(defun ignorable-warning-p (w)
  "Warnings compile-strictly lets through: SBCL reports a macro as redefined when
the fasl loads right after its file was compiled. (A function defined twice is
still reported.)"
  (declare (ignorable w))
  #+sbcl (typep w 'sb-kernel:redefinition-with-defmacro)
  #-sbcl nil)

(defun warning-line (w)
  "One line for the warning W. While a file is compiled it names that file, from the workspace's
root. Undefined functions have none: they are known only when all files are compiled."
  (let ((file *compile-file-truename*))
    (one-line (format nil "~:[WARNING~;STYLE-WARNING~]: ~@[~a: ~]~a" (typep w 'style-warning)
                      (and file (uiop:native-namestring
                                 (uiop:enough-pathname file (truename *root*))))
                      w))))

(defun compile-strictly (systems)
  "Compile and load SYSTEMS from source (the dependencies are already loaded).
Every warning and style-warning they produce is a failure: an undefined function
or variable usually means a misspelled or invented symbol. (SBCL reports those
at compile time; ECL does not, so on ECL they surface as test errors.)"
  (let ((problems '()))
    (handler-case
        (capturing-output (out)
          (handler-bind ((warning (lambda (w)
                                    (unless (ignorable-warning-p w)
                                      (push (warning-line w) problems))
                                    (let ((r (find-restart 'muffle-warning w)))
                                      (when r (invoke-restart r))))))
            (mapc #'delete-fasls systems)
            (asdf:load-system (car (last systems)))))
      (error (e)
        (push (one-line (format nil "ERROR: ~a" e)) problems)))
    (when problems
      (format *log* "~&~{~a~%~}" (reverse problems))
      (print-limited (reverse problems))
      (format t "FAIL compile ~a (~a): ~d problem~:p~%" (first systems) *lisp* (length problems))
      (quit 1))))

;;; check

(defun suite-name (system)
  "The FiveAM suite of SYSTEM: a keyword spelled like the system, e.g. :acme.hello."
  (intern (string-upcase system) :keyword))

(defun failure-line (result)
  (format nil "~:[FAIL~;ERROR~] ~a: ~a"
          (typep result (fiveam "UNEXPECTED-TEST-FAILURE"))
          (funcall (fiveam "NAME") (funcall (fiveam "TEST-CASE") result))
          (one-line (princ-to-string (funcall (fiveam "REASON") result)))))

(defun run-suite (system)
  "Run SYSTEM's suite: one line per failure on standard output, FiveAM's full
explanation in the log. Returns true when every test passed."
  (let ((suite (suite-name system)))
    (unless (funcall (fiveam "GET-TEST") suite)
      (error "~a/test defines no FiveAM suite named ~s" system suite))
    (let* ((results (let ((*standard-output* *log*))
                      (progv (list (fiveam "*TEST-DRIBBLE*")) (list *log*)
                        (funcall (fiveam "RUN") suite))))
           (failed (remove-if-not (lambda (r) (typep r (fiveam "TEST-FAILURE"))) results))
           (skipped (count-if (lambda (r) (typep r (fiveam "TEST-SKIPPED"))) results)))
      (progv (list (fiveam "*TEST-DRIBBLE*")) (list *log*)
        (funcall (fiveam "EXPLAIN!") results))
      (print-limited (mapcar #'failure-line failed))
      (format t "~:[ok~;FAIL~] ~a (~a): ~d check~:p, ~d failed~[~:;, ~:*~d skipped~]~%"
              failed system *lisp* (length results) (length failed) skipped)
      (null failed))))

(defun check (system)
  "The Red -> Green loop for one system, in this fresh image: load its
dependencies quietly, compile SYSTEM and SYSTEM/test from source with warnings
as failures, then run its FiveAM suite. Exits 0 only when all of it passes."
  (use-fresh-fasls)
  (with-log ("check" system)
    (let* ((test-system (concatenate 'string system "/test"))
           (has-tests (asdf:find-system test-system nil))
           (systems (if has-tests (list system test-system) (list system))))
      (dolist (dependency (dependencies systems))
        (load-quietly dependency))
      (compile-strictly systems)
      (cond (has-tests (quit (if (run-suite system) 0 1)))
            (t (format t "ok ~a (~a): compiled, no test system~%" system *lisp*)
               (quit 0))))))

;;; build

#+ecl
(defun ecl-modules ()
  "The modules that come with ECL and that libraries here use, such as SOCKETS. A program does
not hold them: it must load them when it starts."
  (remove-if-not (lambda (module)
                   (probe-file (format nil "sys:~(~a~).fas" module)))
                 (set-difference *modules* '("ASDF" "CMP" "ECL-CDB") :test #'string-equal)))

#+ecl
(defun ecl-make-program (system)
  "ECL's ASDF 3.1.8 links a program without UIOP, so the binary dies at start
(\"Package UIOP/IMAGE ... has not been created\"). Build it with make-build:
load ECL's ASDF (with UIOP) first, then start like an SBCL program-op image."
  (let* ((sys (asdf:find-system system))
         (entry (asdf::component-entry-point sys))
         (out (asdf::component-build-pathname sys))
         (target (merge-pathnames out (asdf:system-source-directory sys))))
    (unless (and entry out)
      (error "~a needs :entry-point and :build-pathname to build a program" system))
    (ensure-directories-exist target)
    (asdf:make-build system :type :program :monolithic t
                            :move-here (uiop:pathname-directory-pathname target)
                            :prologue-code `(let ((*load-verbose* nil))
                                               (require :asdf)
                                               (mapc #'require ',(ecl-modules)))
                            :epilogue-code
                            `(progn (setf uiop:*image-dumped-p* :executable)
                                    (uiop:restore-image
                                     :entry-point (uiop:ensure-function ,entry)
                                     :lisp-interaction nil)))
    (unless (probe-file target)
      (error "ECL built no ~a" (uiop:native-namestring target)))))

(defun build (system)
  "Load SYSTEM and run its :build-operation (asdf:make), e.g. a project's binary."
  (use-fresh-fasls)
  (with-log ("build" system)
    (load-quietly system)
    (capturing-output (out)
      #+ecl (ecl-make-program system)
      #-ecl (asdf:make system))))

;;; expand

(defun expand (system form-text package-name &key all)
  "Load SYSTEM (and SYSTEM/test when that defines PACKAGE-NAME), read FORM-TEXT
in PACKAGE-NAME (no #. evaluation) and print its macroexpand-1, or its full
macroexpand when ALL. A gensym used twice prints as #1=#:G1 ... #1#."
  (load-quietly system)
  (let ((test-system (concatenate 'string system "/test")))
    (when (and (not (find-package (string-upcase package-name)))
               (asdf:find-system test-system nil))
      (load-quietly test-system)))
  (let* ((package (or (find-package (string-upcase package-name))
                      (error "No package named ~a (is it defined by ~a?)" package-name system)))
         (form (let ((*package* package) (*read-eval* nil))
                 (read-from-string form-text)))
         (expansion (if all (macroexpand form) (macroexpand-1 form))))
    (let ((*package* package) (*print-case* :downcase) (*print-right-margin* 100)
          (*print-pretty* t) (*print-circle* t) (*print-gensym* t))
      (format t "~s~%" expansion))))

;;; Swank, for people working from an editor

(defun write-file-atomically (path text)
  ;; No type on the temporary name: rename-file would copy it onto the target.
  (let ((tmp (make-pathname :name (concatenate 'string (pathname-name path) "-tmp")
                            :type nil :defaults path)))
    (with-open-file (s tmp :direction :output :if-exists :supersede)
      (write-string text s))
    (rename-file tmp path)))

(defun serve-swank (port-file)
  "Load the development system and Swank, start Swank on a free loopback port,
write that port to PORT-FILE, and serve until the process is stopped."
  (load-quietly "{{top_ns}}.development")
  (load-quietly "swank")
  (let ((port (uiop:symbol-call :swank :create-server :port 0 :dont-close t)))
    (write-file-atomically (merge-pathnames port-file *root*) (format nil "~d~%" port))
    (format t "Swank on 127.0.0.1:~d~%" port)
    (finish-output)
    (loop (sleep 3600))))
