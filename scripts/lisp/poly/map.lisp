#+sbcl (eval-when (:compile-toplevel :load-toplevel :execute)
         (require :sb-introspect))

(in-package #:ws.poly)

(defun quiet-call (function)
  (let ((sink (make-broadcast-stream)))
    (let ((*standard-output* sink)
          (*error-output* sink)
          (*trace-output* sink)
          (*compile-verbose* nil)
          (*compile-print* nil)
          (*load-verbose* nil)
          (*load-print* nil))
      (handler-bind ((warning
                       (lambda (warning)
                         (let ((restart (find-restart 'muffle-warning warning)))
                           (when restart (invoke-restart restart))))))
        (funcall function)))))

(defun quiet-load (system)
  (quiet-call (lambda ()
                (uiop:symbol-call :ql :quickload (string-downcase system) :silent t))))

(defun register-component-asd (workspace unit system)
  (unless (asdf:find-system system nil)
    (let ((form (find system (ws-unit-forms unit) :key #'sys-form-name :test #'string=)))
      (when form
        (let ((path (merge-pathnames (sys-form-file form) (workspace-root workspace))))
          (quiet-call (lambda () (asdf:load-asd path))))))))

(defun export-lambda-list (symbol)
  #+sbcl (sb-introspect:function-lambda-list symbol)
  #+ecl (and (fboundp symbol)
             (ignore-errors (values (ext:function-lambda-list symbol))))
  #-(or sbcl ecl)
         (let ((function (and (fboundp symbol) (symbol-function symbol))))
           (when function
             (multiple-value-bind (expression done name)
                 (function-lambda-expression function)
               (declare (ignore done name))
               (when (and (consp expression) (eq (first expression) 'lambda))
                 (second expression))))))

(defun format-lambda-list (symbol lambda-list)
  (let ((*print-case* :downcase)
        (*print-circle* nil)
        (*print-readably* nil)
        (*package* (or (symbol-package symbol) *package*)))
    ;; The parameters only, without the list's own parentheses: callers print
    ;; "(name params)". princ, not ~{~}, because a macro lambda list may be dotted.
    (let ((text (princ-to-string lambda-list)))
      (if (null lambda-list) "" (subseq text 1 (1- (length text)))))))

(defun doc-first-line (symbol kind)
  (let ((doc (documentation symbol kind)))
    (when (stringp doc)
      (let* ((newline (position #\Newline doc))
             (line (string-trim '(#\Space #\Tab #\Return #\Page)
                                (if newline (subseq doc 0 newline) doc))))
        (unless (string= line "") line)))))

(defun describe-export (symbol)
  (let ((name (string-downcase (symbol-name symbol))))
    (cond
      ((macro-function symbol)
       (let ((lambda-list (format-lambda-list symbol (export-lambda-list symbol)))
             (doc (doc-first-line symbol 'function)))
         (format nil "  [macro] (~a~@[ ~a~])~a" name (and (string/= lambda-list "") lambda-list)
                 (if doc (concatenate 'string "  " doc) ""))))
      ((fboundp symbol)
       (let ((lambda-list (format-lambda-list symbol (export-lambda-list symbol)))
             (doc (doc-first-line symbol 'function)))
         (format nil "  (~a~@[ ~a~])~a" name (and (string/= lambda-list "") lambda-list)
                 (if doc (concatenate 'string "  " doc) ""))))
      ((find-class symbol nil) (format nil "  [class] ~a" name))
      ((boundp symbol) (format nil "  [variable] ~a" name))
      (t nil))))

(defun exported-symbols (package)
  (let ((symbols '()))
    (do-external-symbols (symbol package) (push symbol symbols))
    (sort symbols #'string< :key (lambda (symbol) (string-downcase (symbol-name symbol))))))

(defun map-component-lines (workspace unit)
  (let* ((brick (ws-unit-name unit))
         (package-name (format nil "~a.~a.ifc" (workspace-top workspace) brick))
         (package (find-package (string-upcase package-name))))
    (append
     (list (format nil "~a (~a)" brick package-name))
     (when package
       (loop for symbol in (exported-symbols package)
             for line = (describe-export symbol)
             when line collect line)))))

(defun map-ifc (root &optional brick)
  (let* ((workspace (load-workspace root))
         (components (workspace-components workspace))
         (selected (if brick
                       (remove-if-not (lambda (unit) (string-equal (ws-unit-name unit) brick))
                                      components)
                       components)))
    (dolist (unit selected)
      (dolist (system (unit-primary-names unit))
        (register-component-asd workspace unit system)
        (quiet-load system)))
    (loop for unit in selected
          append (map-component-lines workspace unit))))
