(defpackage #:{{top_ns}}.fetch.ifc
  (:use)
  (:documentation "Public API of the fetch component: a page from an address someone else chose.")
  (:import-from #:{{top_ns}}.fetch.core
                #:fetch #:fetch-refused #:fetch-refused-reason #:public-address-p)
  (:export #:fetch #:fetch-refused #:fetch-refused-reason #:public-address-p))
