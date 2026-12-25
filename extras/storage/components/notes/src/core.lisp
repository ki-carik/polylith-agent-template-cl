(defpackage #:{{top_ns}}.notes.core
  (:use #:cl)
  (:documentation "What a store of notes can do, whatever keeps them.")
  (:export #:*store* #:open-store #:close-store
           #:note #:make-note #:note-id #:note-title #:note-text
           #:add #:find-note #:all-notes #:change #:remove-note #:title-taken))

(in-package #:{{top_ns}}.notes.core)

(defvar *store* nil "The store of this program. The component that keeps the notes sets it.")

(defstruct (note (:copier nil))
  (id 0 :type integer :read-only t)
  (title "" :type string :read-only t)
  (text "" :type string :read-only t))

(define-condition title-taken (error) ()
  (:documentation "Another note has this title.")
  (:report "Another note has this title."))

(defun text-p (value from to)
  "True for a string of FROM to TO characters that every store can keep."
  (and (stringp value)
       (<= from (length value) to)
       (notany (lambda (char) (or (char= char (code-char 0)) (<= #xD800 (char-code char) #xDFFF)))
               value)))

(defun title-p (value) (text-p value 1 200))
(defun body-p (value) (text-p value 0 10000))

(defgeneric open-store (store path)
  (:documentation "Make STORE ready; PATH is where one that uses a file keeps it."))

(defgeneric close-store (store)
  (:documentation "Let go of what OPEN-STORE took."))

;;; What is checked before a write is the same for every store, so it is here.

(defgeneric add (store title text)
  (:documentation "Keep a new note and return its id, which no other note had or will have. TITLE has
1 to 200 characters, TEXT at most 10000. Signals TITLE-TAKEN.")
  (:method :before (store title text)
    (check-type title (satisfies title-p))
    (check-type text (satisfies body-p))))

(defgeneric find-note (store id)
  (:documentation "The note with this ID, or NIL."))

(defgeneric all-notes (store)
  (:documentation "Every note, the newest first."))

(defgeneric change (store id title text)
  (:documentation "Give the note with this ID a new TITLE and TEXT. Returns true, or NIL when there is
none. Signals TITLE-TAKEN.")
  (:method :before (store id title text)
    (check-type title (satisfies title-p))
    (check-type text (satisfies body-p))))

(defgeneric remove-note (store id)
  (:documentation "Remove the note with this ID. Returns true, or NIL when there is none."))
