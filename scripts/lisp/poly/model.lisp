(in-package #:ws.poly)

(defstruct ws-unit
  name
  kind
  dir
  relative-dir
  forms)

(defstruct sys-form
  name
  deps
  file
  line
  test-p
  primary)

(defstruct workspace
  root
  top
  units)

(defun symbol-named-p (object string)
  (and (symbolp object) (string-equal (symbol-name object) string)))

(defun defsystem-form-p (form)
  (and (consp form) (symbol-named-p (first form) "defsystem")))

(defun defpackage-form-p (form)
  (and (consp form) (symbol-named-p (first form) "defpackage")))

(defun test-name-p (name)
  (ends-with-p "/test" name))

(defun primary-of-name (name)
  (if (test-name-p name)
      (subseq name 0 (- (length name) 5))
      name))

(defun form-name (form)
  (let ((raw (second form)))
    (cond
      ((stringp raw) (string-downcase raw))
      ((symbolp raw) (string-downcase (symbol-name raw)))
      (t ""))))

(defun extract-dep-name (spec)
  (cond
    ((stringp spec) (string-downcase spec))
    ((symbolp spec) (string-downcase (symbol-name spec)))
    ((and (consp spec) (symbol-named-p (first spec) "version"))
     (extract-dep-name (second spec)))
    ((and (consp spec) (symbol-named-p (first spec) "feature"))
     (extract-dep-name (third spec)))
    (t nil)))

(defun form-deps (form)
  (loop for (key value) on (cddr form) by #'cddr
        when (symbol-named-p key "depends-on")
          return (loop for spec in (if (listp value) value (list value))
                       for name = (extract-dep-name spec)
                       when name collect name)))

(defun read-unit-forms (root dir)
  (loop for asd in (list-asd-files dir)
        for rel = (relative-path root asd)
        append (loop for entry in (read-forms-with-lines asd)
                     for form = (car entry)
                     for line = (cdr entry)
                     when (defsystem-form-p form)
                       collect (let* ((name (form-name form))
                                      (test-p (test-name-p name)))
                                 (make-sys-form :name name
                                                :deps (form-deps form)
                                                :file rel
                                                :line line
                                                :test-p test-p
                                                :primary (primary-of-name name))))))

(defun make-unit (root kind dir name)
  (make-ws-unit :name name
                :kind kind
                :dir dir
                :relative-dir (relative-path root dir)
                :forms (read-unit-forms root dir)))

(defun read-top-package (root)
  (let* ((path (merge-pathnames "workspace.sexp" root))
         (forms (read-forms-with-lines path))
         (form (and forms (caar forms))))
    (loop for (key value) on form by #'cddr
          when (symbol-named-p key "top-package")
            return (and (stringp value) value))))

(defun discover-units (root)
  (append
   (loop for (name . dir) in (list-subdirectories (merge-pathnames "components/" root))
         collect (make-unit root :component dir name))
   (loop for (name . dir) in (list-subdirectories (merge-pathnames "bases/" root))
         collect (make-unit root :base dir name))
   (loop for (name . dir) in (list-subdirectories (merge-pathnames "projects/" root))
         collect (make-unit root :project dir name))
   (let ((dev (merge-pathnames "development/" root)))
     (when (uiop:directory-exists-p dev)
       (list (make-unit root :project dev "development"))))))

(defun load-workspace (root)
  (let ((root (root-pathname root)))
    (make-workspace :root root
                    :top (or (read-top-package root) "")
                    :units (discover-units root))))

(defun workspace-components (workspace)
  (remove-if-not (lambda (unit) (eq (ws-unit-kind unit) :component))
                 (workspace-units workspace)))

(defun workspace-bases (workspace)
  (remove-if-not (lambda (unit) (eq (ws-unit-kind unit) :base))
                 (workspace-units workspace)))

(defun workspace-projects (workspace)
  (remove-if-not (lambda (unit) (eq (ws-unit-kind unit) :project))
                 (workspace-units workspace)))

(defun unit-primary-names (unit)
  (remove-duplicates
   (loop for form in (ws-unit-forms unit)
         unless (sys-form-test-p form)
           collect (sys-form-name form))
   :test #'string=))

(defun primary-forms (workspace)
  (loop for unit in (workspace-units workspace)
        append (remove-if #'sys-form-test-p (copy-list (ws-unit-forms unit)))))

(defun workspace-system-names (workspace)
  (sort (remove-duplicates
         (mapcar #'sys-form-name (primary-forms workspace))
         :test #'string=)
        #'string<))

(defun system-deps (workspace system)
  (let* ((names (workspace-system-names workspace))
         (forms (loop for unit in (workspace-units workspace)
                      append (remove-if-not
                              (lambda (form) (string= (sys-form-primary form) system))
                              (copy-list (ws-unit-forms unit))))))
    (sort (remove-duplicates
           (loop for form in forms
                 append (loop for dep in (sys-form-deps form)
                              for primary = (primary-of-name dep)
                              when (and (member primary names :test #'string=)
                                        (not (string= primary system)))
                                collect primary))
           :test #'string=)
          #'string<)))

(defun dependency-graph (workspace)
  (mapcar (lambda (name) (cons name (system-deps workspace name)))
          (workspace-system-names workspace)))

(defun workspace-counts (root)
  (let ((workspace (load-workspace root)))
    (values (length (workspace-components workspace))
            (length (workspace-bases workspace))
            (length (workspace-projects workspace)))))
