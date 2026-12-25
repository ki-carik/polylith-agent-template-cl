;;;; What the notes component does itself: it checks what is to be stored. What a store must do is
;;;; in cases.lisp.

(defpackage #:{{top_ns}}.notes.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:notes #:{{top_ns}}.notes.ifc)))

(in-package #:{{top_ns}}.notes.ifc-test)

(def-suite :{{top_ns}}.notes :description "What is checked before a note reaches a store.")
(in-suite :{{top_ns}}.notes)

(defclass any-store () ())
(defmethod notes:add ((store any-store) title text) (list title text))
(defmethod notes:change ((store any-store) id title text) (list id title text))

(defun refused-p (title text)
  (flet ((refuses (function)
           (handler-case (progn (funcall function) nil) (type-error () t))))
    (let ((store (make-instance 'any-store)))
      (list (refuses (lambda () (notes:add store title text)))
            (refuses (lambda () (notes:change store 1 title text)))))))

(defun long-text (size) (make-string size :initial-element #\a))

(test what-fits-reaches-the-store
  (loop for (title text) in (list '("a" "") (list (long-text 200) (long-text 10000)))
        do (is (equal '(nil nil) (refused-p title text)))))

(test what-does-not-fit-is-refused-by-every-store
  (loop for (title text) in (list '("" "x") '(nil "x") '(7 "x") '("x" nil)
                                  (list (long-text 201) "x") (list "x" (long-text 10001))
                                  (list "x" (string (code-char 0)))
                                  (list (string (code-char #xD800)) "x"))
        do (is (equal '(t t) (refused-p title text)) "~s" (length title))))
