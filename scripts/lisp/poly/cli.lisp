(in-package #:ws.poly.cli)

(defun env-args ()
  (let ((count (parse-integer (or (uiop:getenv "POLY_ARG_COUNT") "0") :junk-allowed t)))
    (loop for i from 1 to count
          collect (or (uiop:getenv (format nil "POLY_ARG_~d" i)) ""))))

(defun print-lines (lines)
  (dolist (line lines)
    (format t "~a~%" line)))

(defun cmd-check (root)
  (let ((violations (ws.poly:check-workspace root)))
    (if violations
        (progn
          (loop for violation in violations
                for i from 0
                while (< i 30)
                do (format t "~a~%" violation))
          (when (> (length violations) 30)
            (format t "... ~d more~%" (- (length violations) 30)))
          (format t "poly check: ~d violations~%" (length violations))
          (finish-output)
          (uiop:quit 1))
        (multiple-value-bind (components bases projects)
            (ws.poly::workspace-counts root)
          (format t "poly check: ok (~d components, ~d bases, ~d projects)~%"
                  components bases projects)))))

(defun parse-test-args (args)
  "Returns ALL and the Lisp named by --lisp, or NIL for every Lisp in :lisps."
  (let ((all nil) (impl nil) (rest args))
    (loop while rest do
      (let ((arg (pop rest)))
        (cond
          ((string-equal arg ":all") (setf all t))
          ((string-equal arg "--lisp") (setf impl (or (pop rest) "")))
          (t (error "unknown test option: ~a" arg)))))
    (values all impl)))

(defun last-line (text)
  (let ((lines (remove "" (mapcar (lambda (line) (string-trim '(#\Space #\Tab #\Return) line))
                                  (uiop:split-string text :separator '(#\Newline)))
                       :test #'string=)))
    (car (last lines))))

(defun starts-with-p (prefix string)
  (and (>= (length string) (length prefix))
       (string= prefix string :end1 (length prefix) :end2 (length prefix))))

(defun run-program-text (command directory)
  "The output and exit code of COMMAND. ECL prints half a character (U+D800) as octets that
are no UTF-8: they become ?, where reading them would stop everything."
  (multiple-value-bind (output err code)
      (handler-bind (#+ecl (ext:stream-decoding-error
                             (lambda (c) (invoke-restart (find-restart 'use-value c) #\?))))
        (uiop:run-program command :directory directory
                                  :output :string
                                  :error-output :output
                                  :external-format #+sbcl '(:utf-8 :replacement #\?)
                                                   #-sbcl :default
                                  :ignore-error-status t))
    (declare (ignore err))
    (values output code)))

(defun run-check (root system impl)
  (let ((script (namestring (merge-pathnames "scripts/check.sh" root))))
    (multiple-value-bind (output code)
        (run-program-text (list script system "--lisp" impl) (namestring root))
      (let ((line (last-line output))
            (ok (zerop code)))
        (values
         (cond
           ((and line (or (starts-with-p "ok " line) (starts-with-p "FAIL " line))) line)
           (ok (format nil "ok ~a" system))
           (t (format nil "FAIL ~a~@[: ~a~]" system line)))
         ok)))))

(defun workspace-lisps (root)
  "The Lisps in :lisps of workspace.sexp, as scripts/lisps.sh prints them."
  (uiop:run-program (list (namestring (merge-pathnames "scripts/lisps.sh" root)))
                    :directory (namestring root) :output :lines))

(defun cmd-test (root args)
  (multiple-value-bind (all impl) (parse-test-args args)
    (let ((failed nil)
          (lisps (if impl (list impl) (workspace-lisps root))))
      (dolist (lisp lisps)
        (dolist (system (ws.poly:affected-systems root all))
          (multiple-value-bind (line ok) (run-check root system lisp)
            (format t "~a~%" line)
            (unless ok (setf failed t)))))
      (when failed
        (finish-output)
        (uiop:quit 1)))))

(defun main ()
  (handler-case (run (env-args))
    (error (e)
      (format *error-output* "poly: ERROR: ~a~%"
              (substitute #\Space #\Newline (princ-to-string e)))
      (finish-output *error-output*)
      (uiop:quit 1))))

(defun run (args)
  (let* ((command (pop args))
         (root (uiop:getcwd)))
    (cond
      ((string-equal command "check") (cmd-check root))
      ((string-equal command "info") (print-lines (ws.poly:info root)))
      ((string-equal command "map") (print-lines (ws.poly:map-ifc root (first args))))
      ((string-equal command "test") (cmd-test root args))
      (t
       (format *error-output*
               "usage: scripts/poly check|info|map [brick]|test [:all] [--lisp sbcl|ecl]~%")
       (finish-output *error-output*)
       (uiop:quit 2)))))
