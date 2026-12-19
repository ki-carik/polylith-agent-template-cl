---
name: run-batches
description: Run one batch or a range of batches from spec/batches.md: each batch's executor, then its reviewer, with the agent and model each tier maps to in scripts/agents.conf; verify commits and checkboxes, retry or escalate, and clean up leftover processes. Use when the user asks to run, execute or review batches.
---
Batches to run: $ARGUMENTS
(If that shows a placeholder instead of real arguments, your agent does not fill them in: use the text the user wrote after the workflow name.)
The first number is the first batch, the optional second number the last. Run them from
`spec/batches.md` one at a time, in order. With one number, run only that batch.

For each batch N, read its **Suggested Executor** and **Suggested Reviewer** tier
(for example `mid-tier model`) and run `bash scripts/agent.sh "<tier>" "<instruction>"`
from the repo root, in the background, and wait for it to finish (these runs take
minutes to an hour). The script picks the agent and model for that tier from
`scripts/agents.conf`. If it prints `self` (exit code 3), the session running this
workflow does the step:
- If your agent can start a subagent (a fresh session with a clean context), do the step
  in one: give it the same instruction plus the repo path, tell it to follow `AGENTS.md`,
  to commit with the exact message the prompt names, not to stage untracked files that
  are not part of the batch, never to push or deploy, and to stop every process it started.
- If it cannot, do the step in this session, re-reading `AGENTS.md` and the batch prompt
  first. A review must stay independent of the execution, so before a review in the same
  session, read the diff cold as if someone else wrote it, and say in the Reviewer Notes
  that it ran in the executor's session. Better: map that tier to a headless agent in
  `scripts/agents.conf`.

1. Execute (skip if its `Executed` box is already `[x]`):
   Instruction: `read @spec/batches.md run batch N executor prompt`
   Then check that `git log -1` shows the `feat(batch-N)` commit and `Executed` is ticked.
   - If `Executed` is ticked but there is no commit (the agent ran out of turns), run it
     once more: it should verify the work and commit.
   - If it failed otherwise, run it once more. If it fails twice, escalate one tier, as the
     file's rules say.

2. Review (skip if its `Reviewed` box is already `[x]`):
   Instruction: `read @spec/batches.md run batch N review prompt`, using the reviewer tier.
   Then check that the `review(batch-N)` commit landed and `Reviewed` is ticked.

3. After each step, check for leftovers the step started and stop them by their own
   identifiers: a Swank server it launched (`scripts/repl.sh stop`), a dev server or a built binary, and headless browsers (match
   the profile path, e.g. `pgrep -f "user-data-dir=<path>"`; the real Chromium process is
   `/usr/lib/chromium/chromium`, so a pattern starting with `chromium` misses it).
   Never stop processes you cannot tie to the step.

4. Notify the person: `scripts/notify.sh "Batch N reviewed" "<one-line result>" normal`.
   Then go to the next batch.

Whenever you stop to wait for the person (a batch failed after escalation, a review
could not fix it, a decision only they can make), first run
`scripts/notify.sh "Batch N needs you" "<what is blocked>" critical`. When the range
is done, run `scripts/notify.sh "Batches N-M done" "<passed/failed counts>" normal`.
Keep every message to batch numbers and a status: no code, paths or secrets, since a
phone push leaves the machine. Run each agent with `NOTIFY_QUIET=1` in its
environment, so only this workflow notifies.

Stop and report back if a batch still fails after escalation, the review can't fix it,
or any command errors (for example `agent.sh: Permission denied` means it lost its
executable bit: run it with `bash`). Never run `git push`. Never deploy.

End with a short report per batch: commits, what the reviewer found and fixed, the
gate results, and anything left open.
