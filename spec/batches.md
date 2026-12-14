# {{PROJECT_NAME}} — Batches & Multi-Agent Prompts (`spec/batches.md`)

Work through the batches top to bottom, **one prompt per fresh agent session** (or let `/run-batches N [M]` drive them).

1. Copy the batch's **Execution Prompt** into the suggested **Executor Tier** (`lower-tier model`, `mid-tier model`, or `higher-tier model`).
2. The Executor runs strict **Live-nREPL TDD** (`scripts/nrepl.sh start` + `clj-nrepl-eval`), records the **Red evidence** (each new test's failing output before the code existed), passes the Clean-Room Pre-Commit Gate, ticks `- [x] Executed`, fills in the batch's **Review Prompt** notes, and commits `feat(batch-N): ...`.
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
- Never hardcode an nREPL port: `NREPL_PORT=$(scripts/nrepl.sh start)`, `scripts/nrepl.sh restart` whenever `deps.edn` changes, `scripts/nrepl.sh stop` before finishing.
- The gate is one command, `scripts/gate.sh --release`, run from a cold shell; CI re-runs it on every push.
- Reviewers tag each verified batch `stable-batch-N`, so `clojure -M:poly info` and plain `poly test` show what changed since the last reviewed state.
- Executors finish by committing. If an executor runs out of turns after ticking `Executed` but before committing, re-running the same prompt lets it verify and commit.
- Batches never `git push` or deploy unless their prompt says so.

---

## Batch Progress Tracker

| Batch | Scope | Executor Tier | Reviewer Tier | Executed | Reviewed |
|---|---|---|---|---|---|
| **1** | Workspace check, library pins, and the web-app base stub (or drop ClojureScript setup if unused) | 🟡 `mid-tier model` | 🔴 `higher-tier model` | `[ ]` | `[ ]` |

---

## Batch 1 — Workspace Check, Library Pins & Web-App Stub

- **Suggested Executor**: 🟡 `mid-tier model`
- **Suggested Reviewer**: 🔴 `higher-tier model`
- [ ] Executed
- [ ] Reviewed

### Batch 1 — Execution Prompt
```text
Read `AGENTS.md`, `spec/polylith-guide.md` and Section 2 of `spec/plan.md`.
Execute ONLY Batch 1 (no product bricks yet). The workspace skeleton (`workspace.edn`, `deps.edn`, `development/src/dev.clj` + its tests, `shadow-cljs.edn`, `package.json`, lint/format config, `scripts/gate.sh`) already exists and passes the gate: keep its structure, aliases and the `ifc` / dialect settings.

1. Run `scripts/gate.sh --release` from a cold shell and confirm it passes before you change anything (the first run downloads dependencies and can take several minutes).
2. JVM libraries: confirm every pin in `spec/plan.md` 2.2 resolves, without adding it anywhere yet: `clojure -Sdeps '{:deps {<lib> {:mvn/version "<v>"} ...}}' -P`. Each library is added to the `deps.edn` of the brick that uses it, by the batch that creates that brick (`spec/polylith-guide.md` Section 4). Fix any pin that does not resolve in `spec/plan.md` and say so in the notes.
3. ClojureScript: keep or delete it as `spec/plan.md` 2.3 says, and say which in the notes.
   - No browser code: delete `shadow-cljs.edn`, `package.json` and the `:cljs` alias.
   - Browser code: remove the "Delete this file…" comment at the top of `shadow-cljs.edn`, pin the npm packages in `package.json` and the ClojureScript libraries in the `:cljs` alias, run `npm install` and `npm ls` (no missing or invalid peers), then create the web-app base stub so every later gate compiles ClojureScript: `bases/web-app/deps.edn`, `{{TOP_NS}}.web-app.core` with an `init!` that requires the planned UI library's entry namespace and does nothing else yet, wired into `:dev` (`:local/root`) and `:test` (its test path). Red first: `bases/web-app/test/{{TOP_NS_PATH}}/web_app/core_test.cljs` asserting `init!` is a function; `npm run test:cljs` fails before `core.cljs` exists. Record the Red evidence. Then `npx shadow-cljs compile app` must have 0 warnings (it proves the npm/ClojureScript pins work together).
4. Run `scripts/gate.sh --release`; it imports library lint configs (including ClojureScript libraries') into `.clj-kondo/imports`: commit those. Commit `package-lock.json` too.
5. Update `spec/batches.md` (`[x] Executed` in the section and the tracker + `[Executor Notes]` in the Review Prompt, including the Red evidence), check `git status` has no ignored artifacts, and `git commit -m "feat(batch-1): pin libraries and web-app stub"`. Stop every process you started (nREPL, shadow-cljs). Do not push or deploy.
```

### Batch 1 — Review Prompt
```text
Read `AGENTS.md`, `spec/polylith-guide.md` and Section 2 of `spec/plan.md`.
You are the `higher-tier model` reviewing Batch 1 (workspace check, library pins & web-app stub).

[Executor Notes — Batch 1]
- Files: (created/modified)
- Red evidence: (per new test: name + key failing lines before the code existed)
- Tests: (summary)
- Gate: (`scripts/gate.sh --release` result, from a cold shell)
- Subtle areas: 

1. Check the Red evidence is present and matches the tests. Inspect `git show HEAD`. Verify every version matches `spec/plan.md` 2.2 exactly (no ranges, no `RELEASE`/`LATEST`, no snapshots; in `package.json` and the root `packages[""]` entry of `package-lock.json` npm versions are exact; ranges inside dependencies' own `peerDependencies` are normal; `package-lock.json` committed), that `workspace.edn` still has `ifc` and both dialects, no hardcoded nREPL port anywhere, `.gitignore` coverage, no vendor/model names in repo files, and that the ClojureScript setup was kept or removed as the plan says. With browser code: the stub's `init!` really loads the planned UI library and `npx shadow-cljs release app` has 0 warnings.
2. Start a fresh nREPL (`scripts/nrepl.sh restart`) and confirm `clj-nrepl-eval --discover-ports`, run from the repo directory, finds it.
3. Run `scripts/gate.sh --release`.
4. Fix any issues (TDD), tick `[x] Reviewed` (section and tracker), fill in the Reviewer Notes below this prompt, `git commit -m "review(batch-1): verify library pins and web-app stub"`, then `git tag stable-batch-1`. Stop every process you started. Do not push or deploy.
```

### Batch 1 — Reviewer Notes
- Verified: 
- Defects fixed: (each with its test name and Red evidence)
- Gate: 
- Open for the product owner: 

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

1. `<brick>` (TDD in the live nREPL): <functions + arities + behaviour>. Tests first: <edge cases that must be covered>; create the thin `ifc` over a stub `core` returning nil, run the tests, see each fail on its own assertion, record the Red evidence (mutation-check tests that go through a shared setup helper, AGENTS.md 3.2).
2. `<brick or base>` (TDD, Red evidence): <...>.
3. Docs: bring `spec/plan.md` Section(s) <x.y> in line with what was built; README if user-visible.
4. Real browser (if UI): <exact scenarios, sizes, languages> per `docs/browser-testing.md`; stop the browser afterwards.
5. Run `scripts/gate.sh --release` (the Clean-Room Pre-Commit Gate) from a cold shell.
6. Update `spec/batches.md` (`[x] Executed` in the section and tracker + `[Executor Notes]` with files, Red evidence for every new test, test summary, measurements, subtle areas) and `git commit -m "feat(batch-N): <summary>"`. Do not push or deploy.
```

### Batch N — Review Prompt
```text
Read `AGENTS.md`, `spec/polylith-guide.md` and Section(s) <x.y> of `spec/plan.md`.
You are the `higher-tier model` reviewing Batch N (<title>).

[Executor Notes — Batch N]
- Files: (created/modified)
- Red evidence: (per new test: name + key failing lines before the code existed)
- Tests: (summary)  Measurements: 
- Gate: (`scripts/gate.sh --release` result, from a cold shell)
- Subtle areas: 

1. Check the Red evidence: every new test in the diff has a recorded failure matching what it asserts; for a missing or implausible one, break or stash the code under test and confirm the test fails, and strengthen tests that cannot fail.
2. Inspect `git show HEAD`. Verify Polylith boundaries, invariants from AGENTS.md Section 4/6 that this batch touches, and that existing behaviour is unchanged where the plan says so.
3. Attack it in the live nREPL: <the risky edge cases>.
4. Real browser (if UI): <what must be re-checked>.
5. Run `scripts/gate.sh --release` from a cold shell.
6. Fix any bugs (TDD: failing test first), tick `[x] Reviewed` (section and tracker), fill in the Reviewer Notes below this prompt, `git commit -m "review(batch-N): <summary>"`, then `git tag stable-batch-N`. Do not push or deploy.
```

### Batch N — Reviewer Notes
- Verified: (what held, briefly)
- Defects fixed: (each with its test name and Red evidence)
- Gate: (`scripts/gate.sh --release` result)
- Open for the product owner: 
-->
