---
name: prd-to-plan
description: Digest a PRD (prd.md or a given path) into this workspace's spec/plan.md, AGENTS.md invariants, and a full set of batch task files with a tracker in spec/batches.md, ready for the run-batches workflow. Use when the user asks to turn a PRD, product brief or requirements doc into a plan, architecture, batches or work breakdown.
---
Turn the product requirements document into a buildable plan and a sequence of batches.
You are the planner (`higher-tier model` role). Do not write product code.

PRD path: $ARGUMENTS (If that shows a placeholder instead of real arguments, your agent does not fill them in: use the text the user wrote after the workflow name.)
If no path is given, use the first that exists: `prd.md`, `PRD.md`, `docs/prd.md`.
If there is no PRD, stop and point the user at `docs/prd-template.md`.

## 1. Read everything first

- The whole PRD, plus any files it links to inside the repo.
- `AGENTS.md`, `spec/polylith-guide.md`, `spec/plan.md`, `spec/batches.md`, `spec/batches/01-workspace.md` and `spec/batches/TEMPLATE.md`.
- The current workspace: `workspace.sexp`, `qlfile`, and `scripts/poly map` for the bricks that exist.

Decide the mode:
- **Greenfield** (spec files still hold `{{...}}` placeholders, only the `hello` example bricks): write the full plan and all batches.
- **Existing plan** (spec already filled in): do NOT rewrite it. Diff the PRD against `spec/plan.md`, list what is new or changed, confirm that list with the user, then add each change as new batches the way the plan-batch workflow (`.agents/skills/plan-batch/SKILL.md`) does. Skip to step 7.

## 2. Extract the requirements

Build a numbered list in your working notes, one testable statement each:
IDs: `R` functional, `N` non-functional (keep the PRD's own IDs if it has them), `S` security/safety defaults you add (step 4), `A` assumptions (step 3). All of them appear in the traceability table in `spec/plan.md` Section 0.

- `R1..Rn` functional requirements (user stories, flows, rules, limits, roles, states, error cases),
- `N1..Nn` non-functional ones (platforms, screen sizes if there is UI, languages, performance and scale, availability, security, privacy, audience such as children, accessibility, compliance, budget and hosting),
- integrations and data (what is stored, how long, who may see it), monetization, explicit non-goals.

## 3. Resolve gaps before designing

List ambiguities, contradictions and missing decisions. Ask the user (one batch of questions, at most about 4, each with a recommended option) only about decisions that change scope, architecture, cost, legal exposure or user-visible behaviour. For everything else choose the conventional option yourself and record it as an **Assumption** (`A1..An`) in the plan. Do not continue past a contradiction in the PRD without the user's answer. If no one can answer (an unattended run), take the option you would have recommended, record it as an Assumption marked `(unconfirmed)`, and list it under "would have asked" in your report.

## 4. Design the Polylith architecture

- **Components** by responsibility, not by layer: one ASDF system each (`components/<c>/{{top_ns}}.<c>.asd`), code in `core`, public API as the symbols `ifc.lisp` re-exports. Keep domain logic pure and portable (every Lisp in `:lisps`); IO, persistence and implementation-specific code sit in their own components behind an `ifc`.
- **Bases** stay thin: CLI, HTTP server, worker. **Projects**: one per deployable binary.
- **Web is optional.** Plan a web base only when the PRD has a browser UI; it serves plain JS, HTML and CSS from `bases/<web>/static/`, with no build step. Start from the tested base in `extras/web/` (also for an HTTP API without pages) unless the PRD needs what its `README.md` says it does not do. The batch that adds it also fills in `scripts/serve.sh`, and sets the languages in `scripts/browser/look.mjs` (`langs` in `options`).
- The dependency graph must be acyclic: components depend only on other components' `ifc` packages, never on bases. Draw it.
- **Contracts**: exported symbols, lambda lists, CLOS classes and generic functions, and conditions with their slots. Validate at the edges with `check-type` and your own conditions.
- **Libraries**: few and boring. Do not guess names or versions: check the Quicklisp project exists (`qlot add <name>` in a scratch copy, or the dist's `releases.txt`) and that it loads on ECL as well as SBCL. Pin them in the plan; Batch 1 adds them to `qlfile`.
- **External services** (payments, email, third-party APIs): three components, as in `spec/polylith-guide.md` Section 7: `<svc>` (the protocol: generic functions, conditions, `*provider*`), `<svc>-fake` and `<svc>-live`. Callers depend only on `<svc>`; the development project loads the fake, deployable projects the live one.
- **Security and safety by default**, whatever the PRD forgets: untrusted input is size-capped and parsed as JSON (never with the Lisp reader; `*read-eval*` nil everywhere), server-authoritative rules, addresses that others chose opened only as `AGENTS.md` Section 4 says (plan `extras/fetch` as a component when the server opens any), secrets from the environment compared in constant time, rate limits on anything guessable, no secrets or other users' data in responses or logs.

## 5. Write the spec

`spec/plan.md` (replace the skeleton, keep its section structure):
- **0. Requirements Traceability** table at the top: `R/N id | requirement (short) | brick(s) | batch`.
- **1. Product Summary** from the PRD, plus non-goals, constraints and the **Assumptions** list.
- **2. Workspace**: libraries (Quicklisp project and system names; each must load on every Lisp in `:lisps`, which `scripts/init.sh` set: change it only if the PRD needs another), Lisp versions, `.gitignore` additions.
- **3. Component Contracts**: one subsection per component with its `ifc` exports, lambda lists, argument and return shapes, edge cases (nil, empty, invalid, limits) and conditions, precise enough that a test can be written from the text alone.
- **4. Bases & Projects**: commands, routes and messages (with exact payload shapes), wiring, configuration as environment variables with defaults (one table, in the component `extras/settings/`). Data that must be there after a restart: SQLite with `extras/storage/`, unless its `README.md` says that another database fits better; plan each store as its `notes` example, and its tables as steps.
- **5. UI** (if any): design tokens, target screen sizes (check 320-430 px wide for phones), every user-facing string in every supported language, ASCII wireframes per screen.
- **6. Operations**: hosting, data that must survive restarts, backups, cost.

`AGENTS.md`: fill Section 4 (product, safety and security invariants) and Section 6 (UI invariants, or delete it when there is no UI) with short, testable NON-NEGOTIABLE rules from the PRD and your security defaults. Remove placeholder lines you do not use.

`START-HERE.md` (parts and rules: `AGENTS.md` Section 5): what the product is, that it is planned and not built, the first batch as the next step, what you wait for from the person (keys, accounts, an answer marked `(unconfirmed)`), the decisions made while planning, and under "To decide later" every open question with the batch or milestone at which it comes up.

## 6. Cut the batches

The workspace skeleton already exists and passes `scripts/gate.sh`. Keep Batch 1 (`spec/batches/01-workspace.md`: workspace check & library pins), filling in the chosen libraries. Then order by dependency:
1. shared domain components (small, pure, quick wins),
2. state and persistence components,
3. bases and the deployable projects (with an end-to-end smoke test in `development/`),
4. the web base and its pages, screen by screen, if there is UI,
5. integrations, each in its own batch: first the protocol component plus its fake, buildable now; the live component in a later batch gated on the owner having credentials,
6. a final batch: end-to-end verification (real browsers at the target sizes if there is UI), README, a release build, removing the `hello` example bricks, and deployment: set up `extras/deploy-ec2` (fill `{{SERVER_PROJECT}}`, `{{AWS_REGION}}`, `{{DOMAIN}}`; the server listens on `$PORT` and its entry point blocks while it runs) and list every environment variable in `spec/plan.md` 4, or delete `extras/deploy-ec2` when the plan hosts elsewhere.

Each batch is a task file `spec/batches/NN-<slug>.md` written from `TEMPLATE.md`, plus a tracker row in `spec/batches.md`:
- **One session of work**: 1-3 bricks or one vertical slice, independently testable, ending in a commit.
- **Size**: aim for at most about 800 changed lines (code and tests; lockfiles and test fixtures do not count), and split anything you expect to pass about 1,000, e.g. a server's API, then its UI, then the wiring. Every agent turn re-sends the whole context, so cost grows much faster than size: in one project, the four batches over 1,500 lines used about half of all tokens.
- **Contract** at most 80 lines quoted from `spec/plan.md`, with 3-5 failing FiveAM assertions written out; **Read only** names exact files; **Steps** are numbered TDD steps (stub `core`, tests seen failing with `scripts/check.sh`, FAIL lines recorded), edge cases, docs to update, browser scenarios if there is UI, the gate, Handoff, tick and the exact `feat(batch-N): ...` commit; **Review** lists the risky edge cases with their expected results.
- **Tier**: `lower-tier model` for mechanical work that copies an existing pattern, `mid-tier model` for ordinary TDD work, `higher-tier model` for risky cross-cutting work (security, money, concurrency, data migration, performance). The reviewer is always `higher-tier model`.
- Leave every tracker box `[ ]`.

## 7. Check your own work before committing

- Every edge case a task's Review list attacks has its expected result written in `spec/plan.md`, and every condition a contract signals appears in the plan.
- Invisible or unusual characters in the spec are written as escapes (`U+00A0`, `U+2028`), never pasted raw.
- Every `R`/`N` requirement maps to at least one brick and batch; every brick in the plan is built by some batch; no batch depends on a later one.
- Every Contract in a task file matches `spec/plan.md` with the same names and lambda lists.
- No `{{...}}` placeholders remain in `AGENTS.md`, `spec/plan.md`, `spec/batches.md` or the task files (other than `TEMPLATE.md`); no AI vendor or model names in any repo file; tracker rows match the task files.

## 8. Commit and report

Commit only `AGENTS.md`, `START-HERE.md`, `spec/plan.md`, `spec/batches.md` and `spec/batches/`:
`git commit -m "docs(spec): plan <project> from PRD"` (or `docs(spec): plan batches N-M from PRD changes`).

Report to the user: a one-paragraph architecture summary (bricks and how they depend), the assumptions you made, open questions, and the batch list (number, scope, executor tier). Next step: the run-batches workflow for batches 1 to <last> (or the new range).
