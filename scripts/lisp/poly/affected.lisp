(in-package #:ws.poly)

(defun run-git (root &rest args)
  (multiple-value-bind (out err code)
      (uiop:run-program (cons "git" args)
                        :directory (namestring (root-pathname root))
                        :output :string
                        :error-output :output
                        :ignore-error-status t)
    (declare (ignore err))
    (values (string-trim '(#\Space #\Tab #\Newline #\Return) out) code)))

(defun split-lines (text)
  (remove "" (mapcar (lambda (line) (string-trim '(#\Space #\Tab #\Return) line))
                     (uiop:split-string text :separator '(#\Newline)))
          :test #'string=))

(defun git-tag (root)
  (multiple-value-bind (out code)
      (run-git root "describe" "--tags" "--abbrev=0" "--match" "stable-*")
    (and (zerop code) out)))

(defun git-changed-files (root tag)
  (multiple-value-bind (diff-out diff-code)
      (run-git root "diff" "--name-only" "--no-renames" tag)
    (if (not (zerop diff-code))
        (values nil nil)
        (multiple-value-bind (untracked-out untracked-code)
            (run-git root "ls-files" "--others" "--exclude-standard")
          (if (not (zerop untracked-code))
              (values nil nil)
              (values (remove-duplicates
                       (append (split-lines diff-out) (split-lines untracked-out))
                       :test #'string=)
                      t))))))

(defparameter *global-paths*
  '("qlfile" "qlfile.lock" ".lisp-versions" "workspace.sexp"
    "scripts/check.sh" "scripts/lisp.sh")
  "Files whose change can alter how every system builds or tests.")

(defun global-path-p (path)
  (or (member path *global-paths* :test #'string=)
      (starts-with-p "scripts/lisp/" path)))

(defun changed-unit-systems (workspace files)
  (loop for unit in (workspace-units workspace)
        when (some (lambda (file) (starts-with-p (ws-unit-relative-dir unit) file)) files)
          append (unit-primary-names unit)))

(defun add-dependents (workspace initial)
  (let ((graph (dependency-graph workspace))
        (result (remove-duplicates (copy-list initial) :test #'string=))
        (changed t))
    (loop while changed do
      (setf changed nil)
      (dolist (pair graph)
        (let ((system (car pair)))
          (when (and (not (member system result :test #'string=))
                     (some (lambda (dep) (member dep result :test #'string=)) (cdr pair)))
            (push system result)
            (setf changed t)))))
    (sort result #'string<)))

(defun affected-systems (root all)
  (let* ((workspace (load-workspace root))
         (all-systems (workspace-system-names workspace)))
    (if all
        all-systems
        (let ((tag (git-tag (workspace-root workspace))))
          (if (null tag)
              all-systems
              (multiple-value-bind (files ok)
                  (git-changed-files (workspace-root workspace) tag)
                (if (or (not ok) (some #'global-path-p files))
                    all-systems
                    (add-dependents workspace (changed-unit-systems workspace files)))))))))
