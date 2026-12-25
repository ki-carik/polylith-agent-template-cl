---
name: run-batches
description: Run one batch or a range of batches from spec/batches.md: each batch's executor, then its reviewer, with the agent and model each tier maps to in scripts/agents.conf; verify commits and checkboxes, retry or escalate, notify the person, and clean up leftover processes. Use when the user asks to run, execute or review batches.
---
Batches to run: $ARGUMENTS
(If that shows a placeholder instead of real arguments, your agent does not fill them in: use the text the user wrote after the workflow name.)
The first number is the first batch, the optional second number the last.

The loop is a plain script, so it spends no tokens while agents work:

1. Run `scripts/run-batches.sh <first> [<last>]` from the repo root, in the background,
   and wait for it to exit (each batch takes minutes to an hour). Do not read the agent
   logs while it runs. It executes each batch, builds the review pack, reviews it,
   checks every commit, checkbox and tag, retries and escalates, stops leftover
   processes, and notifies the person (`scripts/notify.sh`).
2. When it exits:
   - **0**: every batch was executed and reviewed. Report from `git log --oneline` and
     each task file's **Review notes** (`spec/batches/NN-*.md`), not from the logs.
   - **1**: a batch failed after retries and escalation. Read only the last 30 lines of
     the newest log in `target/runs/`, say what failed, and stop: the person decides.
   - **2**: a usage problem (for example uncommitted changes). Fix it if it is yours,
     otherwise report it.
   - **3**: a tier maps to `self` in `scripts/agents.conf`. The script printed the
     instruction for that step; do the step yourself as below, then run the script
     again with the same arguments (finished steps are skipped).

**A `self` step.** If your agent can start a subagent (a fresh session with a clean
context), do the step in one: give it the printed instruction plus the repo path, tell
it to follow `AGENTS.md`, to commit with the exact message the instruction names, not to
stage untracked files that are not part of the batch, never to push or deploy, and to
stop every process it started. If it cannot, do the step in this session: re-read
`AGENTS.md` and the one task file first. A review must stay independent of the
execution, so before a review in the same session read the review pack cold, as if
someone else wrote the code, and say in the Review notes that it ran in the executor's
session. Better: map that tier to a headless agent in `scripts/agents.conf`.

Whenever you stop to wait for the person, first run
`scripts/notify.sh "Batch N needs you" "<what is blocked>" critical`. Keep every message
to batch numbers and a status: no code, paths or secrets, since a phone push leaves
the machine. Never run `git push`. Never deploy.

When a batch failed or needs the person, write what is blocked and what they must do into
`START-HERE.md`, "Waiting for you", and commit it (`docs: batch N waits for ...`). When the
script noted that a review left `START-HERE.md` as it was, bring it up to date yourself.

End with a short report per batch: commits, what the reviewer found and fixed, the gate
result, and anything left open for the person.
