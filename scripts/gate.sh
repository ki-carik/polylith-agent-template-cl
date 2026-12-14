#!/usr/bin/env bash
# The Clean-Room Pre-Commit Gate: the one command every batch, reviewer, human
# and CI runs before a commit. Cold start (no REPL state), fails on the first error.
#
#   scripts/gate.sh                 # check, tests, lint, format (+ ClojureScript when present)
#   scripts/gate.sh --release       # also shadow-cljs release + uberjar for each project
#   scripts/gate.sh --fix-format    # rewrite formatting in place, then exit
#
# ClojureScript steps run automatically once the workspace has .cljs code
# (compile + release) or any .cljs/.cljc test (npm run test:cljs).
set -euo pipefail
cd "$(dirname "$0")/.."

RELEASE=0
for arg in "$@"; do
  case "$arg" in
    --release) RELEASE=1 ;;
    --fix-format) FIX=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

SRC_DIRS=()
for d in components bases development projects; do [ -d "$d" ] && SRC_DIRS+=("$d"); done
FMT_PATHS=("${SRC_DIRS[@]}")
[ -f build.clj ] && FMT_PATHS+=(build.clj)

if [ "${FIX:-0}" = 1 ]; then
  clojure -M:fmt fix "${FMT_PATHS[@]}"
  exit 0
fi

step() { printf '\n== %s\n' "$*"; }

kondo() { if command -v clj-kondo >/dev/null; then clj-kondo "$@"; else clojure -M:lint "$@"; fi; }

step "import library lint configs"
# Before tests (a test may check that a config was imported). Cached after the
# first run; its chatter goes to target/kondo-import.log. Commit .clj-kondo/imports.
CP_ALIASES=":dev:test"; [ -f shadow-cljs.edn ] && CP_ALIASES=":dev:test:cljs"
mkdir -p target
kondo --copy-configs --dependencies --parallel --lint "$(clojure -Spath -M$CP_ALIASES)" \
  >target/kondo-import.log 2>&1 || { tail -20 target/kondo-import.log; exit 1; }

step "poly check"
clojure -M:poly check

step "poly test :all :dev"
clojure -M:poly test :all :dev

step "clj-kondo"
# Import library-provided lint configs (cached after the first run; commit .clj-kondo/imports).
kondo --lint "${SRC_DIRS[@]}"

step "cljfmt check"
clojure -M:fmt check "${FMT_PATHS[@]}"

has() { [ -n "$(find "${SRC_DIRS[@]}" -name "$1" -not -path '*/node_modules/*' -print -quit 2>/dev/null)" ]; }
if [ -f shadow-cljs.edn ] && { has '*.cljs' || has '*_test.cljc'; }; then
  [ -d node_modules ] || { if [ -f package-lock.json ]; then npm ci; else npm install; fi; }
  if has '*.cljs' && [ -n "$(find bases -name '*.cljs' -print -quit 2>/dev/null)" ]; then
    step "shadow-cljs compile app (0 warnings)"
    out="$(npx shadow-cljs compile app 2>&1)"; echo "$out" | tail -3
    if echo "$out" | grep -q -E "WARNING|------ ERROR"; then echo "$out" | grep -A12 -E "WARNING|ERROR"; exit 1; fi
    if [ "$RELEASE" = 1 ]; then
      step "shadow-cljs release app (0 warnings)"
      out="$(npx shadow-cljs release app 2>&1)"; echo "$out" | tail -3
      if echo "$out" | grep -q -E "WARNING|------ ERROR"; then echo "$out" | grep -A12 -E "WARNING|ERROR"; exit 1; fi
    fi
  fi
  if has '*_test.cljs' || has '*_test.cljc'; then
    step "ClojureScript tests"
    npm run --silent test:cljs
  fi
fi

if [ "$RELEASE" = 1 ]; then
  for p in projects/*/; do
    [ -f "$p/deps.edn" ] || continue
    name="$(basename "$p")"
    step "uberjar: $name"
    clojure -T:build uber :project "\"$name\""
  done
fi

printf '\nGate passed.\n'
