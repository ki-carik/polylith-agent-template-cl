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

(defun copy-delimited (text i n close)
  "Index after the CLOSE-delimited run starting at I (a backslash escapes)."
  (incf i)
  (loop while (and (< i n) (char/= (char text i) close))
        do (incf i (if (and (char= (char text i) #\\) (< (1+ i) n)) 2 1)))
  (min n (1+ i)))

(defun token-end (text i n)
  (loop while (and (< i n)
                   (not (member (char text i)
                                '(#\Space #\Tab #\Newline #\Return #\Page
                                  #\( #\) #\' #\" #\` #\, #\;))))
        do (incf i))
  i)

(defun unqualified-token (token)
  "TOKEN without a package prefix: pkg:sym and pkg::sym become sym."
  (let ((pos (position #\: token :from-end t)))
    (if (and pos (> pos 0) (< pos (1- (length token)))
             (char/= (char token 0) #\#) (char/= (char token 0) #\:))
        (subseq token (1+ pos))
        token)))

(defun drop-package-prefixes (text)
  "TEXT with the package prefix removed from each symbol outside strings and
comments, so the reader never needs the packages a workspace file mentions.
Only characters within a line are removed: line numbers do not change."
  (let ((n (length text)) (i 0))
    (with-output-to-string (out)
      (loop while (< i n) do
        (let* ((ch (char text i))
               (next (if (< (1+ i) n) (char text (1+ i)) #\Nul))
               (end (cond ((char= ch #\;) (or (position #\Newline text :start i) n))
                          ((char= ch #\") (copy-delimited text i n #\"))
                          ((and (char= ch #\#) (char= next #\|))
                           (let ((close (search "|#" text :start2 (+ i 2))))
                             (if close (+ close 2) n)))
                          ((and (char= ch #\#) (char= next #\\)) (min n (+ i 3)))
                          ((token-end text i n))))
               (end (max end (1+ i)))
               (piece (subseq text i end)))
          (write-string (if (find ch ";\"#") piece (unqualified-token piece)) out)
          (setf i end))))))

(defun read-forms-with-lines (path)
  (let* ((text (drop-package-prefixes (read-file-text path)))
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
