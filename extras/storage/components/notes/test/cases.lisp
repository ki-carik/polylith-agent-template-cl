;;;; What every store of notes must do. The tests of notes-fake and of notes-live both run this
;;;; file, so that what passes with one works with the other.

(defpackage #:notes-cases
  (:use #:cl #:fiveam)
  (:local-nicknames (#:bt #:bordeaux-threads-2)
                    (#:notes #:{{top_ns}}.notes.ifc))
  (:export #:check-store))

(in-package #:notes-cases)

(defun titles (store)
  (mapcar #'notes:note-title (notes:all-notes store)))

(defun check-notes-are-kept (store)
  (is (null (notes:all-notes store)))
  (let* ((accents (format nil "Caf~a ~a" (code-char 233) (code-char #x1F375)))
         (tea (notes:add store "Tea" ""))
         (other (notes:add store "It's; DROP TABLE notes --" accents))
         (note (notes:find-note store other)))
    (is (eql other (notes:note-id note)))
    (is (equal "It's; DROP TABLE notes --" (notes:note-title note)))
    (is (equal accents (notes:note-text note)))
    (is (equal "" (notes:note-text (notes:find-note store tea))))
    (is (equal '("It's; DROP TABLE notes --" "Tea") (titles store)) "the newest is the first")
    (is (null (notes:find-note store 999999)))))

(defun check-changes (store)
  (let ((id (notes:add store "One" "1")))
    (notes:add store "Two" "2")
    (is (eq t (notes:change store id "First" "changed")))
    (is (equal "changed" (notes:note-text (notes:find-note store id))))
    (is (equal '("Two" "First") (titles store)) "a changed note keeps its place")
    (is (eq t (notes:change store id "First" "again")) "its own title is not taken")
    (is (null (notes:change store 999999 "Nobody" "")))
    (is (eq t (notes:remove-note store id)))
    (is (null (notes:remove-note store id)))
    (is (null (notes:find-note store id)))))

(defun check-titles-are-taken-once (store)
  (let ((id (notes:add store "One" "1")))
    (notes:add store "Two" "2")
    (signals notes:title-taken (notes:add store "One" "again"))
    (signals notes:title-taken (notes:change store id "Two" "x"))
    (is (equal '("Two" "One") (titles store)) "nothing was changed")
    (finishes (notes:add store "one" "a small letter is another title"))
    (notes:remove-note store id)
    (finishes (notes:add store "One" "free again"))))

(defun check-ids-are-never-used-again (store)
  (let ((id (notes:add store "Last" "")))
    (notes:remove-note store id)
    (is (< id (notes:add store "New" "")))))

(defun check-many-threads (store)
  (let* ((started nil)
         (threads (loop for thread below 8
                        collect (let ((thread thread))
                                  (bt:make-thread
                                   (lambda ()
                                     (loop until started do (bt:thread-yield)) ; all at once
                                     (loop for i below 100
                                           collect (notes:add store (format nil "~d-~d" thread i)
                                                              "")))))))
         (ids (progn (setf started t) (mapcan #'bt:join-thread threads))))
    (is (eql 800 (length (remove-duplicates ids))))
    (is (eql 800 (length (notes:all-notes store))))))

(defun check-store (make-store)
  "Run every case, each with a new empty store that the function MAKE-STORE returns, open."
  (dolist (case '(check-notes-are-kept check-changes check-titles-are-taken-once
                  check-ids-are-never-used-again check-many-threads))
    (let ((store (funcall make-store)))
      (unwind-protect (funcall case store)
        (notes:close-store store)))))
