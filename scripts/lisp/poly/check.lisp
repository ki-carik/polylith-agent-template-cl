(in-package #:ws.poly)

(defun base-system-names (workspace)
  (remove-duplicates
   (loop for unit in (workspace-bases workspace)
         append (unit-primary-names unit))
   :test #'string=))

(defun check-base-dependencies (workspace)
  (let ((base-names (base-system-names workspace)))
    (loop for unit in (workspace-components workspace)
          append (loop for form in (ws-unit-forms unit)
                       append (loop for dep in (sys-form-deps form)
                                    for primary = (primary-of-name dep)
                                    when (member primary base-names :test #'string=)
                                      collect (violation
                                               (sys-form-file form)
                                               (sys-form-line form)
                                               "base-dependency"
                                               (format nil "~a depends on base system ~a"
                                                       (sys-form-name form) dep)))))))

(defun dependency-cycle-search (start node path graph)
  (loop for next in (cdr (assoc node graph :test #'string=))
        append (cond
                 ((string= next start)
                  (list (append (reverse path) (list start))))
                 ((and (string<= start next)
                       (not (member next path :test #'string=)))
                  (dependency-cycle-search start next (cons next path) graph))
                 (t nil))))

(defun find-dependency-cycles (graph)
  (let ((cycles '()))
    (dolist (pair graph)
      (let ((start (car pair)))
        (dolist (cycle (dependency-cycle-search start start (list start) graph))
          (pushnew cycle cycles :test #'equal))))
    (nreverse cycles)))

(defun primary-form-for (workspace system)
  (find system (primary-forms workspace) :key #'sys-form-name :test #'string=))

(defun check-cycles (workspace)
  (loop for cycle in (find-dependency-cycles (dependency-graph workspace))
        for start = (first cycle)
        for form = (primary-form-for workspace start)
        when form
          collect (violation (sys-form-file form)
                             (sys-form-line form)
                             "cycle"
                             (format nil "~{~a~^ -> ~}" cycle))))

(defun ifc-form-ok-p (forms)
  (and (= 1 (length forms))
       (defpackage-form-p (caar forms))))

(defun check-one-ifc (root unit)
  (let* ((path (merge-pathnames "src/ifc.lisp" (ws-unit-dir unit)))
         (rel (relative-path root path)))
    (cond
      ((not (probe-file path))
       (list (violation rel 1 "ifc-shape" "missing src/ifc.lisp")))
      (t (handler-case
             (if (ifc-form-ok-p (read-forms-with-lines path))
                 nil
                 (list (violation rel 1 "ifc-shape"
                                  "must hold exactly one (defpackage ...) form")))
           (error (e)
             (list (violation rel 1 "ifc-shape" (format nil "unreadable: ~a" e)))))))))

(defun check-ifc-shapes (workspace)
  (loop for unit in (workspace-components workspace)
        append (check-one-ifc (workspace-root workspace) unit)))

(defun system-name-problems (workspace form)
  (let ((name (sys-form-name form))
        (top (workspace-top workspace))
        (prefix (concatenate 'string (string-downcase (workspace-top workspace)) ".")))
    (let ((problems '()))
      (unless (and (starts-with-p prefix name) (> (length name) (length prefix)))
        (push (format nil "system ~s is not under top package ~s" name top) problems))
      (unless (string-equal (file-basename-stem (sys-form-file form)) name)
        (push (format nil "system ~s is not defined in ~a.asd" name name) problems))
      (nreverse problems))))

(defun check-system-names (workspace)
  (loop for unit in (workspace-units workspace)
        when (null (remove-if #'sys-form-test-p (ws-unit-forms unit)))
          collect (violation (ws-unit-relative-dir unit) 1 "system-name"
                             (format nil "~a has no <system>.asd defining a system"
                                     (ws-unit-name unit)))
        append (loop for form in (ws-unit-forms unit)
                     when (not (sys-form-test-p form))
                       append (let ((problems (system-name-problems workspace form)))
                                (when problems
                                  (list (violation (sys-form-file form)
                                                   (sys-form-line form)
                                                   "system-name"
                                                   (format nil "~{~a~^; ~}" problems))))))))

(defun check-workspace (root)
  (let ((workspace (load-workspace root)))
    (sort (append (check-boundary workspace)
                  (check-base-dependencies workspace)
                  (check-cycles workspace)
                  (check-ifc-shapes workspace)
                  (check-system-names workspace)
                  (check-providers workspace)
                  (check-development workspace)
                  (check-undeclared workspace))
          #'string<)))
