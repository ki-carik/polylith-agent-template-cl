#!/usr/bin/env bash
# The Red -> Green loop: one system in a fresh Lisp (no REPL state, no port).
#
#   scripts/check.sh {{top_ns}}.hello              # on every Lisp in :lisps (workspace.sexp)
#   scripts/check.sh {{top_ns}}.hello --lisp ecl   # on one Lisp
#
# 1. loads the system's dependencies quietly (libraries pinned in qlfile.lock);
# 2. compiles the system and <system>/test from source: every warning and
#    style-warning (undefined function or variable = a typo or an invented
#    symbol) is a failure;
# 3. runs the FiveAM suite named :<system>.
# Prints one line per problem (at most 30) and a summary line per Lisp; the full
# output is in target/check/<lisp>/<system>.log. Exit 0 only when all of it
# passes on every Lisp. The FAIL lines are the Red evidence to record.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,16p' "$0" >&2; exit 2; }
SYSTEM=""; IMPL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --lisp) IMPL="${2:-}"; shift 2 || usage ;;
    -h|--help) usage ;;
    -*) echo "unknown option: $1" >&2; usage ;;
    *) [ -z "$SYSTEM" ] || usage; SYSTEM="$1"; shift ;;
  esac
done
[ -n "$SYSTEM" ] || usage

if [ -n "$IMPL" ]; then lisps=("$IMPL"); else mapfile -t lisps < <(scripts/lisps.sh); fi

# Passed through the environment, never spliced into Lisp source.
export WS_SYSTEM="$SYSTEM"
status=0
for lisp in "${lisps[@]}"; do
  scripts/lisp.sh "$lisp" '(ws:check (uiop:getenv "WS_SYSTEM"))' || status=1
done
exit "$status"
