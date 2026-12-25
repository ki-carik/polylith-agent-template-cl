(defpackage #:{{top_ns}}.notes-live.ifc
  (:use)
  (:documentation "The store of notes in SQLite. Loading it sets NOTES:*STORE*.")
  (:import-from #:{{top_ns}}.notes-live.core #:sqlite-store)
  (:export #:sqlite-store))
