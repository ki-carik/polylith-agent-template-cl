(defpackage #:{{top_ns}}.notes-fake.ifc
  (:use)
  (:documentation "The store of notes in memory. Loading it sets NOTES:*STORE*.")
  (:import-from #:{{top_ns}}.notes-fake.core #:memory-store)
  (:export #:memory-store))
