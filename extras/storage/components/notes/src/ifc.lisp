(defpackage #:{{top_ns}}.notes.ifc
  (:use)
  (:documentation "Public API of the notes component: a store of notes.")
  (:import-from #:{{top_ns}}.notes.core
                #:*store* #:open-store #:close-store
                #:note #:make-note #:note-id #:note-title #:note-text
                #:add #:find-note #:all-notes #:change #:remove-note #:title-taken)
  (:export #:*store* #:open-store #:close-store
           #:note #:make-note #:note-id #:note-title #:note-text
           #:add #:find-note #:all-notes #:change #:remove-note #:title-taken))
