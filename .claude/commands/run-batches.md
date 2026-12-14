---
description: Run batches from spec/batches.md with the executor and reviewer each batch suggests.
argument-hint: <from> [to]   e.g. 16  or  16 18
allowed-tools: Read, Agent, Bash(git:*), Bash(scripts/agent.sh:*), Bash(bash scripts/agent.sh:*)
---
Run batches $1 to $2 from `spec/batches.md`, one at a time, in order.
If no second number is given, run only batch $1.

For each batch N, read its **Suggested Executor** and **Suggested Reviewer** tier
(for example `mid-tier model`) and run `bash scripts/agent.sh "<tier>" "<instruction>"`
from the repo root, in the background, and wait for it to finish (these runs take
minutes to an hour). The script picks the agent and model for that tier from
`scripts/agents.conf`. If it prints `self` (exit code 3), do the step yourself in a
fresh subagent instead: give it the same instruction plus the repo path, tell it to
follow `AGENTS.md`, to commit with the exact message the prompt names, not to stage
untracked files that are not part of the batch, never to push or deploy, and to stop
every process it started.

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
   identifiers: an nREPL it launched (`scripts/nrepl.sh stop`), a dev or jar server, and headless browsers (match
   the profile path, e.g. `pgrep -f "user-data-dir=<path>"`; the real Chromium process is
   `/usr/lib/chromium/chromium`, so a pattern starting with `chromium` misses it).
   Never stop processes you cannot tie to the step.

4. Go to the next batch.

Stop and report back if a batch still fails after escalation, the review can't fix it,
or any command errors (for example `agent.sh: Permission denied` means it lost its
executable bit: run it with `bash`). Never run `git push`. Never deploy.

End with a short report per batch: commits, what the reviewer found and fixed, the
gate results, and anything left open.
