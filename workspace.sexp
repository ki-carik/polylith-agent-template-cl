;;;; Polylith workspace metadata, read by scripts/ (with *read-eval* nil).
;;;; ASDF systems carry the top package as a prefix ("{{top_ns}}.<brick>"), and a
;;;; component's public API is its "{{top_ns}}.<brick>.ifc" package.
(:top-package "{{top_ns}}"
 :interface "ifc"
 ;; Every brick must compile and pass its tests on each of these: ("sbcl" "ecl"),
 ;; ("sbcl") or ("ecl"), set by scripts/init.sh. The first is the default Lisp of
 ;; scripts/poly, expand.sh and repl.sh. .lisp-versions pins their versions.
 :lisps ("sbcl" "ecl")
 ;; Reviewers tag each verified batch stable-batch-N; poly test runs what changed since.
 :tag-patterns (:stable "stable-*" :release "v[0-9]*")
 ;; Deployable projects: projects/<name>/ with one .asd each.
 :projects ("hello-cli"))
