# {{PROJECT_NAME}} — Batch Tracker (`spec/batches.md`)

Each batch is one task file in `spec/batches/` (`NN-<slug>.md`), done by one fresh agent session for the executor and another for the reviewer. `run-batches N [M]` drives them (`scripts/run-batches.sh`), and `plan-batch <feature>` adds new ones. New task files start from `spec/batches/TEMPLATE.md`.

**Rules**
- An agent reads `AGENTS.md` and its own task file, plus only the files the task's **Read only** list names. `scripts/poly map` shows every brick's public API.
- The executor fills the task's **Handoff** (at most 15 lines) and ticks `Executed` below; the reviewer starts from `scripts/review-pack.sh N`, fills **Review notes**, ticks `Reviewed` and tags `stable-batch-N`. The boxes live only in this table. The reviewer also brings `START-HERE.md` up to date.
- Size: at most about 800 changed lines per batch (lockfiles and test fixtures do not count); split anything bigger. Cost grows much faster than size.
- Start with the listed executor tier; `run-batches` retries once, then escalates one tier. The reviewer is always `higher-tier model`.
- The gate is one command, `scripts/gate.sh --release`, from a cold shell; CI re-runs it on every push.
- Batches never `git push` or deploy unless their task file says so.

**Tiers**: `lower-tier model` ($) mechanical work copying an existing pattern · `mid-tier model` ($$) ordinary TDD work · `higher-tier model` ($$$$) planning, risky cross-cutting work, every review.

## Tracker

| Batch | Task | Executor | Reviewer | Executed | Reviewed |
|---|---|---|---|---|---|
| 1 | [Workspace check & library pins](batches/01-workspace.md) | mid-tier model | higher-tier model | [ ] | [ ] |
