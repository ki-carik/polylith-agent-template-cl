(defpackage #:{{top_ns}}.settings.ifc
  (:use)
  (:documentation "Public API of the settings component.")
  (:import-from #:{{top_ns}}.settings.core
                #:read-settings #:setting #:report #:reveal
                #:wrong-settings #:wrong-settings-problems)
  (:export #:read-settings #:setting #:report #:reveal
           #:wrong-settings #:wrong-settings-problems))
