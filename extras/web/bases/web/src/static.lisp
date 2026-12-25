(in-package #:{{top_ns}}.web.core)

;; The files are read while this form is expanded, so the program holds them and a server needs
;; only the program.
(defmacro embedded-files ()
  "A constant alist from \"css/style.css\" to octets, of every file under static/."
  (let* ((source (or *compile-file-truename* *load-truename*))
         (root (merge-pathnames "static/" (uiop:pathname-parent-directory-pathname
                                           (uiop:pathname-directory-pathname source)))))
    (labels ((octets (file)
               (with-open-file (in file :element-type '(unsigned-byte 8))
                 (let ((octets (make-array (file-length in) :element-type '(unsigned-byte 8))))
                   (read-sequence octets in)
                   octets)))
             (walk (folder)
               (append (loop for file in (uiop:directory-files folder)
                             collect (cons (uiop:unix-namestring (uiop:enough-pathname file root))
                                           (octets file)))
                       (mapcan #'walk (uiop:subdirectories folder)))))
      `',(walk (truename root)))))

(defparameter *files* (embedded-files))

(defparameter *content-types*
  '(("css" . "text/css; charset=utf-8") ("html" . "text/html; charset=utf-8")
    ("ico" . "image/x-icon") ("jpg" . "image/jpeg") ("js" . "text/javascript; charset=utf-8")
    ("json" . "application/json") ("png" . "image/png") ("svg" . "image/svg+xml")
    ("txt" . "text/plain; charset=utf-8") ("webp" . "image/webp") ("woff2" . "font/woff2")))

(defun static-file (request path)
  "The file static/PATH. PATH is only looked up in a list, so no spelling of it reaches another file."
  (declare (ignore request))
  (let ((octets (cdr (assoc path *files* :test #'string=))))
    (unless octets (refuse 404 "There is nothing at this address."))
    (list 200
          `(("Content-Type" . ,(or (cdr (assoc (pathname-type path) *content-types* :test #'equal))
                                   "application/octet-stream")))
          octets)))
