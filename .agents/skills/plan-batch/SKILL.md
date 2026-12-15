---
name: plan-batch
description: Plan one feature or change into spec/plan.md and add it as the next batch (tracker row, execution prompt, review prompt) in spec/batches.md, then commit the spec. Use when the user asks to plan, spec or add a batch for a feature, fix or change.
---
Plan this change as the next batch: $ARGUMENTS
(If that shows a placeholder instead of real arguments, your agent does not fill them in: use the text the user wrote after the workflow name.)
If no change is given, ask the user what to plan.

You are the planner (`higher-tier model` role). Do not implement anything.

1. Read `AGENTS.md`, `spec/polylith-guide.md`, the `spec/plan.md` sections the change
   touches, and the `spec/batches.md` header, tracker table and last batch.
2. Read the actual code the change will touch: find the exact namespaces, functions,
   arities, i18n keys, CSS rules and tests, so the prompts name real things and no
   executor has to guess. Note anything surprising (dead code, a feature that exists but
   is invisible, a constraint the change must respect).
3. If a decision is genuinely the product owner's (scope, wording, pricing, what to drop),
   ask before writing; otherwise pick the conventional option and state it in the batch.
4. Update `spec/plan.md`: add the contract under the right section, marked `(Batch N)`,
   precise enough to test (function names and arities, return shapes, fallbacks for
   nil/unknown input, exact user-facing strings in every supported language, limits,
   UI sizes and the phone widths it must fit).
5. Update `spec/batches.md`, copying the batch template at the bottom of the file:
   - a tracker row (scope, executor tier, reviewer tier, `[ ]` `[ ]`),
   - `## Batch N — <title>` with Suggested Executor/Reviewer, `[ ] Executed`, `[ ] Reviewed`,
     and one paragraph on why the batch exists and what it depends on,
   - an **Execution Prompt**: what to read first (files and functions), numbered TDD steps
     per brick with the edge cases tests must cover (tests first, run and seen failing, Red
     evidence recorded), docs to update, real-browser
     scenarios if there is UI, the Clean-Room Pre-Commit Gate (`scripts/gate.sh --release`), then tick + Executor Notes
     (files, Red evidence per new test, test summary) + the exact `feat(batch-N): ...` commit message, "Do not push or deploy",
   - a **Review Prompt** with an `[Executor Notes — Batch N]` placeholder (including Red
     evidence), a check that every new test has plausible Red evidence, what to verify in
     `git show HEAD`, the risky edge cases to attack in the live nREPL, browser re-checks,
     the gate, the exact `review(batch-N): ...` commit message and `git tag stable-batch-N`.
   Pick tiers by the Model Tier Guide: mechanical work `lower-tier model`, ordinary TDD
   work `mid-tier model`, risky cross-cutting work (security, money, data migration,
   performance) `higher-tier model`. Reviewer is always `higher-tier model`.
6. Every edge case the Review Prompt attacks has its expected result in `spec/plan.md`; write invisible characters as escapes (`U+00A0`), never raw. Keep vendor and model names out of every repo file.
7. Commit only the two spec files: `git commit -m "docs(spec): plan batch N <summary>"`.
   Then tell the user the batch number and that the run-batches workflow for batch N will execute it.
