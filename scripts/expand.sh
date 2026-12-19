#!/usr/bin/env bash
# Print a macro call's expansion, to check it before and after writing the macro.
#
#   scripts/expand.sh <system> '<form>' [--package <pkg>] [--all] [--lisp sbcl|ecl]
#   scripts/expand.sh {{top_ns}}.util '(with-retry (3) (fetch))' --package {{top_ns}}.util.core
#
# Loads <system>, reads the form in <pkg> (default: the system's core package,
# <system>.core) with *read-eval* off, and prints its macroexpand-1, or the full
# macroexpand with --all. Gensyms print as #:G123 (one used twice: #1=#:G123 ... #1#),
# so compare shapes, not names. Test packages work too (the test system is loaded).
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,10p' "$0" >&2; exit 2; }
[ $# -ge 2 ] || usage
SYSTEM="$1"; FORM="$2"; shift 2
PKG="$SYSTEM.core"; ALL=nil; IMPL="$(scripts/lisps.sh --default)"
while [ $# -gt 0 ]; do
  case "$1" in
    --package) PKG="${2:-}"; shift 2 || usage ;;
    --all) ALL=t; shift ;;
    --lisp) IMPL="${2:-}"; shift 2 || usage ;;
    *) usage ;;
  esac
done

# Passed through the environment, never spliced into Lisp source.
export WS_SYSTEM="$SYSTEM" WS_FORM="$FORM" WS_PACKAGE="$PKG"
exec scripts/lisp.sh "$IMPL" "(ws:expand (uiop:getenv \"WS_SYSTEM\") (uiop:getenv \"WS_FORM\") (uiop:getenv \"WS_PACKAGE\") :all $ALL)"
