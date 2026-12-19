#!/usr/bin/env bash
# Build the one file a reviewer starts from, so a fresh session never has to
# scan the repository or read the executor's conversation.
#
#   scripts/review-pack.sh <N> [--spec <dir>] [--prefix <word>]
#
# Writes target/review/<prefix>-<N>.md with:
#   - the task file's Contract, Handoff and Review sections (<dir>/batches/NN-*.md)
#   - git diff --stat and the diff from the commit before "feat(<prefix>-N):" to
#     HEAD (lockfiles left out; capped at REVIEW_MAX_DIFF_LINES, default 3000)
#   - the executor's gate summary (target/gate/summary.txt)
#   - the review checklist (AGENTS.md Section 7)
# Prints the file's path. Defaults: --spec spec, --prefix batch.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,14p' "$0" >&2; exit 2; }
N=""; SPEC=spec; PREFIX=batch
while [ $# -gt 0 ]; do
  case "$1" in
    --spec) SPEC="${2:-}"; shift 2 || usage ;;
    --prefix) PREFIX="${2:-}"; shift 2 || usage ;;
    -h|--help) usage ;;
    *) [ -z "$N" ] || usage; N="$1"; shift ;;
  esac
done
[[ "$N" =~ ^[0-9]+$ ]] || usage
MAX="${REVIEW_MAX_DIFF_LINES:-3000}"

TASK="$(find "$SPEC/batches" -maxdepth 1 -name "$(printf '%02d' "$N")-*.md" | head -1)"
[ -n "$TASK" ] || { echo "No task file $SPEC/batches/$(printf '%02d' "$N")-*.md" >&2; exit 1; }

COMMIT="$(git log --format=%H --grep="^feat($PREFIX-$N):" -1)"
[ -n "$COMMIT" ] || { echo "No commit \"feat($PREFIX-$N): ...\" yet: run the executor first." >&2; exit 1; }
BASE="$(git rev-parse "$COMMIT^")"

section() { # <heading> <file>: the lines under "## <heading>" up to the next "## "
  awk -v h="## $1" '$0 == h {on=1; next} /^## / {on=0} on' "$2"
}

OUT="target/review/$PREFIX-$N.md"
mkdir -p "$(dirname "$OUT")"
EXCLUDES=(':(exclude)*.lock' ':(exclude)qlfile.lock')
{
  echo "# Review pack: $PREFIX $N"
  echo
  echo "Task file: \`$TASK\` (fill its **Review notes** there). Diff: \`$(git rev-parse --short "$BASE")..HEAD\`."
  echo "Start from this file; open other files only where the diff points."
  echo
  echo "## Contract"
  section Contract "$TASK"
  echo "## Executor's Handoff"
  section Handoff "$TASK"
  echo "## What to attack"
  section Review "$TASK"
  echo "## Gate summary (executor's last run)"
  echo
  if [ -f target/gate/summary.txt ]; then sed 's/^/    /' target/gate/summary.txt; else echo "(no target/gate/summary.txt: run scripts/gate.sh yourself)"; fi
  echo
  echo "## Changed files"
  echo
  git diff --stat "$BASE" HEAD -- . "${EXCLUDES[@]}" | sed 's/^/    /'
  echo
  echo "## Diff"
  echo
  echo '```diff'
  git diff "$BASE" HEAD -- . "${EXCLUDES[@]}" > "$OUT.diff"
  head -n "$MAX" "$OUT.diff"
  echo '```'
  lines="$(wc -l < "$OUT.diff")"
  if [ "$lines" -gt "$MAX" ]; then
    echo
    echo "(Diff cut at $MAX of $lines lines: run \`git diff $(git rev-parse --short "$BASE") HEAD -- <file>\` for the rest.)"
  fi
  echo
  awk '/^## 7\. Review Checklist/ {on=1} on' AGENTS.md
} > "$OUT"
rm -f "$OUT.diff"
echo "$OUT"
