(defpackage #:{{top_ns}}.db.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:bt #:bordeaux-threads-2)
                    (#:db #:{{top_ns}}.db.ifc)))

(in-package #:{{top_ns}}.db.ifc-test)

(def-suite :{{top_ns}}.db :description "Public API of the db component.")
(in-suite :{{top_ns}}.db)

(defmacro with-db ((db &optional (path ":memory:")) &body body)
  `(let ((,db (db:open-database ,path)))
     (unwind-protect (progn ,@body)
       (db:close-database ,db))))

(defmacro with-folder ((folder) &body body)
  "Run BODY with a new folder of its own."
  `(let ((,folder (uiop:ensure-directory-pathname
                   (format nil "~adb-test-~36r" (uiop:native-namestring (uiop:temporary-directory))
                           (random (expt 36 10) (make-random-state t))))))
     (unwind-protect (progn ,@body)
       (uiop:delete-directory-tree ,folder :if-does-not-exist :ignore
                                           :validate (lambda (path)
                                                       (search "db-test-" (namestring path)))))))

(defun make-pens (db)
  (db:query db "CREATE TABLE pens (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE,
                                   size INTEGER CHECK (size > 0)) STRICT"))

(defun names (db)
  (mapcar #'first (db:query db "SELECT name FROM pens ORDER BY id")))

(defun add (db name &optional (size 1))
  (db:execute db "INSERT INTO pens (name, size) VALUES (?, ?)" name size))

(test values-come-back-as-they-were
  (with-db (db)
    (let ((octets (coerce #(0 255 7) '(vector (unsigned-byte 8)))))
      (is (equalp (list (list "a'b" -5 (1- (expt 2 63)) 1.5d0 nil octets ""))
                  (db:query db "SELECT ?, ?, ?, ?, ?, ?, ?" "a'b" -5 (1- (expt 2 63)) 1.5d0 nil
                            octets ""))))
    (let ((text (coerce (list (code-char 233) (code-char #x1F375) #\Newline) 'string)))
      (is (equal text (first (first (db:query db "SELECT ?" text))))))
    (is (equalp '((#())) (db:query db "SELECT ?" (make-array 0 :element-type '(unsigned-byte 8)))))
    (finishes (db:query db "SELECT 1e308 * 10"))))

(test a-value-that-would-change-is-refused
  (with-db (db)
    (dolist (value (list (expt 2 63) :red t 1/2 #\a '(1)
                         (format nil "cut~ahere" (code-char 0)) (string (code-char #xD800))))
      (signals db:database-error (db:query db "SELECT ?" value)))
    (signals db:database-error (db:query db "SELECT ?, ?" 1))
    (signals db:database-error (db:query db "SELECT ?" 1 2))
    (signals db:database-error (db:query db "SELECT 1; SELECT 2"))))

(test execute-says-how-many-rows-it-changed
  (with-db (db)
    (make-pens db)
    (is (eql 1 (add db "a")))
    (add db "b")
    (is (eql 2 (db:execute db "UPDATE pens SET size = 3")))
    (is (eql 0 (db:execute db "DELETE FROM pens WHERE name = ?" "c")))))

(defun kind (function)
  (handler-case (progn (funcall function) nil)
    (db:constraint-violation (c) (db:constraint-violation-kind c))))

(test a-broken-rule-has-its-kind
  (with-db (db)
    (make-pens db)
    (db:query db "CREATE TABLE caps (pen INTEGER NOT NULL REFERENCES pens (id)) STRICT")
    (add db "a")
    (is (eq :unique (kind (lambda () (add db "a")))))
    (is (eq :check (kind (lambda () (add db "b" 0)))))
    (is (eq :not-null (kind (lambda () (add db nil)))))
    (is (eq :foreign-key (kind (lambda () (db:query db "INSERT INTO caps VALUES (9)")))))))

(test no-error-shows-a-value
  (with-db (db)
    (make-pens db)
    (add db "swordfish")
    (flet ((text (function)
             (handler-case (progn (funcall function) "no error")
               (error (c) (format nil "~a ~s" c c)))))
      (dolist (text (list (text (lambda () (add db "swordfish")))
                          (text (lambda () (add db "x" "swordfish")))
                          (text (lambda () (db:query db "SELECT json_extract('{}', ?)" "swordfish")))
                          (text (lambda () (db:query db "SELECT ?" (list "swordfish"))))
                          (text (lambda () (db:query db "SELEC ?" "swordfish")))))
        (is (not (equal "no error" text)))
        (is (not (search "swordfish" text)) "~a" text)))))

(test an-error-leaves-no-statement-behind
  ;; SQLite does not close a file that has one, and says so only in the answer of its C function.
  (dolist (sql '("INSERT INTO pens VALUES (1, 'a', 1)" "SELECT 1; SELECT 2" "SELECT json('{')"
                 "SELECT ?" "SELEC" " -- nothing"))
    (let ((db (db:open-database ":memory:")))
      (make-pens db)
      (add db "a")
      (signals db:database-error (db:query db sql))
      (is (equal '("a") (names db)))
      (is (eq :ok (sqlite-ffi:sqlite3-close ({{top_ns}}.db.core::database-connection db))) "~a" sql)
      (setf ({{top_ns}}.db.core::database-connection db) nil))))

(test a-statement-sees-a-changed-table
  (with-db (db)
    (make-pens db)
    (add db "a")
    (is (equal '((1 "a" 1)) (db:query db "SELECT * FROM pens;
")))
    (db:query db "ALTER TABLE pens ADD COLUMN ink TEXT DEFAULT 'red'")
    (is (equal '((1 "a" 1 "red")) (db:query db "SELECT * FROM pens;
")))))

(test a-transaction-counts-as-a-whole
  (with-db (db)
    (make-pens db)
    (is (eql 7 (db:with-transaction (db) (add db "a") (add db "b") 7)))
    (signals error (db:with-transaction (db) (add db "c") (error "stop")))
    (signals db:constraint-violation (db:with-transaction (db) (add db "d") (add db "a")))
    (block early (db:with-transaction (db) (add db "e") (return-from early)))
    (signals error
      (db:with-transaction (db)
        (add db "f")
        (db:with-transaction (db) (add db "g"))
        (error "stop")))
    (is (equal '("a" "b") (names db)))
    (add db "h")
    (is (equal '("a" "b" "h") (names db)))))

(test others-wait-for-a-transaction
  (with-db (db)
    (make-pens db)
    (db:query db "INSERT INTO pens VALUES (1, 'count', 1)")
    (mapc #'bt:join-thread
          (loop repeat 8
                collect (bt:make-thread
                         (lambda ()
                           (loop repeat 20
                                 do (db:with-transaction (db)
                                      (let ((size (first (first (db:query db "SELECT size FROM pens")))))
                                        (bt:thread-yield)
                                        (db:query db "UPDATE pens SET size = ?" (1+ size)))))))))
    (is (equal '((161)) (db:query db "SELECT size FROM pens")))))

(test steps-run-once-and-in-order
  (with-folder (folder)
    (let* ((path (merge-pathnames "new/pens.db" folder))
           (one "CREATE TABLE pens (id INTEGER PRIMARY KEY, name TEXT) STRICT")
           (two '("ALTER TABLE pens ADD COLUMN size INTEGER" "INSERT INTO pens VALUES (1, 'a', 2)")))
      (with-db (db path)
        (is (eql 1 (db:migrate db "pens" (list one))))
        (is (eql 0 (db:migrate db "pens" (list one)))))
      (with-db (db path)
        (is (eql 1 (db:migrate db "pens" (list one two))))
        (is (equal '((1 "a" 2)) (db:query db "SELECT * FROM pens")))
        (is (eql 1 (db:migrate db "caps" '("CREATE TABLE caps (id INTEGER) STRICT")))
            "another store in the same file has its own steps")
        (signals db:database-error (db:migrate db "pens" (list one)))))))

(test a-step-that-fails-leaves-nothing
  (with-db (db)
    (signals db:database-error
      (db:migrate db "pens" '("CREATE TABLE a (id INTEGER) STRICT"
                              ("CREATE TABLE b (id INTEGER) STRICT" "CREATE TABEL c"))))
    (is (equal '(("a") ("migrations"))
               (db:query db "SELECT name FROM sqlite_schema WHERE type = 'table' ORDER BY name")))
    (is (eql 1 (db:migrate db "pens" '("CREATE TABLE a (id INTEGER) STRICT"
                                       "CREATE TABLE b (id INTEGER) STRICT"))))))

(test a-backup-is-a-whole-copy
  (with-folder (folder)
    (with-db (db (merge-pathnames "a.db" folder))
      (make-pens db)
      (add db "a")
      (let ((copy (merge-pathnames "copy.db" folder)))
        (db:backup db copy)
        (add db "b")
        (with-db (copied copy)
          (is (equal '("a") (names copied))))
        (signals db:database-error (db:backup db copy))))))

(test a-file-that-is-no-database-is-refused
  (with-folder (folder)
    (let ((path (merge-pathnames "text.db" folder)))
      (ensure-directories-exist path)
      (with-open-file (out path :direction :output)
        (loop repeat 100 do (write-line "This is no database." out)))
      (signals db:database-error (db:open-database path))
      (signals db:database-error (db:open-database folder)))))

(test a-closed-database-says-so
  (let ((db (db:open-database ":memory:")))
    (db:close-database db)
    (finishes (db:close-database db))
    (signals db:database-error (db:query db "SELECT 1"))))
