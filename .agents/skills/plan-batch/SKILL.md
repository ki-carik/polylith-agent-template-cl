---
name: plan-batch
description: Plan one feature or change into spec/plan.md and add it as the next batch (a task file in spec/batches/ plus a tracker row in spec/batches.md), then commit the spec. Use when the user asks to plan, spec or add a batch for a feature, fix or change.
---
Plan this change as the next batch: $ARGUMENTS
(If that shows a placeholder instead of real arguments, your agent does not fill them in: use the text the user wrote after the workflow name.)
If no change is given, ask the user what to plan.

You are the planner (`higher-tier model` role). Do not implement anything. Your task
file is the whole briefing for an executor with a fresh context: everything it needs
is in it or named in its **Read only** list, so it never scans the repository.

1. Read `AGENTS.md`, the tracker in `spec/batches.md`, `spec/batches/TEMPLATE.md`, and
   the `spec/plan.md` sections the change touches. Run `scripts/poly map` for the public
   API of every brick.
2. Read the actual code the change will touch: the packages, functions, lambda lists,
   CLOS classes, conditions and tests, so the task names real things and no executor
   has to guess. Note anything surprising (dead code, a feature that exists but is
   invisible, a constraint the change must respect).
3. If a decision is genuinely the product owner's (scope, wording, pricing, what to
   drop), ask before writing; otherwise pick the conventional option and state it.
4. Update `spec/plan.md`: the contract under the right section, marked `(Batch N)`,
   precise enough to test: exported symbols, lambda lists, return values, behaviour for
   nil/empty/wrong-type input, limits, conditions and their slots, user-facing strings
   in every supported language, and UI sizes if there is UI.
5. Write `spec/batches/NN-<slug>.md` from the template:
   - **Contract**: at most 80 lines quoted from the plan: `ifc` exports, lambda lists,
     CLOS classes, slots and generic functions, conditions, and 3-5 failing FiveAM
     assertions written out in full.
   - **Read only**: the exact files and definitions to open; nothing else.
   - **Steps**: numbered TDD steps per brick (stub `core` returning NIL, tests seen
     failing with `scripts/check.sh`, FAIL lines recorded), the edge cases tests must
     cover, macros with their expected expansion, docs to update, real-browser scenarios
     if there is UI, the gate (`scripts/gate.sh --release`), then Handoff, tick and the
     exact `feat(batch-N): ...` commit message, and "Do not push or deploy".
   - **Review**: the risky edge cases the reviewer must attack, each with its expected
     result as written in `spec/plan.md`.
   - Leave **Handoff** and **Review notes** as the template's empty lists.
   - **Size**: aim for at most about 800 changed lines (code and tests; lockfiles and
     test fixtures do not count), and split anything you expect to pass about 1,000, e.g.
     a server's API, then its UI, then the wiring. Every agent turn re-sends the whole
     context, so cost grows much faster than size: in one project, the four batches over
     1,500 lines used about half of all tokens. When the change is bigger, plan it as
     several consecutive batches (each its own task file and tracker row), each testable
     on its own.
6. Add the tracker row to `spec/batches.md`: number, link to the task file, executor
   tier, reviewer tier, `[ ]`, `[ ]`. Tiers: `lower-tier model` for mechanical work that
   copies an existing pattern, `mid-tier model` for ordinary TDD work, `higher-tier
   model` for risky cross-cutting work (security, money, concurrency, data migration,
   performance). The reviewer is always `higher-tier model`.
7. Check: write invisible characters as escapes (`U+00A0`), never raw; no vendor or
   model names in any repo file; the Contract matches `spec/plan.md` exactly.
8. Bring `START-HERE.md` up to date (`AGENTS.md` Section 5): the next step, what was
   decided, what waits for the person or is to be decided later.
9. Commit only the spec files and `START-HERE.md`: `git commit -m "docs(spec): plan batch N <summary>"`.
   Then tell the user the batch number and that `run-batches N` will execute it.
