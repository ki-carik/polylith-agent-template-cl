(defpackage #:{{top_ns}}.db.ifc
  (:use)
  (:documentation "Public API of the db component: one SQLite file.")
  (:import-from #:{{top_ns}}.db.core
                #:open-database #:close-database #:query #:execute #:with-transaction #:migrate
                #:backup #:database-error #:constraint-violation #:constraint-violation-kind)
  (:export #:open-database #:close-database #:query #:execute #:with-transaction #:migrate
           #:backup #:database-error #:constraint-violation #:constraint-violation-kind))
