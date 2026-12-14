# {{PROJECT_NAME}} — Batches & Multi-Agent Prompts (`spec/batches.md`)

Work through the batches top to bottom, **one prompt per fresh agent session** (or let `/run-batches N [M]` drive them).

1. Copy the batch's **Execution Prompt** into the suggested **Executor Tier** (`lower-tier model`, `mid-tier model`, or `higher-tier model`).
2. The Executor runs strict **Live-nREPL TDD** (`clj-nrepl-eval --discover-ports`), records the **Red evidence** (each new test's failing output before the code existed), passes the Clean-Room Pre-Commit Gate, ticks `- [x] Executed`, fills in the batch's **Review Prompt** notes, and commits `feat(batch-N): ...`.
3. Copy the batch's **Review Prompt** into a **`higher-tier model`**.
4. The Reviewer audits the diff against `AGENTS.md`, `spec/polylith-guide.md` and `spec/plan.md`, checks the Red evidence, probes edge cases in the live nREPL, fixes defects directly, ticks `- [x] Reviewed`, and commits `review(batch-N): ...`.

New batches are added with `/plan-batch <feature>` (plan first, then the batch, committed as `docs(spec): plan batch N ...`).

---

## Model Tier Guide

| Tier | Relative Cost | When to Use |
|---|---|---|
| 🟢 `lower-tier model` | $ | Mechanical wiring, dictionaries, and new bricks that copy an already-built pattern |
| 🟡 `mid-tier model` | $$ | Default TDD executor for domain logic, servers, UI views & tests |
| 🔴 `higher-tier model` | $$$$ | Planning, cross-cutting verification, and **reviewing + fixing** every completed batch |

**Cost & Quality Rules of Thumb**:
- Start with the listed Executor Tier; escalate one tier only if the cheaper tier fails twice.
- Keep sessions short: a fresh session per prompt, reading only `AGENTS.md`, `spec/polylith-guide.md` and the relevant sections of `spec/plan.md`.
- Never hardcode an nREPL port — always `clj-nrepl-eval --discover-ports` (and restart the nREPL whenever `deps.edn` changes).
- Executors finish by committing. If an executor runs out of turns after ticking `Executed` but before committing, re-running the same prompt lets it verify and commit.
- Batches never `git push` or deploy unless their prompt says so.

---

## Batch Progress Tracker

| Batch | Scope | Executor Tier | Reviewer Tier | Executed | Reviewed |
|---|---|---|---|---|---|
| **1** | Polylith workspace scaffold (`workspace.edn`, `deps.edn`, `build.clj`, `dev.clj`, `.gitignore`, optional shadow-cljs) | 🟡 `mid-tier model` | 🔴 `higher-tier model` | `[ ]` | `[ ]` |

---

## Batch 1 — Polylith Workspace & Live nREPL Scaffold

- **Suggested Executor**: 🟡 `mid-tier model`
- **Suggested Reviewer**: 🔴 `higher-tier model`
- [ ] Executed
- [ ] Reviewed

### Batch 1 — Execution Prompt
```text
Read `AGENTS.md`, `spec/polylith-guide.md` and Section 2 of `spec/plan.md`.
Execute ONLY Batch 1 (workspace scaffold, no product bricks yet):

1. Create `workspace.edn` exactly as `spec/polylith-guide.md` Section 2 shows (top namespace `{{TOP_NS}}`, `:interface-ns "ifc"`, `:dialects ["clj" "cljs"]`).
2. Create root `deps.edn` with the `:dev`, `:test`, `:nrepl` (no `--port`), `:poly` and `:build` aliases from `spec/plan.md` 2.2, using the pinned versions listed there. Keep the provided `build.clj`.
3. Create `development/src/dev.clj` with `start!`, `stop!`, `restart!` and `status` (no-ops until a base exists, documented as such) and `development/test/dev_test.clj` covering them.
4. If the plan uses ClojureScript: `package.json` and `shadow-cljs.edn` (`:deps {:aliases [:dev :cljs]}`, `:app` and `:test` builds, `test:cljs` script).
5. Complete `.gitignore` per `spec/plan.md` 2.4 (keep `scripts/agents.conf` ignored).
6. Start `clojure -M:dev:test:nrepl` in the background, discover the port with `clj-nrepl-eval --discover-ports`, and prove the loop works: a failing then passing test in `dev_test.clj` (Red -> Green), keeping the failing output as Red evidence.
7. Run the Clean-Room Pre-Commit Gate (`clojure -M:poly check`, `clojure -M:poly test :all :dev`, `clj-kondo --lint components bases development`, plus `npx shadow-cljs compile app` and `npm run test:cljs` when ClojureScript is set up).
8. Update `spec/batches.md` (`[x] Executed` in the section and the tracker + `[Executor Notes]` in the Review Prompt, including the Red evidence), check `git status` has no ignored artifacts, and `git commit -m "feat(batch-1): polylith workspace scaffold"`. Stop the nREPL you started.
```

### Batch 1 — Review Prompt
```text
Read `AGENTS.md`, `spec/polylith-guide.md` and Section 2 of `spec/plan.md`.
You are the `higher-tier model` reviewing Batch 1 (workspace scaffold).

[Executor Notes — Batch 1]
- Files: (created/modified)
- Red evidence: (per new test: name + key failing lines before the code existed)
- Tests: (summary)
- Subtle areas: 

1. Check the Red evidence is present and matches the tests. Inspect `git show HEAD`. Verify `workspace.edn` (`ifc`, both dialects), alias contents, pinned versions, no hardcoded nREPL port anywhere, `.gitignore` coverage, no vendor/model names in repo files.
2. Start a fresh nREPL from a cold shell and confirm `clj-nrepl-eval --discover-ports` finds it; confirm `clojure -T:build uber` resolves (even if there is no project yet, it must fail with a clear message rather than a stack trace).
3. Run the Clean-Room Pre-Commit Gate.
4. Fix any issues (TDD), tick `[x] Reviewed` (section and tracker), add Reviewer Notes, and `git commit -m "review(batch-1): verify workspace scaffold"`.
```

<!--
=====================================================================
TEMPLATE FOR EVERY LATER BATCH (copy below the last batch, replace N,
add a tracker row, and point at the spec/plan.md sections it builds)
=====================================================================

---

## Batch N — <Title>

- **Suggested Executor**: 🟡 `mid-tier model`
- **Suggested Reviewer**: 🔴 `higher-tier model`
- [ ] Executed
- [ ] Reviewed

<One short paragraph: why this batch exists and any dependency on earlier batches.>

### Batch N — Execution Prompt
```text
Read `AGENTS.md`, `spec/polylith-guide.md`, Section(s) <x.y> of `spec/plan.md`, and <the exact existing files/functions to read first>.
Execute ONLY Batch N (<decisions already made with the product owner>):

1. `<brick>` (TDD in the live nREPL): <functions + arities + behaviour>. Tests first: <edge cases that must be covered>; run them, see them fail, record the Red evidence.
2. `<brick or base>` (TDD, Red evidence): <...>.
3. Docs: bring `spec/plan.md` Section(s) <x.y> in line with what was built; README if user-visible.
4. Real browser (if UI): <exact scenarios, sizes, languages> per `docs/browser-testing.md`; stop the browser afterwards.
5. Run the Clean-Room Pre-Commit Gate (`clojure -M:poly check`, `clojure -M:poly test :all :dev`, `clj-kondo --lint components bases development`, + shadow-cljs compile/release and `npm run test:cljs` when ClojureScript is involved).
6. Update `spec/batches.md` (`[x] Executed` in the section and tracker + `[Executor Notes]` with files, Red evidence for every new test, test summary, measurements, subtle areas) and `git commit -m "feat(batch-N): <summary>"`. Do not push or deploy.
```

### Batch N — Review Prompt
```text
Read `AGENTS.md` and Section(s) <x.y> of `spec/plan.md`.
You are the `higher-tier model` reviewing Batch N (<title>).

[Executor Notes — Batch N]
- Files: (created/modified)
- Red evidence: (per new test: name + key failing lines before the code existed)
- Tests: (summary)  Measurements: 
- Subtle areas: 

1. Check the Red evidence: every new test in the diff has a recorded failure matching what it asserts; for a missing or implausible one, break or stash the code under test and confirm the test fails, and strengthen tests that cannot fail.
2. Inspect `git show HEAD`. Verify Polylith boundaries, invariants from AGENTS.md Section 4/6 that this batch touches, and that existing behaviour is unchanged where the plan says so.
3. Attack it in the live nREPL: <the risky edge cases>.
4. Real browser (if UI): <what must be re-checked>.
5. Run the Clean-Room Pre-Commit Gate.
6. Fix any bugs (TDD: failing test first), tick `[x] Reviewed` (section and tracker), add Reviewer Notes, and `git commit -m "review(batch-N): <summary>"`. Do not push or deploy.
```
-->
