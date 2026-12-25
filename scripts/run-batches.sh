#!/usr/bin/env bash
# Run batches unattended: for each batch, its executor, then its reviewer, each
# a fresh headless agent (scripts/agent.sh maps the tier to a CLI and model in
# scripts/agents.conf). The loop itself is plain shell, so it costs no tokens.
#
#   scripts/run-batches.sh <first> [<last>] [--spec <dir>] [--prefix <word>]
#
# Per batch, with the tiers and boxes from the tracker in <dir>/batches.md:
#   1. executor (skipped if Executed is ticked): must leave "feat(<prefix>-N): ..."
#      as the last commit and tick Executed. Retried once on its tier, then each
#      further run one tier higher, up to higher-tier model.
#   2. reviewer (skipped if Reviewed is ticked), starting from scripts/review-pack.sh:
#      must commit "review(<prefix>-N): ...", tick Reviewed and tag stable-<prefix>-N.
#      Retried once. Says so when the review left START-HERE.md as it was.
#   3. stops what the step left running (scripts/repl.sh, target/pids/*.pid) and
#      notifies (scripts/notify.sh). Agents run with NOTIFY_QUIET=1.
# Agent output: target/runs/<prefix>-N-<step>-<try>.log (never read by a model
# unless a step fails). Limits: BATCH_TIMEOUT per agent run (default 3h).
# Exit 0 all done, 1 a batch failed, 3 a tier is "self" (run that step in your
# own session; the run-batches workflow does this, then calls this script again).
set -uo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,21p' "$0" >&2; exit 2; }
FIRST=""; LAST=""; SPEC=spec; PREFIX=batch
while [ $# -gt 0 ]; do
  case "$1" in
    --spec) SPEC="${2:-}"; shift 2 || usage ;;
    --prefix) PREFIX="${2:-}"; shift 2 || usage ;;
    -h|--help) usage ;;
    *) if [ -z "$FIRST" ]; then FIRST="$1"; elif [ -z "$LAST" ]; then LAST="$1"; else usage; fi; shift ;;
  esac
done
[[ "$FIRST" =~ ^[0-9]+$ ]] || usage
LAST="${LAST:-$FIRST}"
[[ "$LAST" =~ ^[0-9]+$ ]] || usage
TRACKER="$SPEC/batches.md"
[ -f "$TRACKER" ] || { echo "No tracker $TRACKER" >&2; exit 2; }
TIMEOUT="${BATCH_TIMEOUT:-3h}"
RUNS=target/runs; mkdir -p "$RUNS"

say() { printf '[run-batches] %s\n' "$*"; }
notify() { scripts/notify.sh "$@" || true; }
fail() { # <batch> <message>
  say "FAILED: $2"
  notify "Batch $1 needs you" "$2" critical
  exit 1
}

# Tracker row "| N | task | executor | reviewer | [ ] | [ ] |" -> one field.
field() { # <batch> <column 1..6>
  awk -F'|' -v n="$1" -v c="$2" '
    { gsub(/^[ \t]+|[ \t]+$/, "", $2) }
    $2 == n { v = $(c + 1); gsub(/`/, "", v); gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit }' "$TRACKER"
}
ticked() { [ "$(field "$1" "$2")" = "[x]" ]; }
task_file() { find "$SPEC/batches" -maxdepth 1 -name "$(printf '%02d' "$1")-*.md" | head -1; }
last_subject() { git log -1 --format=%s; }
higher() {
  case "$1" in
    "lower-tier model") echo "mid-tier model" ;;
    "mid-tier model") echo "higher-tier model" ;;
    *) echo "" ;;
  esac
}

cleanup() { # stop what a step left running, by its own PID files only
  [ -f .swank-pid ] && scripts/repl.sh stop >/dev/null 2>&1
  for pidfile in target/pids/*.pid; do
    [ -f "$pidfile" ] || continue
    pid="$(cat "$pidfile")"
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      say "stopping leftover $(basename "$pidfile" .pid) (pid $pid)"
      kill "$pid" 2>/dev/null
    fi
    rm -f "$pidfile"
  done
}

run_agent() { # <batch> <step> <try> <tier> <instruction> -> agent's exit code
  local log="$RUNS/$PREFIX-$1-$2-$3.log"
  mkdir -p "$RUNS" # an agent may have deleted target/ while cleaning up
  say "batch $1 $2 (try $3, $4): log $log"
  NOTIFY_QUIET=1 timeout --kill-after=60 "$TIMEOUT" \
    scripts/agent.sh "$4" "$5" >"$log" 2>&1 </dev/null
  local code=$?
  cleanup
  if [ "$code" = 3 ]; then
    say "tier \"$4\" is self: do this step in your own session, then run this script again:"
    say "  $5"
    exit 3
  fi
  [ "$code" = 124 ] && say "timed out after $TIMEOUT"
  return "$code"
}

clean_tree() { [ -z "$(git status --porcelain)" ]; }

execute() { # <batch>
  local n="$1" task tier try=1 instruction
  task="$(task_file "$n")"
  tier="$(field "$n" 3)"
  instruction="Read AGENTS.md and $task. Execute batch $n exactly as that file's Steps say: fill its Handoff, tick Executed for batch $n in $TRACKER, and finish with the commit \"feat($PREFIX-$n): <summary>\". Read no other batch files. Do not push or deploy."
  while :; do
    run_agent "$n" exec "$try" "$tier" "$instruction"
    if ticked "$n" 5 && [[ "$(last_subject)" == "feat($PREFIX-$n):"* ]] && clean_tree; then
      return 0
    fi
    if ticked "$n" 5 && ! [[ "$(last_subject)" == "feat($PREFIX-$n):"* ]]; then
      say "Executed is ticked but not committed: asking it to verify and commit"
    elif [ "$try" -ge 2 ]; then
      tier="$(higher "$tier")"
      [ -n "$tier" ] || fail "$n" "executor failed after retry and escalation (see $RUNS)"
      say "escalating to $tier"
    fi
    try=$((try + 1))
    [ "$try" -le 4 ] || fail "$n" "executor did not finish after $((try - 1)) runs (see $RUNS)"
  done
}

review() { # <batch>
  local n="$1" task tier try instruction pack before
  before="$(git rev-parse HEAD)"
  task="$(task_file "$n")"
  tier="$(field "$n" 4)"
  pack="$(scripts/review-pack.sh "$n" --spec "$SPEC" --prefix "$PREFIX")" ||
    fail "$n" "could not build the review pack"
  instruction="Read AGENTS.md and $pack (the review pack for batch $n; its task file is $task). Review and fix batch $n as AGENTS.md Section 5 step 3 says, starting from that pack: fill the task's Review notes, tick Reviewed for batch $n in $TRACKER, bring START-HERE.md up to date, commit \"review($PREFIX-$n): <summary>\", then git tag stable-$PREFIX-$n. Do not push or deploy."
  for try in 1 2; do
    run_agent "$n" review "$try" "$tier" "$instruction"
    if ticked "$n" 6 && [[ "$(last_subject)" == "review($PREFIX-$n):"* ]] &&
       git rev-parse -q --verify "refs/tags/stable-$PREFIX-$n" >/dev/null && clean_tree; then
      # Not worth another run, but somebody should know.
      if [ -f START-HERE.md ] && git diff --quiet "$before" HEAD -- START-HERE.md; then
        say "note: the review of batch $n left START-HERE.md as it was; check that it still says what is true"
      fi
      return 0
    fi
  done
  fail "$n" "review did not finish (see $RUNS)"
}

clean_tree || { echo "The working tree has uncommitted changes: commit or stash them first." >&2; exit 2; }
done_count=0
for n in $(seq "$FIRST" "$LAST"); do
  [ -n "$(field "$n" 1)" ] || fail "$n" "batch $n is not in $TRACKER"
  [ -n "$(task_file "$n")" ] || fail "$n" "no task file for batch $n in $SPEC/batches/"
  if ticked "$n" 5 && ticked "$n" 6; then say "batch $n already reviewed"; continue; fi
  ticked "$n" 5 || execute "$n"
  ticked "$n" 6 || review "$n"
  say "batch $n reviewed"
  notify "Batch $n reviewed" "Batch $n executed and reviewed" normal
  done_count=$((done_count + 1))
done
notify "Batches $FIRST-$LAST done" "$done_count batches executed and reviewed" normal
say "done: batches $FIRST-$LAST"
