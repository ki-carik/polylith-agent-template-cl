(in-package #:ws.poly)

(defparameter *scratch-package*
  (or (find-package "WS.POLY.READER")
      (make-package "WS.POLY.READER" :use (list "CL")))
  "Scratch package used to read workspace files as data.")

(defun starts-with-p (prefix string)
  (and (>= (length string) (length prefix))
       (string= prefix string :end1 (length prefix) :end2 (length prefix))))

(defun ends-with-p (suffix string)
  (let ((n (length suffix)) (m (length string)))
    (and (>= m n) (string= suffix string :start1 0 :start2 (- m n)))))

(defun root-pathname (root)
  (uiop:ensure-directory-pathname
   (if (pathnamep root) root (pathname (string root)))))

(defun relative-path (root file)
  (let* ((rs (namestring (root-pathname root)))
         (fs (namestring file)))
    (substitute #\/ #\\ (if (starts-with-p rs fs) (subseq fs (length rs)) fs))))

(defun violation (path line rule detail)
  (format nil "~a:~d: ~a: ~a" path line rule detail))

(defun read-file-text (path)
  (with-open-file (in path :direction :input :external-format :utf-8)
    (let ((out (make-string-output-stream)))
      (loop for ch = (read-char in nil nil)
            while ch
            do (write-char ch out))
      (get-output-stream-string out))))

(defun line-number-at (text pos)
  (1+ (count #\Newline text :end pos)))

(defun skip-ignorable (text pos len)
  (loop
    (cond
      ((>= pos len) (return pos))
      ((member (char text pos) '(#\Space #\Tab #\Newline #\Return #\Page)) (incf pos))
      ((char= (char text pos) #\;)
       (loop while (and (< pos len) (char/= (char text pos) #\Newline)) do (incf pos)))
      ((and (< (1+ pos) len)
            (char= (char text pos) #\#)
            (char= (char text (1+ pos)) #\|))
       (incf pos 2)
       (let ((depth 1))
         (loop while (and (> depth 0) (< pos len)) do
           (cond
             ((and (< (1+ pos) len)
                   (char= (char text pos) #\#)
                   (char= (char text (1+ pos)) #\|))
              (incf depth) (incf pos 2))
             ((and (< (1+ pos) len)
                   (char= (char text pos) #\|)
                   (char= (char text (1+ pos)) #\#))
              (decf depth) (incf pos 2))
             (t (incf pos))))))
      (t (return pos)))))

(defun read-forms-with-lines (path)
  (let* ((text (read-file-text path))
         (len (length text))
         (eof (gensym "EOF"))
         (forms '()))
    (with-input-from-string (stream text)
      (let ((pos 0))
        (loop
          (setf pos (skip-ignorable text pos len))
          (when (>= pos len) (return))
          (file-position stream pos)
          (let ((*read-eval* nil)
                (*package* *scratch-package*)
                (line (line-number-at text pos)))
            (let ((form (read stream nil eof)))
              (when (eq form eof) (return))
              (push (cons form line) forms)
              (setf pos (file-position stream)))))))
    (nreverse forms)))

(defun list-subdirectories (dir)
  (when (uiop:directory-exists-p dir)
    (sort (loop for sub in (uiop:subdirectories dir)
                for name = (car (last (pathname-directory sub)))
                when (and (stringp name) (not (starts-with-p "." name)))
                  collect (cons name sub))
          #'string< :key #'car)))

(defun list-asd-files (dir)
  (when (uiop:directory-exists-p dir)
    (sort (uiop:directory-files dir "*.asd") #'string< :key #'namestring)))

(defun list-lisp-files (dir)
  (when (uiop:directory-exists-p dir)
    (sort (append (uiop:directory-files dir "*.lisp")
                  (loop for sub in (uiop:subdirectories dir)
                        append (list-lisp-files sub)))
          #'string< :key #'namestring)))

(defun file-basename-stem (path-string)
  (let* ((slash (position #\/ path-string :from-end t))
         (base (if slash (subseq path-string (1+ slash)) path-string)))
    (if (and (>= (length base) 4)
             (string-equal (subseq base (- (length base) 4)) ".asd"))
        (subseq base 0 (- (length base) 4))
        base)))
