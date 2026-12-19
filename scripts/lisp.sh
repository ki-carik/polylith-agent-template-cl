#!/usr/bin/env bash
# Run one form in a fresh Lisp with this workspace set up: the pinned libraries
# from .qlot/ and every brick registered with ASDF (scripts/lisp/workspace.lisp).
# No init files are read, so ~/.sbclrc or ~/.eclrc cannot change the result.
#
#   scripts/lisp.sh sbcl '(ws:check "{{top_ns}}.hello")'
#   scripts/lisp.sh ecl  '(print (asdf:asdf-version))'
#
# Exit 0 when the form returns, 1 when it signals an error (or what it passes to uiop:quit).
set -euo pipefail
cd "$(dirname "$0")/.."

IMPL="${1:?usage: scripts/lisp.sh <sbcl|ecl> '<form>'}"
FORM="${2:?usage: scripts/lisp.sh <sbcl|ecl> '<form>'}"
[ -f .qlot/setup.lisp ] || { echo "No .qlot/ here: run 'qlot install' first." >&2; exit 2; }

TOPLEVEL="(ws:run-toplevel (lambda () $FORM))"
case "$IMPL" in
  sbcl) exec sbcl --noinform --non-interactive --no-sysinit --no-userinit \
          --load .qlot/setup.lisp --load scripts/lisp/workspace.lisp --eval "$TOPLEVEL" </dev/null ;;
  ecl)  exec ecl -norc -eval '(setf *load-verbose* nil)' \
          -eval '(load ".qlot/setup.lisp")' -eval '(load "scripts/lisp/workspace.lisp")' \
          -eval "$TOPLEVEL" </dev/null ;;
  *) echo "unknown Lisp: $IMPL (use sbcl or ecl)" >&2; exit 2 ;;
esac
