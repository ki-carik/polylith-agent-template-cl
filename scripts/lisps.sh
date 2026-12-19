#!/usr/bin/env bash
# The Lisps this workspace targets, from :lisps in workspace.sexp, one per line;
# the first is the default for tools that run on one Lisp (poly, expand, repl).
# scripts/init.sh sets them (SBCL, ECL or both).
#
#   scripts/lisps.sh             # e.g. "sbcl" then "ecl"
#   scripts/lisps.sh --default   # the first one
set -euo pipefail
cd "$(dirname "$0")/.."

line="$(grep -E '^[[:space:]]*:lisps[[:space:]]*\(' workspace.sexp | head -n 1 || true)"
mapfile -t lisps < <(printf '%s\n' "$line" | sed -n 's/.*(\(.*\)).*/\1/p' | tr -d '"' | tr -s ' \t' '\n' | sed '/^$/d')
[ ${#lisps[@]} -gt 0 ] || { echo 'workspace.sexp: no :lisps ("sbcl" "ecl") line' >&2; exit 2; }
for lisp in "${lisps[@]}"; do
  case "$lisp" in sbcl|ecl) ;; *) echo "workspace.sexp: unknown Lisp in :lisps: $lisp (use sbcl, ecl)" >&2; exit 2 ;; esac
done
if [ "${1:-}" = "--default" ]; then echo "${lisps[0]}"; else printf '%s\n' "${lisps[@]}"; fi
