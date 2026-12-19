#!/usr/bin/env bash
# The Red -> Green loop: one system in a fresh Lisp (no REPL state, no port).
#
#   scripts/check.sh {{top_ns}}.hello              # SBCL
#   scripts/check.sh {{top_ns}}.hello --lisp ecl   # ECL
#
# 1. loads the system's dependencies quietly (libraries pinned in qlfile.lock);
# 2. compiles the system and <system>/test from source: every warning and
#    style-warning (undefined function or variable = a typo or an invented
#    symbol) is a failure;
# 3. runs the FiveAM suite named :<system>.
# Prints one line per problem (at most 30) and a summary line; the full output
# is in target/check/<system>.log. Exit 0 only when all of it passes. The FAIL
# lines are the Red evidence to record.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,16p' "$0" >&2; exit 2; }
SYSTEM=""; IMPL=sbcl
while [ $# -gt 0 ]; do
  case "$1" in
    --lisp) IMPL="${2:-}"; shift 2 || usage ;;
    -h|--help) usage ;;
    -*) echo "unknown option: $1" >&2; usage ;;
    *) [ -z "$SYSTEM" ] || usage; SYSTEM="$1"; shift ;;
  esac
done
[ -n "$SYSTEM" ] || usage

# Passed through the environment, never spliced into Lisp source.
export WS_SYSTEM="$SYSTEM"
exec scripts/lisp.sh "$IMPL" '(ws:check (uiop:getenv "WS_SYSTEM"))'
