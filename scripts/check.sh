#!/usr/bin/env bash
# Load one system in a fresh Lisp and run its FiveAM suite: the Red -> Green loop.
#
#   scripts/check.sh {{top_ns}}.hello              # SBCL
#   scripts/check.sh {{top_ns}}.hello --lisp ecl   # ECL
#
# The suite is the system's test system (<system>/test), whose suite is named by
# the keyword :<system>. Exit 0 only when the system loads and every test passes.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,8p' "$0" >&2; exit 2; }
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
