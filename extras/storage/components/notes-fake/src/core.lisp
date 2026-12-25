(defpackage #:{{top_ns}}.notes-fake.core
  (:use #:cl)
  (:local-nicknames (#:bt #:bordeaux-threads-2)
                    (#:notes #:{{top_ns}}.notes.ifc))
  (:documentation "Notes in memory: gone when the program ends.")
  (:export #:memory-store))

(in-package #:{{top_ns}}.notes-fake.core)

(defclass memory-store ()
  ((notes :initform '() :accessor notes :documentation "The newest first.")
   (last-id :initform 0 :accessor last-id)
   (lock :initform (bt:make-lock :name "notes") :reader lock)))

(defmacro with-store ((store) &body body)
  `(bt:with-lock-held ((lock ,store)) ,@body))

(defun check-title (store title &optional id)
  "Signal TITLE-TAKEN when a note other than ID has TITLE."
  (let ((note (find title (notes store) :key #'notes:note-title :test #'string=)))
    (when (and note (not (eql id (notes:note-id note)))) (error 'notes:title-taken))))

(defmethod notes:open-store ((store memory-store) path)
  (declare (ignore path))
  store)

(defmethod notes:close-store ((store memory-store))
  nil)

(defmethod notes:add ((store memory-store) title text)
  (with-store (store)
    (check-title store title)
    (push (notes:make-note :id (incf (last-id store)) :title title :text text) (notes store))
    (last-id store)))

(defmethod notes:find-note ((store memory-store) id)
  (with-store (store)
    (find id (notes store) :key #'notes:note-id)))

(defmethod notes:all-notes ((store memory-store))
  (with-store (store)
    (copy-list (notes store))))

(defmethod notes:change ((store memory-store) id title text)
  (with-store (store)
    (let ((place (member id (notes store) :key #'notes:note-id)))
      (when place
        (check-title store title id)
        (setf (notes store) (substitute (notes:make-note :id id :title title :text text)
                                        (first place) (notes store)))
        t))))

(defmethod notes:remove-note ((store memory-store) id)
  (with-store (store)
    (let ((note (find id (notes store) :key #'notes:note-id)))
      (setf (notes store) (remove note (notes store)))
      (and note t))))

(setf notes:*store* (make-instance 'memory-store))
