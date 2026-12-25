#!/usr/bin/env bash
# The Clean-Room Pre-Commit Gate: the one command every batch, reviewer, human
# and CI runs before a commit. Cold processes only; stops at the first failure.
#
#   scripts/gate.sh               # versions, START-HERE.md's length, poly check/test on each Lisp in :lisps, format, js
#   scripts/gate.sh --release     # also build each project's binary (SBCL if in :lisps, else ECL)
#   scripts/gate.sh --fix-format  # run clfmt -i on source files, then exit
#
# Logs: target/gate/<step>.log; one line per step in target/gate/summary.txt.
# (The format step is skipped, with a warning, when clfmt is not on PATH. There is
# no separate lint step: check.sh already fails on every compiler warning.)
set -euo pipefail
cd "$(dirname "$0")/.."

RELEASE=0
FIX_FORMAT=0
for arg in "$@"; do
  case "$arg" in
    --release) RELEASE=1 ;;
    --fix-format) FIX_FORMAT=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

# Every .lisp and .asd source file the formatter owns (test fixtures are data).
source_files() {
  local dir
  for dir in components bases development projects scripts/lisp; do
    if [ -d "$dir" ]; then
      find "$dir" -type f \( -name '*.lisp' -o -name '*.asd' \) -not -path '*/fixtures/*'
    fi
  done | sort
}

if [ "$FIX_FORMAT" = 1 ]; then
  if ! command -v clfmt >/dev/null 2>&1; then
    echo "error: clfmt is not on PATH, so nothing was formatted (see README, Step 0)" >&2
    exit 1
  fi
  while IFS= read -r file; do
    clfmt -i "$file"
  done < <(source_files)
  exit 0
fi

LOGS=target/gate
rm -rf "$LOGS"; mkdir -p "$LOGS"

# Every brick is compiled from its source in this run, into a new folder its steps share.
mkdir -p target/fasls
# A check that was killed leaves its folder behind; a day later nothing uses it.
find target/fasls -mindepth 1 -maxdepth 1 -mmin +1440 -exec rm -rf {} +
WS_FASLS="$(mktemp -d "$PWD/target/fasls/gate.XXXXXX")"
export WS_FASLS
trap 'rm -rf "$WS_FASLS"' EXIT

# Primary system names: ASDF finds a system by its .asd file name.
asd_files() { find "$@" -name '*.asd' -not -path '*/fixtures/*' 2>/dev/null | sort; }
system_of() { basename "$1" .asd; }

# One line per step, also kept in target/gate/summary.txt for the review pack.
SUMMARY="$LOGS/summary.txt"
say() { printf '%s\n' "$*" | tee -a "$SUMMARY"; }

run_step() { # <label> <log> <command...>
  local label="$1" log="$2"; shift 2
  if "$@" >"$log" 2>&1; then
    say "ok    $label"
  else
    say "FAIL  $label  (log: $log)"
    tail -30 "$log" | tee -a "$SUMMARY"
    exit 1
  fi
}

# Both print nothing (a warn line, never an abort) when the version is unknown.
pinned_version() {
  [ -f .lisp-versions ] || return 0
  awk -v name="$1" '$1 == name { print $2; exit }' .lisp-versions
}
installed_version() { { "$1" --version 2>/dev/null || true; } | head -n 1 | awk '{print $2}'; }
version_ok() { [ "$1" = "$2" ] || [[ "$2" == "$1".* ]]; }

# The Lisps every brick must pass on: :lisps in workspace.sexp (set by scripts/init.sh).
if ! lisps_out="$(scripts/lisps.sh 2>&1)"; then
  say "FAIL  versions  ($lisps_out)"
  exit 1
fi
mapfile -t LISPS <<< "$lisps_out"
for impl in "${LISPS[@]}"; do
  if ! command -v "$impl" >/dev/null 2>&1; then
    say "FAIL  versions  ($impl is not on PATH; it is in :lisps of workspace.sexp)"
    exit 1
  fi
done
version_warnings=()
for impl in "${LISPS[@]}"; do
  want="$(pinned_version "$impl")"
  got="$(installed_version "$impl")"
  if ! version_ok "$want" "$got"; then
    version_warnings+=("$impl expected ${want:-?}, got ${got:-?}")
  fi
done
if [ ${#version_warnings[@]} -eq 0 ]; then
  say "ok    versions"
else
  version_msg=""
  for warning in "${version_warnings[@]}"; do
    version_msg="${version_msg:+$version_msg; }$warning"
  done
  say "warn  versions  ($version_msg)"
fi

# One page that says where the work stands. Too long is no error: nobody would read it.
if [ ! -f START-HERE.md ]; then
  say "skip  START-HERE.md  (there is none; AGENTS.md Section 5 says what it holds)"
elif words="$(wc -w < START-HERE.md)" && [ "$words" -gt 700 ]; then
  say "warn  START-HERE.md  ($words words, more than one page of 700: remove what is done, move details to spec/)"
else
  say "ok    START-HERE.md"
fi

run_step "poly check" "$LOGS/poly-check.log" scripts/poly check
for impl in "${LISPS[@]}"; do
  run_step "check ws.poly ($impl)" "$LOGS/check-ws.poly-$impl.log" scripts/check.sh ws.poly --lisp "$impl"
done
for impl in "${LISPS[@]}"; do
  run_step "poly test :all ($impl)" "$LOGS/poly-test-$impl.log" scripts/poly test :all --lisp "$impl"
done

if command -v clfmt >/dev/null 2>&1; then
  format_log="$LOGS/format.log"
  format_out="$LOGS/format.out"
  : > "$format_log"
  format_bad=0
  while IFS= read -r file; do
    if ! clfmt < "$file" > "$format_out" 2>>"$format_log"; then
      printf 'clfmt failed on %s\n' "$file" >> "$format_log"
      format_bad=1
      break
    fi
    if ! cmp -s "$format_out" "$file"; then
      {
        printf 'format differs: %s\n' "$file"
        diff -u --label "$file" --label "$file (clfmt)" "$file" "$format_out" | head -n 20 || true
      } >> "$format_log"
      format_bad=1
      break
    fi
  done < <(source_files)
  rm -f "$format_out"
  if [ "$format_bad" = 0 ]; then
    say "ok    format"
  else
    say "FAIL  format  (log: $format_log)"
    head -n 21 "$format_log" | tee -a "$SUMMARY"
    exit 1
  fi
else
  say "skip  format  (warning: clfmt not on PATH, formatting not checked)"
fi

node_check() {
  local file
  for file in "$@"; do
    echo "check $file"
    node --check "$file" || return 1
  done
}
mapfile -t js_files < <(find bases -type f -name '*.js' -path '*/static/*' 2>/dev/null | sort)
if [ ${#js_files[@]} -eq 0 ]; then
  say "skip  js  (no bases/*/static/**/*.js files)"
else
  run_step "js" "$LOGS/js.log" node_check "${js_files[@]}"
fi

if [ "$RELEASE" = 1 ]; then
  # SBCL makes self-contained binaries; an ECL binary needs ECL where it runs.
  build_lisp=ecl
  for impl in "${LISPS[@]}"; do [ "$impl" = sbcl ] && build_lisp=sbcl; done
  while IFS= read -r asd; do
    sys="$(system_of "$asd")"
    export WS_SYSTEM="$sys"
    run_step "build $sys ($build_lisp)" "$LOGS/build-$sys.log" \
      scripts/lisp.sh "$build_lisp" '(ws:build (uiop:getenv "WS_SYSTEM"))'
  done < <(asd_files projects)
fi

say "gate passed $(date -u +%Y-%m-%dT%H:%M:%SZ) at $(git rev-parse --short HEAD)$(git diff --quiet HEAD 2>/dev/null || echo ' + uncommitted changes')"
