# AGENTS.md — {{PROJECT_NAME}}

Read this entire file before writing or reviewing ANY code in this repository.

---

## 1. Before You Start

In a batch (executor or reviewer):
1. Read your task file (`spec/batches/NN-<slug>.md`; a reviewer starts from its review pack) and only the files its **Read only** list names. The task quotes its contract, so open `spec/plan.md` or `spec/polylith-guide.md` only where the task lists them.
2. Look things up instead of reading bricks: `scripts/poly map [brick]` prints public APIs with lambda lists and docstrings, `scripts/poly info` the dependency graph. NEVER guess a system name, package, lambda list or library version: look it up (`workspace.sexp`, `qlfile`, the `.asd`).
3. Do not read library sources (`.qlot/`) or the web unless the task says so. If something you need is missing from the task, say so in the Handoff.
4. Stay strictly within your batch's scope. Do not implement future batches early or refactor unrelated bricks.

When the person starts, comes back or asks what is next: read `START-HERE.md` first and answer as Section 5 says ("Where the work stands"). Agents in a batch do not need it; the reviewer updates it at the end.

Planning (`prd-to-plan`, `plan-batch`) reads `spec/plan.md` and the guide as its workflow file says. Outside batches, `spec/polylith-guide.md` is the reference for how bricks are built.

---

## 2. Polylith Architecture Invariants (NON-NEGOTIABLE)

1. **Top package, interface and Lisps**:
   - `:top-package` in `workspace.sexp` is `"{{top_ns}}"`; `:interface` is `"ifc"`.
   - `:lisps` in `workspace.sexp` lists the Lisps (`("sbcl" "ecl")`, `("sbcl")` or `("ecl")`, chosen by `scripts/init.sh`): every brick must compile and pass its tests on each of them (`.lisp-versions` pins the versions). `scripts/lisps.sh` prints them.
   - System names are lowercase and carry the top package: `{{top_ns}}.<brick>` (Quicklisp lowercases names). Packages: `{{top_ns}}.<brick>.core`, `{{top_ns}}.<brick>.ifc`, `{{top_ns}}.<brick>.ifc-test`.
2. **Strict Brick Boundaries**:
   - Every component exposes its public API exclusively through `{{top_ns}}.<component>.ifc` (`src/ifc.lisp`).
   - `src/ifc.lisp` is ONLY a `defpackage` that imports public symbols from `{{top_ns}}.<component>.core` and re-exports them; no wrapper functions, no business logic. CLOS classes and generic functions work across bricks because callers and implementations use the same symbols.
   - No component or base may EVER use another component's internal `{{top_ns}}.<component>.core` package; use only `{{top_ns}}.<component>.ifc` (no `::` access).
   - Components may depend on other components' `ifc` packages, NEVER on bases. No circular dependencies.
   - A brick's `.asd` lists every component whose `ifc` its code uses (what only its tests use goes in the test system), and `development/` loads every brick except live providers.
   - Bases are thin entry points wiring transport/UI to component `ifc` functions. Bases have no `ifc` package: nothing depends on a base.
   - External services (payments, email, third-party APIs) are three components: `<svc>` (the protocol: generic functions, conditions, `*provider*`), `<svc>-fake` and `<svc>-live` (each a provider class with its methods). Callers depend only on `<svc>`; `development/` loads the fake, deployable projects the live one, never both (`scripts/poly check` reports it). So every batch builds and tests without credentials (`spec/polylith-guide.md` Section 7).
3. **Portability**:
   - Brick code runs on every Lisp in `:lisps`.
   - Implementation packages (`sb-*`, `ext:`) only behind `#+sbcl`/`#+ecl` or in a portable library.
   - When ECL is in `:lisps`: ECL does not report undefined functions at compile time; SBCL does. `scripts/check.sh` checks every Lisp in `:lisps`, so its ECL run must pass too.

---

## 3. Red -> Green -> Refactor with `scripts/check.sh`

All Common Lisp development MUST be test-first against a fresh Lisp image using `scripts/check.sh` (no REPL state, no ports). Agents do not need `scripts/repl.sh`; Swank is for people working from an editor.

### 3.1 The Loop
1. **Red (Write Failing Tests First)**:
   - Create/update `test/ifc-test.lisp` testing the public `{{top_ns}}.<brick>.ifc` contract, including edge cases and invalid inputs.
   - Run:
     ```bash
     scripts/check.sh {{top_ns}}.<brick>             # every Lisp in :lisps
     scripts/check.sh {{top_ns}}.<brick> --lisp ecl  # one Lisp (sbcl or ecl)
     ```
     For each Lisp, it loads the system's dependencies quietly, compiles the system and `<system>/test` from source with every warning and style-warning as a failure, and runs the FiveAM suite `:{{top_ns}}.<brick>`. It prints one line per failure (at most 30), a warning with its file, and a summary line naming the Lisp; the full log is `target/check/<lisp>/<system>.log`.
   - Confirm the new test fails for the expected reason before writing implementation code. For a new brick, first create the `.asd`, thin `ifc.lisp`, and a stub `core.lisp` whose functions return NIL (or a plausible wrong value where NIL would make a shared test helper throw), so each test fails on its own assertion; "system not found" or a compile error is one error for the whole file and is not per-test Red evidence.
   - Tests that run through a shared setup helper often error inside the helper, so their real assertions never fail visibly. For those, add a mutation check after Green: break the rule in `core.lisp`, confirm the matching test fails, record that line, revert.
   - **Record the Red evidence**: for each new or changed test, keep the test name and the 1-3 key lines of its failing output (`FAIL ...` lines printed by `check.sh`; use `grep -a` when extracting them). It goes into the task file's Handoff. A test that never failed proves nothing: if a new test passes on first run, say why (e.g. it pins existing behaviour) or make it stricter until it can fail.
2. **Green (Minimal Implementation)**:
   - Implement the simplest pure logic that satisfies the tests.
   - Re-run `scripts/check.sh <system>` until it reports `ok` with 0 failures and 0 errors on every Lisp.
   - If you hit unbalanced parentheses after an edit, fix them before re-running.
3. **Refactor & Clean-Room Pre-Commit Gate**:
   - Keep functions small (~25-30 lines max), pure where possible, and well named.
   - Before committing ANY batch, run the gate from a cold shell so stale state cannot hide missing dependencies or boundary leaks:
     ```bash
     scripts/gate.sh --release
     ```
     The first cold run may install/find libraries and take a while; later runs are faster. It runs, failing on the first error: the `.lisp-versions` check, `scripts/poly check`, `scripts/check.sh ws.poly` and `scripts/poly test :all` on each Lisp in `:lisps`, the `clfmt` format check (when on PATH; skipped with a warning when absent; `scripts/gate.sh --fix-format` reformats, and fails when clfmt is absent), `node --check` on `bases/*/static/**/*.js` when present, and with `--release` builds every project's binary (`asdf:make`; with SBCL when it is in `:lisps`, else with ECL). Logs are in `target/gate/`, one line per step in `target/gate/summary.txt`. CI runs the same script on every push, so "gate passed" in your notes must be true.
4. **Real browser check for UI work**: only when the project has a web base. Web code is plain JS/HTML/CSS in `bases/<web>/static/` with no build step. Follow `docs/browser-testing.md`: `scripts/serve.sh` runs the app, `node scripts/browser/look.mjs <address>...` checks whole pages at the phone sizes in Section 6 and must exit 0, and `cdp.mjs` is the driver for what it does not check; and stop every browser and server you started when done.

---

## 4. Product, Safety & Security Invariants (NON-NEGOTIABLE)

Rules 1-4 apply to every project and always stay. Add the product's own rules from rule 5 on during planning; keep each one testable.

1. **Untrusted input parsing**: ALWAYS size-cap untrusted input before parsing it, and parse it as JSON (e.g. with `jzon`), NEVER with the Lisp reader. `*read-eval*` stays nil everywhere. Validate types at the edge with `check-type`/conditions and return the plan's errors; never let raw reader or library errors reach users.
   - **Outside addresses**: when the server opens an address that a user or another server chose (a link preview, a feed, a webhook), one component does it for all. It allows only `https` with a valid certificate; looks the host up, refuses it unless EVERY address is public, and connects to the address it checked; follows at most 3 redirects itself, each checked the same way; caps the size and the time of the whole fetch; and sends no cookies or keys. NEVER hand such an address to an HTTP library. `extras/fetch/` is a tested component for it.
2. **Server-authoritative rules**: limits, permissions and paid features are enforced on the server; the client is never trusted.
3. **Secrets**: tokens and keys come from the environment (or a secret store; `extras/settings/` reads and hides them), are compared with `ironclad:constant-time-equal`, and never reach the browser, logs, error messages or git.
4. **Client IP**: rate limits and logs use the HTTP server's TCP peer address. Trust `X-Forwarded-For` only when an explicit setting says the app runs behind your own proxy, and then only the hop that proxy appended.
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
   - Run the gate, fill the task's **Review notes**, tick `Reviewed` in the tracker row, bring `START-HERE.md` (below) and `spec/found.md` up to date, commit `review(batch-N): <summary>`, and tag it `git tag stable-batch-N` (`stable-*` tags mark the last verified state).
4. Every process a step starts, the step stops: `scripts/repl.sh stop`, and any server or browser whose PID it wrote to `target/pids/<name>.pid`.
5. **Never** `git push`, deploy, or touch production from a batch unless the task file says so.

### Where the work stands: `START-HERE.md`
One page (at most 700 words; the gate warns above that) in plain words, for the person and for the next session. Its parts, in this order: **What this is**, **Where we are**, **What you can try now** (the command or address, and what one should see), **Next step** (one), **Waiting for you**, **Decided**, **To decide later** (a table: what, when it comes up), **Where things are**.

- **Reading it**: compare it with `git log --oneline -5` and the tracker, then tell the person in a few sentences where we are and the one next step. Raise each row of "To decide later" whose moment has come, without being asked: one question at a time, with your recommendation.
- **Who updates it**: the planner, in the planning commit; the reviewer, in the review commit; any other session that decides or finishes something, before it ends. An executor does not: what it finds goes into the Handoff.
- **What is true now**: rewrite, do not add. Remove what is done, answered or decided otherwise; git keeps the history. Do not list the batches one by one: the tracker does.
- **Nothing that goes stale unseen**: write how to see a thing, not a copy of it: "push the commits (`git status` says how many)", not "push eleven commits".
- **Decided**: one line each, with the reason, for what the person decided and somebody could undo by mistake. Details belong in `spec/plan.md`.
- **Faults in libraries, tools or the template**: a row in `spec/found.md`.

If the project has no `START-HERE.md`, write one with these parts.

---

## 6. UI/UX Invariants (if any)

Web is optional. Section 6 and `docs/browser-testing.md` apply only when the project has a web base: plain JS/HTML/CSS in `bases/<web>/static/`, no build step.

1. **Design tokens**: all colors, borders, shadows, radii and fonts come from `:root` CSS custom properties in `bases/<web>/static/css/style.css` — no ad-hoc hex colors in views.
2. **Mobile budget**: target `{{360x800 – 390x844}}` portrait (also check 320 and 430 wide). Every interactive control has a `>= 44x44px` touch target; text inputs use `font-size >= 16px` so mobile Safari never auto-zooms.
3. **Labels never clip**: no text is cut off or overflows horizontally at any supported width or language. Prefer dropping decorations on narrow screens over shrinking labels.
4. **{{Project-specific UI rule}}**.

---

## 7. Review Checklist

`scripts/review-pack.sh` copies this section into every review pack.

1. **Scope**: the diff does what the task's Steps ask and nothing from a later batch.
2. **Red evidence**: every new test has a recorded failure that matches what it asserts. For a missing or implausible one, break the code under test (or `git stash` it) and confirm the test fails; strengthen tests that cannot fail.
3. **Contract**: names, lambda lists, return values, conditions and edge cases match the task's Contract exactly.
4. **Boundaries**: other bricks use only `<brick>.ifc` symbols (no `::`, no `.core` package); `ifc.lisp` holds only its `defpackage`; components never depend on bases; no dependency cycles; each `.asd` lists the bricks its code uses.
5. **Portability**: no unguarded implementation packages (`sb-*`, `ext:`) in brick code; it passes on every Lisp in `:lisps`.
6. **Safety** (Section 4): untrusted input never reaches the Lisp reader; `*read-eval*` stays nil; secrets never reach logs, errors or git; an address that someone else chose is opened only by the component for it, with tests for private addresses, redirects and limits.
7. **Edge cases**: tests cover nil, empty, wrong type, limits, and every condition the contract signals.
8. **Macros**: the expected and real expansion are in the Handoff; tests show each argument is evaluated once and no user variable is captured.
9. **Hygiene**: no build output committed; no vendor or model names in repo files; every process the step started is stopped; `START-HERE.md` says what is true after this batch.
10. **Gate**: `scripts/gate.sh --release` passes from a cold shell.
