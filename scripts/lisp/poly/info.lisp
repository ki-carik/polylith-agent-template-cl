(in-package #:ws.poly)

(defun names-or-dash (names)
  (if names (format nil "~{~a~^, ~}" names) "-"))

(defun info (root)
  (let* ((workspace (load-workspace root))
         (systems (workspace-system-names workspace)))
    (append
     (list (format nil "components: ~a"
                   (names-or-dash (mapcar #'ws-unit-name (workspace-components workspace))))
           (format nil "bases: ~a"
                   (names-or-dash (mapcar #'ws-unit-name (workspace-bases workspace))))
           (format nil "projects: ~a"
                   (names-or-dash (mapcar #'ws-unit-name (workspace-projects workspace)))))
     (loop for system in systems
           collect (format nil "~a -> ~a" system (names-or-dash (system-deps workspace system)))))))
