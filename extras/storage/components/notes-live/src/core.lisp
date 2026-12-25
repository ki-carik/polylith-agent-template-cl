(defpackage #:{{top_ns}}.notes-live.core
  (:use #:cl)
  (:local-nicknames (#:db #:{{top_ns}}.db.ifc)
                    (#:notes #:{{top_ns}}.notes.ifc))
  (:documentation "Notes in an SQLite file.")
  (:export #:sqlite-store))

(in-package #:{{top_ns}}.notes-live.core)

(defparameter *steps*
  '(;; AUTOINCREMENT: else a new note gets the id of a removed one, and an old link shows it.
    "CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT,
                         title TEXT NOT NULL UNIQUE,
                         text TEXT NOT NULL) STRICT")
  "How the tables came to be. Add a step at the end; never change one that a real file has had.")

(defclass sqlite-store ()
  ((db :initform nil :accessor store-db)))

(defun db (store)
  (or (store-db store) (error "The store of notes is not open: call OPEN-STORE first.")))

(defmethod notes:open-store ((store sqlite-store) path)
  (let ((db (db:open-database path)))
    (handler-bind ((error (lambda (c) (declare (ignore c)) (db:close-database db))))
      (db:migrate db "notes" *steps*))
    (setf (store-db store) db)
    store))

(defmethod notes:close-store ((store sqlite-store))
  (when (store-db store) (db:close-database (shiftf (store-db store) nil))))

(defmacro refusing-a-taken-title (&body body)
  `(handler-case (progn ,@body)
     (db:constraint-violation (c)
       (error (if (eq :unique (db:constraint-violation-kind c)) 'notes:title-taken c)))))

(defun row-note (row)
  (destructuring-bind (id title text) row
    (notes:make-note :id id :title title :text text)))

(defmethod notes:add ((store sqlite-store) title text)
  (refusing-a-taken-title
    (first (first (db:query (db store) "INSERT INTO notes (title, text) VALUES (?, ?) RETURNING id"
                            title text)))))

(defmethod notes:find-note ((store sqlite-store) id)
  (let ((rows (db:query (db store) "SELECT id, title, text FROM notes WHERE id = ?" id)))
    (and rows (row-note (first rows)))))

(defmethod notes:all-notes ((store sqlite-store))
  (mapcar #'row-note (db:query (db store) "SELECT id, title, text FROM notes ORDER BY id DESC")))

(defmethod notes:change ((store sqlite-store) id title text)
  (refusing-a-taken-title
    (plusp (db:execute (db store) "UPDATE notes SET title = ?, text = ? WHERE id = ?" title text id))))

(defmethod notes:remove-note ((store sqlite-store) id)
  (plusp (db:execute (db store) "DELETE FROM notes WHERE id = ?" id)))

(setf notes:*store* (make-instance 'sqlite-store))
