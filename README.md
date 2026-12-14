# Polylith + Agents Workflow Template

A starting kit for Clojure / ClojureScript **Polylith** projects built by AI coding agents in small, reviewed batches: a planner writes the spec, a cheaper model executes each batch with live-nREPL TDD, and a stronger model reviews and fixes it before the next batch starts.

## What is inside

| Path | What it is |
|---|---|
| `AGENTS.md` | Rules every agent reads first: Polylith invariants (`ifc`, both dialects, brick boundaries), live nREPL TDD with dynamic port discovery, the Clean-Room Pre-Commit Gate, the batch loop, and slots for your product/UI invariants. |
| `spec/polylith-guide.md` | Workspace layout, brick anatomy, `deps.edn` wiring, `poly` commands, common pitfalls. |
| `spec/plan.md` | Spec skeleton: product summary, workspace deps, one contract section per brick, bases/projects, UI, operations. |
| `spec/batches.md` | Batch tracker, tier guide, a complete Batch 1 (workspace scaffold), and a copyable template for every later batch. |
| `.claude/skills/prd-to-plan/` + `docs/prd-template.md` | `/prd-to-plan [prd.md]`: digest a PRD into a requirements-traced `spec/plan.md`, the `AGENTS.md` invariants and every batch with its executor and review prompts. On an existing plan it adds only the new or changed parts as new batches. |
| `.claude/commands/plan-batch.md` | `/plan-batch <feature>`: plan a change into `spec/plan.md` and add it as the next batch (prompts name real functions; commits `docs(spec): ...`). |
| `.claude/commands/run-batches.md` | `/run-batches N [M]`: run each batch's executor then reviewer, verify the commits and checkboxes, retry/escalate, clean up leftover processes. |
| `scripts/agent.sh` + `scripts/agents.conf.example` | Maps a tier (`lower-/mid-/higher-tier model`) to a headless agent CLI and model; `self` means "the session running `/run-batches` does it in a fresh subagent". |
| `scripts/init.sh` | Fills `{{PROJECT_NAME}}` / `{{TOP_NS}}` and lists the remaining placeholders. |
| `docs/browser-testing.md` + `scripts/browser/cdp.mjs` | Headless Chromium over CDP (no dependencies): phone viewports, trusted taps, layout/clipping checks, console errors, audio level in dBFS, and how to stop the browser reliably. |
| `build.clj` | `clojure -T:build uber` packages any `projects/<name>` into one runnable jar. |
| `extras/deploy-ec2/` | Optional: one small EC2 instance + Caddy HTTPS + SSM deploys, with the one-time AWS setup. |

## Start a new project

```bash
cp -r polylith-agent-template my-project && cd my-project
rm -rf .git && git init
scripts/init.sh my-project myns          # fills names, creates the gitignored scripts/agents.conf
$EDITOR scripts/agents.conf               # map tiers to your agent CLIs (or leave all = self)
git add -A && git commit -m "chore: start from polylith agent template"
```

Prerequisites: JDK 21+, Clojure CLI, `clj-kondo`, `clj-nrepl-eval` and `clj-paren-repair` (clojure-mcp-light), Node 22+ and Chromium for ClojureScript/UI work.

## The loop

1. **Plan**: copy `docs/prd-template.md` to `prd.md` and fill it in (plain words; numbered requirements help). Then, with your strongest model, run `/prd-to-plan`. It reads the PRD, asks only about decisions that change scope, cost or behaviour (and records the rest as assumptions), designs the bricks, pins library versions, writes `spec/plan.md` with a requirements-to-batch table, fills `AGENTS.md` Sections 4 and 6, writes every batch, and commits `docs(spec): ...`. You can also plan by hand from the skeletons.
2. **Run**: `/run-batches 1 5` executes and reviews batches 1-5 in order. Each executor works test-first against a live nREPL, passes the gate, ticks `Executed`, writes notes for the reviewer and commits `feat(batch-N)`. Each reviewer attacks the diff, fixes what it finds, ticks `Reviewed` and commits `review(batch-N)`.
3. **Change something later**: for one feature, `/plan-batch make the theme picker matter in play`; for a revised PRD, edit `prd.md` and run `/prd-to-plan` again (it only adds batches for what changed). Then `/run-batches N [M]`.

Batches never push or deploy; you do that after reading the reports.

## Lessons baked in

- **Reviews pay for themselves.** Reviewers regularly found real defects in green batches: a rate limit bypassable with one header, state changed in memory when the disk write failed, labels clipped at 360px, music too quiet for phone speakers.
- **Test in a real browser, on the release build, at 320-430px, in every language.** Unit tests did not catch any of the UI bugs above.
- **Name things exactly in prompts.** Prompts that list the files, functions and edge cases to read and test produced far better batches than prompts that describe intent.
- **Executors can run out of turns right before committing**: `/run-batches` detects a ticked box without a commit and re-runs once.
- **Leftover processes** (nREPLs, dev servers, headless browsers) pile up unless every step stops what it started, by PID or by a unique path, never by a pattern that can match its own shell.
- **Repo files never name AI vendors or models**: they say tiers; the mapping lives in the gitignored `scripts/agents.conf`.
