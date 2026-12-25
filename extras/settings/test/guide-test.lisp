;;;; Every ```lisp block of README.md runs, and each line gives what ";; =>" after it says.

(in-package #:{{top_ns}}.settings.ifc-test)

(in-suite :{{top_ns}}.settings)

(defun guide-lines ()
  (uiop:read-file-lines (asdf:system-relative-pathname "{{top_ns}}.settings" "README.md")
                        :external-format :utf-8))

(defun lisp-blocks (lines)
  (let ((blocks '()) (block '()) (inside nil))
    (dolist (line lines (nreverse blocks))
      (cond ((string= "```lisp" line) (setf inside t block '()))
            ((and inside (string= "```" line))
             (setf inside nil)
             (push (format nil "~{~a~%~}" (reverse block)) blocks))
            ;; A value may go on: ";;" and five spaces.
            (inside (push (if (uiop:string-prefix-p ";;     " line) (subseq line 2) line) block))))))

(defun run-block (text)
  "Run the forms of TEXT one after the other. Returns how many values were compared."
  (let ((compared 0) (position 0) (*read-eval* nil))
    (loop
      (multiple-value-bind (form next) (read-from-string text nil text :start position)
        (when (eq form text) (return compared))
        (let* ((value (handler-case (eval form)
                        (error (c) (fail "~s signalled ~a" form c))))
               (after (string-left-trim '(#\Space #\Newline) (subseq text next))))
          (setf position next)
          (when (uiop:string-prefix-p ";; =>" after)
            (incf compared)
            (multiple-value-bind (expected end) (read-from-string after t nil :start 5)
              (is (equalp expected value) "~s gave ~s, not ~s" form value expected)
              (setf position (+ (- (length text) (length after)) end)))))))))

(test every-example-of-the-guide-runs
  (eval '(defpackage #:{{top_ns}}.settings.guide
          (:use #:cl)
          (:local-nicknames (#:settings #:{{top_ns}}.settings.ifc))))
  (let* ((lines (guide-lines)) (compared 0)
         (package (find-package '#:{{top_ns}}.settings.guide)))
    (unwind-protect
         (let ((*package* package))
           (dolist (text (lisp-blocks lines)) (incf compared (run-block text))))
      (delete-package package))
    ;; An arrow in a block that is not run would be passed over.
    (is (plusp compared))
    (is (eql (count-if (lambda (line) (uiop:string-prefix-p ";; =>" line)) lines) compared))))
