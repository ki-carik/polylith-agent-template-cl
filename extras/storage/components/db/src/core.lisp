(defpackage #:{{top_ns}}.db.core
  (:use #:cl)
  (:local-nicknames (#:bt #:bordeaux-threads-2))
  (:documentation "One SQLite file, through one connection that one thread at a time uses.")
  (:export #:open-database #:close-database #:query #:execute #:with-transaction #:migrate #:backup
           #:database-error #:constraint-violation #:constraint-violation-kind))

(in-package #:{{top_ns}}.db.core)

(define-condition database-error (error)
  ((message :initarg :message :reader database-error-message))
  (:documentation "The database refused something. The message never holds a stored value.")
  (:report (lambda (c stream) (write-string (database-error-message c) stream))))

(define-condition constraint-violation (database-error)
  ((kind :initarg :kind :reader constraint-violation-kind))
  (:documentation "A write broke a rule of its table. KIND is :unique, :foreign-key, :not-null or
:check."))

(defun fail (control &rest arguments)
  (error 'database-error :message (apply #'format nil control arguments)))

(defstruct (database (:constructor make-database (connection)) (:copier nil) (:predicate nil))
  connection                            ; a C pointer, or NIL when closed
  (lock (bt:make-recursive-lock :name "database"))
  (in-transaction nil))

(defmethod print-object ((database database) stream)
  (print-unreadable-object (database stream :type t :identity t)))

;;; The library's C functions are used, but not its statements: those stay open after some faults, keep
;;; the columns a table had before it was changed, and show values in their errors.

(defparameter *kinds*
  '(("UNIQUE" . :unique) ("FOREIGN KEY" . :foreign-key) ("NOT NULL" . :not-null) ("CHECK" . :check)))

(defun check-code (code connection &key running)
  "Signal our condition unless CODE is good. SQLite's own message may hold a value once a statement is
RUNNING, so then it is used only for a broken rule, where it names columns."
  (unless (member code '(:ok :row :done))
    (let ((message (sqlite-ffi:sqlite3-errmsg connection)))
      (cond ((eq code :constraint)      ; "UNIQUE constraint failed: notes.title"
             (error 'constraint-violation
                    :message message
                    :kind (cdr (assoc-if (lambda (start) (uiop:string-prefix-p start message))
                                         *kinds*))))
            (running (fail "SQLite refused a statement: ~(~a~)." code))
            (t (fail "SQLite does not take this SQL: ~a." message)))))
  code)

(defun check-value (value)
  "Refuse a VALUE that would be stored as another one."
  (typecase value
    ((or null double-float (signed-byte 64) (vector (unsigned-byte 8))))
    (string (when (find-if (lambda (char) (or (char= char (code-char 0))
                                              (<= #xD800 (char-code char) #xDFFF)))
                           value)
              (fail "A text has a character that cannot be stored.")))
    (t (fail "A value of type ~(~a~) cannot be stored." (type-of-short value)))))

(defun type-of-short (value)
  (typecase value (integer "integer beyond 64 bits") (symbol "symbol") (t (class-name (class-of value)))))

;;; Statements

(defun prepare (connection sql place)
  "Make the statement SQL and put it in PLACE, from where the caller finalizes it, also after a fault."
  (cffi:with-foreign-string (text (string-right-trim '(#\Space #\Newline #\Tab #\Return) sql))
    (cffi:with-foreign-object (rest :pointer)
      (check-code (sqlite-ffi:sqlite3-prepare connection text -1 place rest) connection)
      (unless (zerop (cffi:mem-ref (cffi:mem-ref rest :pointer) :uchar))
        (fail "The SQL has more than one statement."))))
  (when (cffi:null-pointer-p (cffi:mem-ref place :pointer))
    (fail "The SQL has no statement."))
  (cffi:mem-ref place :pointer))

(defun bind (connection statement place value)
  (check-code (etypecase value
                (null (sqlite-ffi:sqlite3-bind-null statement place))
                (integer (sqlite-ffi:sqlite3-bind-int64 statement place value))
                (double-float (sqlite-ffi:sqlite3-bind-double statement place value))
                (string (sqlite-ffi:sqlite3-bind-text statement place value -1
                                                      (sqlite-ffi:destructor-transient)))
                (vector (let ((size (length value)))
                          ;; At least one octet: SQLite takes a null pointer for NULL.
                          (cffi:with-foreign-object (octets :uint8 (max 1 size))
                            (dotimes (i size) (setf (cffi:mem-aref octets :uint8 i) (aref value i)))
                            (sqlite-ffi:sqlite3-bind-blob statement place octets size
                                                          (sqlite-ffi:destructor-transient))))))
              connection :running t))

(defun column-value (statement column)
  (ecase (sqlite-ffi:sqlite3-column-type statement column)
    (:null nil)
    (:integer (sqlite-ffi:sqlite3-column-int64 statement column))
    (:float (sqlite-ffi:sqlite3-column-double statement column))
    (:text (sqlite-ffi:sqlite3-column-text statement column))
    (:blob (let* ((from (sqlite-ffi:sqlite3-column-blob statement column))
                  (size (sqlite-ffi:sqlite3-column-bytes statement column))
                  (octets (make-array size :element-type '(unsigned-byte 8))))
             (dotimes (i size octets)
               (setf (aref octets i) (cffi:mem-aref from :uint8 i)))))))

(defun rows (connection statement)
  (loop while (eq :row (check-code (sqlite-ffi:sqlite3-step statement) connection :running t))
        collect (loop for column below (sqlite-ffi:sqlite3-column-count statement)
                      collect (column-value statement column))))

(defmacro without-float-traps (&body body)
  "C code may compute an infinity, which Lisp would take for an error."
  #+sbcl `(sb-int:with-float-traps-masked (:overflow :invalid :divide-by-zero :inexact) ,@body)
  #+ecl `(let ((traps (si:trap-fpe 'last nil)))
           (si:trap-fpe t nil)
           (unwind-protect (progn ,@body) (si:trap-fpe traps t)))
  #-(or sbcl ecl) `(progn ,@body))

(defun run (database sql values)
  "The rows of SQL with VALUES. The caller has the lock."
  (let ((connection (or (database-connection database) (fail "The database is closed."))))
    (mapc #'check-value values)
    (without-float-traps
      (cffi:with-foreign-object (place :pointer)
        (setf (cffi:mem-ref place :pointer) (cffi:null-pointer))
        (unwind-protect
             (let* ((statement (prepare connection sql place))
                    (places (sqlite-ffi:sqlite3-bind-parameter-count statement)))
               (unless (= places (length values))
                 (fail "The SQL has ~d places for ~d values." places (length values)))
               (loop for value in values for place from 1
                     do (bind connection statement place value))
               (rows connection statement))
          (sqlite-ffi:sqlite3-finalize (cffi:mem-ref place :pointer)))))))

(defmacro with-database ((database) &body body)
  `(bt:with-recursive-lock-held ((database-lock ,database)) ,@body))

(defun query (database sql &rest values)
  "The rows that SQL gives, each a list. Each ? in SQL stands for one of VALUES: a string, an integer,
a double-float, octets, or NIL for NULL."
  (with-database (database)
    (run database sql values)))

(defun execute (database sql &rest values)
  "Run SQL, an INSERT, UPDATE or DELETE, as QUERY does. Returns how many rows it changed."
  (with-database (database)
    (run database sql values)
    (first (first (run database "SELECT changes()" '())))))

(defun call-with-transaction (database function)
  (with-database (database)
    (if (database-in-transaction database)
        (funcall function)
        (let ((done nil))
          (run database "BEGIN IMMEDIATE" '())
          (setf (database-in-transaction database) t)
          (unwind-protect
               (multiple-value-prog1 (funcall function)
                 (run database "COMMIT" '())
                 (setf done t))
            (setf (database-in-transaction database) nil)
            (unless done (ignore-errors (run database "ROLLBACK" '()))))))))

(defmacro with-transaction ((database) &body body)
  "Run BODY so that all its writes count, or none: none when it is left early, as by an error. Other
threads wait meanwhile. One inside another is part of the outer one."
  `(call-with-transaction ,database (lambda () ,@body)))

;;; The file

(defun close-database (database)
  "Close DATABASE. Twice is fine."
  (with-database (database)
    (when (database-connection database)
      (sqlite-ffi:sqlite3-close (shiftf (database-connection database) nil))))
  nil)

(defun connect (path)
  (cffi:with-foreign-object (place :pointer)
    (let ((code (sqlite-ffi:sqlite3-open path place))
          (connection (cffi:mem-ref place :pointer)))
      (unless (eq :ok code)
        (sqlite-ffi:sqlite3-close connection) ; it is there even so
        (fail "It cannot be opened."))
      (sqlite-ffi:sqlite3-busy-timeout connection 5000)
      connection)))

(defun open-database (path)
  "The database in the file PATH, made when it is missing, or an empty one in memory for \":memory:\"."
  (let* ((path (if (pathnamep path) (uiop:native-namestring path) path))
         (database nil))
    (handler-case
        (progn (unless (string= path ":memory:")
                 (ensure-directories-exist (uiop:parse-native-namestring path)))
               (setf database (make-database (connect path)))
               ;; Readers of other programs, such as a backup, need not wait for a write.
               (query database "PRAGMA journal_mode = WAL")
               (query database "PRAGMA foreign_keys = ON")
               database)
      (error ()
        (when database (ignore-errors (close-database database)))
        (fail "The database ~a cannot be opened, made or read." path)))))

(defun backup (database path)
  "Write a copy of DATABASE, as it is now, into the new file PATH, while others go on using it."
  (query database "VACUUM INTO ?" (if (pathnamep path) (uiop:native-namestring path) path))
  path)

;;; Steps

(defun steps-done (database name)
  (or (first (first (query database "SELECT done FROM migrations WHERE name = ?" name))) 0))

(defun migrate (database name steps)
  "Bring the tables of the store NAME up to date: run those of STEPS that this file has not had, in
order, each with all of its writes or none. A step is a statement or a list of them. Returns how many
ran."
  (query database "CREATE TABLE IF NOT EXISTS migrations
                     (name TEXT PRIMARY KEY, done INTEGER NOT NULL) STRICT")
  (when (> (steps-done database name) (length steps))
    (fail "A newer version of this program has changed the tables of ~a." name))
  (loop for step in steps for number from 1
        count (with-transaction (database)
                (when (< (steps-done database name) number)
                  (dolist (sql (uiop:ensure-list step)) (query database sql))
                  (query database "INSERT INTO migrations VALUES (?, ?)
                                   ON CONFLICT (name) DO UPDATE SET done = excluded.done"
                         name number)
                  t))))
