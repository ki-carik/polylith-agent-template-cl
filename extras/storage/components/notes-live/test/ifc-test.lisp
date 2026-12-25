(defpackage #:{{top_ns}}.notes-live.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:notes #:{{top_ns}}.notes.ifc)
                    (#:notes-live #:{{top_ns}}.notes-live.ifc)))

(in-package #:{{top_ns}}.notes-live.ifc-test)

(def-suite :{{top_ns}}.notes-live :description "The store of notes in SQLite.")
(in-suite :{{top_ns}}.notes-live)

(defun open-new (path)
  (notes:open-store (make-instance 'notes-live:sqlite-store) path))

(test it-does-what-every-store-must
  (notes-cases:check-store (lambda () (open-new ":memory:"))))

(test loading-it-sets-the-store
  (is (typep notes:*store* 'notes-live:sqlite-store)))

(test notes-are-there-after-a-restart
  (uiop:with-temporary-file (:pathname path)
    (let ((store (open-new path)))
      (notes:add store "Tea" "green")
      (notes:close-store store)
      (finishes (notes:close-store store)))
    (let ((store (open-new path)))
      (unwind-protect
           (is (equal '("green") (mapcar #'notes:note-text (notes:all-notes store))))
        (notes:close-store store)))))

(test a-store-that-is-not-open-says-so
  (signals error (notes:all-notes (make-instance 'notes-live:sqlite-store))))
