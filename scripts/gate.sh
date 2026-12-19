#!/usr/bin/env bash
# The Clean-Room Pre-Commit Gate: the one command every batch, reviewer, human
# and CI runs before a commit. Only cold Lisp processes (no REPL state); stops
# at the first failure and shows the end of its log.
#
#   scripts/gate.sh             # every system: load + FiveAM suite, on SBCL
#   scripts/gate.sh --release   # also build each project's binary (SBCL)
#
# Logs: target/gate/<step>.log; one line per step in target/gate/summary.txt.
# (Port in progress: poly check, ECL, lint and format join this gate later.)
set -euo pipefail
cd "$(dirname "$0")/.."

RELEASE=0
for arg in "$@"; do
  case "$arg" in
    --release) RELEASE=1 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

LOGS=target/gate
rm -rf "$LOGS"; mkdir -p "$LOGS"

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

run_step "poly check" "$LOGS/poly-check.log" scripts/poly check
run_step "check ws.poly (sbcl)" "$LOGS/check-ws.poly-sbcl.log" scripts/check.sh ws.poly

while IFS= read -r asd; do
  sys="$(system_of "$asd")"
  run_step "check $sys (sbcl)" "$LOGS/check-$sys-sbcl.log" scripts/check.sh "$sys"
done < <(asd_files components bases development projects)

if [ "$RELEASE" = 1 ]; then
  while IFS= read -r asd; do
    sys="$(system_of "$asd")"
    export WS_SYSTEM="$sys"
    run_step "build $sys (sbcl)" "$LOGS/build-$sys.log" \
      scripts/lisp.sh sbcl '(ws:build (uiop:getenv "WS_SYSTEM"))'
  done < <(asd_files projects)
fi

say "gate passed $(date -u +%Y-%m-%dT%H:%M:%SZ) at $(git rev-parse --short HEAD)$(git diff --quiet HEAD 2>/dev/null || echo ' + uncommitted changes')"
