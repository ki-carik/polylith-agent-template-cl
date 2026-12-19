(defpackage #:{{top_ns}}.hello.ifc
  (:use)
  (:documentation "Public API of the hello component: the only package other
bricks may use. It holds no code; it re-exports symbols defined in core.")
  (:import-from #:{{top_ns}}.hello.core
                #:greet)
  (:export #:greet))
