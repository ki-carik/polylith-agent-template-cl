# AGENTS.md — {{PROJECT_NAME}}

Read this entire file before writing or reviewing ANY code in this repository.

---

## 1. Mandatory Pre-Flight Checklist

Before touching any file in a session:
1. Read `AGENTS.md` (this file) and `spec/polylith-guide.md`.
2. Read the assigned batch specification in `spec/plan.md` and `spec/batches.md`.
3. Inspect the existing `workspace.edn`, `deps.edn`, and any referenced component `ifc` files, so you NEVER guess namespaces, arities, or library versions.
4. Stay strictly within your assigned batch scope. Do not implement future batches early or refactor unrelated bricks.

---

## 2. Polylith Architecture Invariants (NON-NEGOTIABLE)

1. **Top Namespace & Interface Name**:
   - `:top-namespace` is `"{{TOP_NS}}"`.
   - `:interface-ns` is `"ifc"` (NEVER `interface`: it is a reserved word in JavaScript, so a ClojureScript `…interface` namespace breaks).
   - `:dialects` in `workspace.edn` MUST be `["clj" "cljs"]` so `poly check` validates Clojure, ClojureScript and `.cljc` bricks.
2. **Strict Brick Boundaries**:
   - Every component exposes its public API exclusively through `{{TOP_NS}}.<component>.ifc` (`src/{{TOP_NS_PATH}}/<component>/ifc.clj`, `.cljc`, or `.cljs`).
   - `ifc` namespaces MUST be thin delegation layers (docstrings + explicit arglists calling internal `core`/helper namespaces). Business logic lives in internal namespaces (`{{TOP_NS}}.<component>.core`, …), NOT in `ifc`.
   - No component or base may EVER `:require` another component's internal namespace; always require `{{TOP_NS}}.<component>.ifc`.
   - Components may depend on other components' `ifc` namespaces, NEVER on bases. No circular dependencies.
   - Bases are thin entry points wiring transport/UI to component `ifc` functions.
   - External services (payments, email, third-party APIs) sit behind a component interface with a fake implementation selected by the `+default` profile, so every batch can be built and tested without credentials (`spec/polylith-guide.md` Section 7).
3. **Cross-Platform `.cljc` Discipline**:
   - Shared domain components MUST be `.cljc` and compile cleanly in both JVM Clojure and ClojureScript.
   - Never place unguarded JVM-only (`java.*`) or JS/DOM-only (`js/*`) interop in `.cljc` files; wrap platform-specific calls in `#?(:clj ... :cljs ...)`.

---

## 3. Live nREPL-Driven TDD Workflow (`clj-nrepl-eval`)

All Clojure and `.cljc` development MUST be performed interactively against a live nREPL using `clj-nrepl-eval` (`clojure-mcp-light`), following strict **Red -> Green -> Refactor** TDD.

### 3.1 Dynamic Port Discovery (NEVER Hardcode a Port!)
- **Hard Rule**: NEVER hardcode an nREPL port number in `deps.edn`, scripts, prompts, or commands.
- The `:nrepl` alias starts `nrepl.cmdline` without `--port`, binding a free port and writing `.nrepl-port` (which MUST stay gitignored).
- **Use `scripts/nrepl.sh`** for this workspace's nREPL. It starts `clojure -M:dev:test:nrepl` in the background (adding `:+default` when `deps.edn` defines profiles, `spec/polylith-guide.md` Section 7), waits for `.nrepl-port`, records the PID in `.nrepl-pid`, and stops only that process, never another project's REPL on the same machine:
  ```bash
  cd <repo>                                  # agent shells may reset the working directory
  NREPL_PORT=$(scripts/nrepl.sh start)       # reuses a running one; first start may download deps
  clj-nrepl-eval -p "$NREPL_PORT" '(+ 1 2)'
  scripts/nrepl.sh stop                      # before you finish the batch
  ```
  `clj-nrepl-eval --discover-ports` (run from the repo directory) lists the REPLs it can see, for a manual check.
- **Classpath Refresh Rule**: after editing `deps.edn` (a new `:local/root` brick or Maven dependency), an older nREPL JVM does NOT see the new paths. Verify with:
  ```bash
  clj-nrepl-eval -p "$NREPL_PORT" '(clojure.java.io/resource "{{TOP_NS_PATH}}/<brick>/ifc_test.cljc")'
  ```
  (check the test file: tests exist before the `ifc` does). If `nil`: `NREPL_PORT=$(scripts/nrepl.sh restart)`. Otherwise keep the same nREPL alive across all Red -> Green -> Refactor cycles of the batch.
- **Never stop processes by a generic pattern** (`pkill -f nrepl`, `pkill java`): other workspaces run REPLs too. Stop what you started by its PID.

### 3.2 Red -> Green -> Refactor Cycle
1. **Red (Write Failing Tests First)**:
   - Create/update `test/{{TOP_NS_PATH}}/<brick>/ifc_test.cljc` (or `.clj`) testing the public `{{TOP_NS}}.<brick>.ifc` contract, including edge cases and invalid inputs.
   - Evaluate in the live nREPL via heredoc (avoids shell escaping bugs):
     ```bash
     clj-nrepl-eval -p "$NREPL_PORT" <<'EOF'
     (require '[{{TOP_NS}}.<brick>.ifc-test] :reload-all)
     (clojure.test/run-tests '{{TOP_NS}}.<brick>.ifc-test)
     EOF
     ```
   - Confirm the new test fails for the expected reason before writing implementation code. For a new brick, first create the thin `ifc` over a stub `core` whose functions return `nil` (or a plausible wrong value where `nil` would make a shared test helper throw), so each test fails on its own assertion; "namespace not found" is one error for the whole file and is not per-test Red evidence.
   - Tests that run through a shared setup helper often error inside the helper, so their real assertions never fail visibly. For those, add a **mutation check** after Green: break the rule in `core` (e.g. reorder a validation, drop a limit), confirm the matching test fails, record that line, revert.
   - **Record the Red evidence**: for each new or changed test, keep the test name and the 1-3 key lines of its failing output (use `grep -a` when extracting it: test output with a NUL byte makes plain `grep` treat it as binary and print nothing) (the `FAIL in ...` / `ERROR in ...` line and the expected/actual or exception message). It goes into the batch's Executor Notes. A test that never failed proves nothing: if a new test passes on first run, say why (e.g. it pins existing behaviour) or make it stricter until it can fail.
   - `.cljs`-only code (browser engines) is tested with `npm run test:cljs` (shadow-cljs `:node-test`); run a single namespace with `node target/cljs-test/node-tests.js --test=<ns>`.
2. **Green (Minimal Implementation)**:
   - Implement the simplest pure logic that satisfies the tests.
   - Reload (`:reload-all`) and re-run until 0 failures, 0 errors.
   - If you hit unbalanced parentheses after an edit, run `clj-paren-repair <path-to-file>`.
3. **Refactor & Clean-Room Pre-Commit Gate**:
   - Keep functions small (~25-30 lines max), pure where possible, and well named.
   - Before committing ANY batch, run the gate from a cold shell so stale REPL vars cannot hide missing `:require`s or boundary leaks:
     ```bash
     scripts/gate.sh --release
     ```
     The first cold run downloads dependencies and can take several minutes; later runs take about 2. It runs, failing on the first error: `poly check`, `poly test :all :dev`, `clj-kondo` (with library configs imported), `cljfmt check`, and, once the workspace has ClojureScript, `shadow-cljs compile app` and `release app` with zero warnings allowed (advanced compilation catches missing `^js` hints) plus `npm run test:cljs`; `--release` also builds every project's uberjar. Formatting problems: `scripts/gate.sh --fix-format`. CI runs the same script on every push, so "gate passed" in your notes must be true. The gate fails on clj-kondo warnings and errors; fix the `info` findings it prints too.
4. **Real browser check for UI work**: unit tests miss layout, audio, WebGL and minification bugs. Follow `docs/browser-testing.md` (headless Chromium over CDP) at the phone sizes in Section 6, and stop every browser, dev server and nREPL you started when done.

---

## 4. Product, Safety & Security Invariants (NON-NEGOTIABLE)

Rules 1-4 apply to every project and always stay. Add the product's own rules from rule 5 on during planning; keep each one testable.

1. **Untrusted input parsing**: ALWAYS parse untrusted EDN with the `clojure.edn` reader (`read-string`, or `read` on a pushback reader), NEVER `clojure.core/read-string`. Cap the message size before parsing, accept exactly one form per message (trailing non-whitespace is invalid), reject tagged literals you did not ask for, and use fixed-precision `int?` (not `integer?`, which accepts JVM BigInts the browser cannot represent) for ids. When encoding EDN for the wire, bind every print var that changes output: `*print-length*` and `*print-level*` nil, `*print-namespace-maps*` false, `*print-readably*` true, `*print-meta*` false, and on the JVM `*print-dup*` false.
2. **Server-authoritative rules**: limits, permissions and paid features are enforced on the server; the client is never trusted.
3. **Secrets**: tokens and keys come from the environment (or a secret store), are compared in constant time, and never reach the browser, logs, error messages or git.
4. **Client IP**: rate limits and logs use the TCP peer address. Trust `X-Forwarded-For` only when an explicit setting says the app runs behind your own proxy, and then only the hop that proxy appended. Check the HTTP server's defaults (http-kit: set `:legacy-unsafe-remote-addr? false`).
5. **{{Project-specific invariant}}**: {{rule}}. If the product supports more than one language: every user-facing string resolves through one translation function with 100% key parity across languages.

---

## 5. Multi-Agent Batch Workflow (Plan -> Execute -> Review -> Commit)

Work is planned in `spec/plan.md` and cut into batches. `spec/batches.md` holds the rules and the **tracker** (one row per batch, with its `Executed` and `Reviewed` boxes). Each batch is one **task file**, `spec/batches/NN-<slug>.md`: Contract, Read only, Steps, Handoff, Review, Review notes. An agent reads this file and its one task file, never other batches' files.
**Naming rule**: never mention specific AI vendor or model names in repo files — refer ONLY to **`lower-tier model`**, **`mid-tier model`**, or **`higher-tier model`**. Tool-mandated paths and files (such as `.claude/`, `.gemini/` or `CLAUDE.md`) and commit trailers are exempt. The local mapping from tier to tool lives in the gitignored `scripts/agents.conf`.

| Tier | Cost | Best Used For |
|---|---|---|
| `lower-tier model` | $ | Boilerplate bricks copying an established pattern, dictionaries, mechanical wiring, lint/doc cleanups |
| `mid-tier model` | $$ | Default TDD executor for domain bricks, servers, UI & tests |
| `higher-tier model` | $$$$ | Planning (`spec/plan.md`), cross-cutting audits, and **reviewing + fixing** every completed batch |

### Workflows (any agent)
The planning and batch workflows live as plain instructions in `.agents/skills/<name>/SKILL.md`, readable by any agent:

| Workflow | Arguments | File |
|---|---|---|
| `prd-to-plan` | optional PRD path (default `prd.md`) | `.agents/skills/prd-to-plan/SKILL.md` |
| `plan-batch` | the feature or change, in plain words | `.agents/skills/plan-batch/SKILL.md` |
| `run-batches` | first batch number, optional last | `.agents/skills/run-batches/SKILL.md` |

When the user names one of these — as `/name args`, `$name args`, "run name ...", or in their own words ("turn prd.md into a plan", "run batches 3 to 5") — read that file and follow it, treating the words after the name as its arguments. Agents with native skill support may load the same files on their own; the instructions are identical either way.

### Step-by-Step Loop Per Batch
1. **Plan** (`higher-tier model`, or `plan-batch`): the contract goes into `spec/plan.md` marked `(Batch N)`; the task file quotes it, lists exactly what to read, and spells out the steps; add the tracker row; commit `docs(spec): plan batch N <summary>`.
2. **Execute** (the task's executor tier; `run-batches N` automates steps 2-3):
   - Read only what the task file lists. `scripts/poly map` prints every brick's public API without opening its files.
   - TDD with `scripts/check.sh` (Section 3), then the Clean-Room Pre-Commit Gate (`scripts/gate.sh --release`).
   - Fill the task file's **Handoff** (at most 15 lines: what was done, files, the Red evidence per new test, the gate result, gotchas for the reviewer), tick `Executed` in the tracker row, and edit only the `spec/plan.md` section the task names.
   - `git status` shows no build output (`target/`, `projects/*/bin/`, `.qlot/`, `*.fasl`, data files); commit `feat(batch-N): <concise summary>`.
3. **Review & Fix** (`higher-tier model`, in a fresh context):
   - `scripts/review-pack.sh N` writes `target/review/batch-N.md`: the task's Contract, Handoff and Review list, the diff since the commit before `feat(batch-N)` (lockfiles left out), the executor's gate summary, and Section 7. Start from that file; open other files only where the diff points.
   - Work through Section 7. Fix defects, missing edge-case tests and boundary leaks test-first (Red evidence for each).
   - Run the gate, fill the task's **Review notes**, tick `Reviewed` in the tracker row, commit `review(batch-N): <summary>`, and tag it `git tag stable-batch-N` (`stable-*` tags mark the last verified state).
4. Every process a step starts, the step stops: `scripts/repl.sh stop`, and any server or browser whose PID it wrote to `target/pids/<name>.pid`.
5. **Never** `git push`, deploy, or touch production from a batch unless the task file says so.

---

## 6. UI/UX Invariants (fill in if the project has a UI)

1. **Design tokens**: all colors, borders, shadows, radii and fonts come from `:root` CSS custom properties in `bases/api-server/resources/public/css/style.css` — no ad-hoc hex colors in views.
2. **Mobile budget**: target `{{360x800 – 390x844}}` portrait (also check 320 and 430 wide). Every interactive control has a `>= 44x44px` touch target; text inputs use `font-size >= 16px` so mobile Safari never auto-zooms.
3. **Labels never clip**: no text is cut off or overflows horizontally at any supported width or language. Prefer dropping decorations on narrow screens over shrinking labels.
4. **{{Project-specific UI rule}}**.

---

## 7. Review Checklist

`scripts/review-pack.sh` copies this section into every review pack.

1. **Scope**: the diff does what the task's Steps ask and nothing from a later batch.
2. **Red evidence**: every new test has a recorded failure that matches what it asserts. For a missing or implausible one, break the code under test (or `git stash` it) and confirm the test fails; strengthen tests that cannot fail.
3. **Contract**: names, lambda lists, return values, conditions and edge cases match the task's Contract exactly.
4. **Boundaries**: other bricks use only `<brick>.ifc` symbols (no `::`, no `.core` package); `ifc.lisp` holds only its `defpackage`; components never depend on bases; no dependency cycles.
5. **Portability**: no unguarded implementation packages (`sb-*`, `ext:`) in brick code; it passes on SBCL and ECL.
6. **Safety** (Section 4): untrusted input never reaches the Lisp reader; `*read-eval*` stays nil; secrets never reach logs, errors or git.
7. **Edge cases**: tests cover nil, empty, wrong type, limits, and every condition the contract signals.
8. **Macros**: the expected and real expansion are in the Handoff; tests show each argument is evaluated once and no user variable is captured.
9. **Hygiene**: no build output committed; no vendor or model names in repo files; every process the step started is stopped.
10. **Gate**: `scripts/gate.sh --release` passes from a cold shell.
