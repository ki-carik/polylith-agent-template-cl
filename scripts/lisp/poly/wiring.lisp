(in-package #:ws.poly)

;;; What each system loads. Test systems are left out: neither a binary nor
;;; (dev:reload) loads them, so a test that needs a fake brings it into neither.

(defun load-graph (workspace)
  "An alist from each system that is not a test system to the workspace systems it depends on."
  (let ((names (workspace-system-names workspace)))
    (loop for form in (primary-forms workspace)
          collect (cons (sys-form-name form)
                        (remove-if-not (lambda (dep) (member dep names :test #'string=))
                                       (mapcar #'primary-of-name (sys-form-deps form)))))))

(defun loaded-systems (graph system)
  "An alist from each system that SYSTEM loads to the way it came: the systems from
one of SYSTEM's own dependencies to that system."
  (let ((found '()) (queue (list (list system))))
    (loop while queue do
      (let ((trail (pop queue)))
        (dolist (dep (cdr (assoc (first trail) graph :test #'string=)))
          (unless (or (string= dep system) (assoc dep found :test #'string=))
            (let ((next (cons dep trail)))
              (push (cons dep (rest (reverse next))) found)
              (setf queue (append queue (list next))))))))
    (nreverse found)))

(defun loaded-p (system loaded)
  (assoc system loaded :test #'string=))

(defun way-loaded (system loaded)
  "\" (a -> b)\" when another system brings SYSTEM, \"\" when it is named directly."
  (let ((way (cdr (loaded-p system loaded))))
    (if (rest way) (format nil " (~{~a~^ -> ~})" way) "")))

(defun form-violation (form rule control &rest args)
  (violation (sys-form-file form) (sys-form-line form) rule (apply #'format nil control args)))

;;; Providers of external services (spec/polylith-guide.md Section 7)

(defun services (workspace)
  "A list (service fake live) of system names per external service: a component with a
<service>-fake that depends on it. LIVE is NIL until <service>-live is written."
  (let ((graph (load-graph workspace))
        (components (loop for unit in (workspace-components workspace)
                          append (unit-primary-names unit))))
    (flet ((provider (service suffix)
             (let ((name (concatenate 'string service suffix)))
               (and (member name components :test #'string=)
                    (member service (cdr (assoc name graph :test #'string=)) :test #'string=)
                    name))))
      (loop for service in components
            for fake = (provider service "-fake")
            when fake
              collect (list service fake (provider service "-live"))))))

(defun development-unit-p (unit)
  (string= (ws-unit-relative-dir unit) "development/"))

(defun project-provider-problems (form loaded service fake live)
  (cond ((loaded-p fake loaded)
         (list (form-violation form "provider" "~a loads the fake ~a~a; a project ships ~a only"
                               (sys-form-name form) fake (way-loaded fake loaded)
                               (or live (format nil "~a-live" service)))))
        ((and live (loaded-p service loaded) (not (loaded-p live loaded)))
         (list (form-violation form "provider"
                               "~a loads ~a without a provider: add ~a to its :depends-on"
                               (sys-form-name form) service live)))))

(defun development-provider-problems (form loaded fake live)
  (when (and live (loaded-p live loaded))
    (list (form-violation form "provider" "~a loads the live ~a~a; development loads ~a only"
                          (sys-form-name form) live (way-loaded live loaded) fake))))

(defun check-providers (workspace)
  "A project ships the live provider of each service it uses, development/ loads the
fake: the one loaded last would win *PROVIDER*."
  (let ((services (services workspace)) (graph (load-graph workspace)))
    (loop for unit in (workspace-projects workspace)
          append (loop for form in (remove-if #'sys-form-test-p (ws-unit-forms unit))
                       for loaded = (loaded-systems graph (sys-form-name form))
                       append (loop for (service fake live) in services
                                    append (if (development-unit-p unit)
                                               (development-provider-problems form loaded fake live)
                                               (project-provider-problems form loaded service
                                                                          fake live)))))))

;;; Every brick is in development/

(defun well-named-systems (workspace unit)
  "UNIT's systems under the top package. The others are reported once, by \"system-name\"."
  (let ((prefix (concatenate 'string (string-downcase (workspace-top workspace)) ".")))
    (remove-if-not (lambda (name) (starts-with-p prefix name)) (unit-primary-names unit))))

(defun check-development (workspace)
  "Development loads every brick, by itself or through another, except live providers."
  (let* ((unit (find-if #'development-unit-p (workspace-projects workspace)))
         (forms (and unit (remove-if #'sys-form-test-p (ws-unit-forms unit))))
         (graph (load-graph workspace))
         (loaded (loop for form in forms
                       append (loaded-systems graph (sys-form-name form))))
         (live (mapcar #'third (services workspace))))
    (when forms
      (loop for brick in (append (workspace-components workspace) (workspace-bases workspace))
            append (loop for name in (well-named-systems workspace brick)
                         unless (or (loaded-p name loaded) (member name live :test #'equal))
                           collect (form-violation (first forms) "development"
                                                   "~a is not loaded: add it to :depends-on"
                                                   name))))))

;;; A brick declares the bricks it uses

(defun used-components (workspace unit file)
  "A list (component-unit package line) per other component whose ifc FILE uses, at its first use."
  (let ((found '()))
    (loop for (token . line) in (scan-tokens-with-lines (strip-lisp (read-file-text file)))
          for package = (package-token-name token)
          do (multiple-value-bind (brick rest)
                 (and package (package-brick package (workspace-top workspace)))
               (let ((used (and (equal rest "ifc")
                                (find brick (workspace-components workspace)
                                      :key (lambda (u) (string-downcase (ws-unit-name u)))
                                      :test #'string=))))
                 (when (and used (not (eq used unit)) (not (assoc used found)))
                   (push (list used (string-downcase package) line) found)))))
    (nreverse found)))

(defun undeclared-in-file (workspace unit file)
  "What FILE of UNIT uses without a dependency. A file in test/ may count on the test system's."
  (let* ((test-p (starts-with-p (concatenate 'string (ws-unit-relative-dir unit) "test/")
                                (relative-path (workspace-root workspace) file)))
         (forms (if test-p
                    (ws-unit-forms unit)
                    (remove-if #'sys-form-test-p (ws-unit-forms unit))))
         (deps (loop for form in forms append (mapcar #'primary-of-name (sys-form-deps form))))
         (system (first (unit-primary-names unit))))
    (loop for (used package line) in (used-components workspace unit file)
          for names = (well-named-systems workspace used)
          when (and system names (not (intersection names deps :test #'string=)))
            collect (violation (relative-path (workspace-root workspace) file) line "undeclared"
                               (format nil "uses ~a: add ~a to :depends-on of ~a~:[~;/test~]"
                                       package (first names) system test-p)))))

(defun check-undeclared (workspace)
  "A brick's .asd names every component whose ifc its files use. Without that it builds
only as long as another dependency happens to load that component."
  (loop for unit in (append (workspace-components workspace) (workspace-bases workspace))
        append (loop for file in (list-lisp-files (ws-unit-dir unit))
                     append (undeclared-in-file workspace unit file))))
