---
name: prd-to-plan
description: Digest a PRD (prd.md or a given path) into this workspace's spec/plan.md, AGENTS.md invariants and a full spec/batches.md with executor and review prompts, ready for the run-batches workflow. Use when the user asks to turn a PRD, product brief or requirements doc into a plan, architecture, batches or work breakdown.
---
Turn the product requirements document into a buildable plan and a sequence of batches.
You are the planner (`higher-tier model` role). Do not write product code.

PRD path: $ARGUMENTS (If that shows a placeholder instead of real arguments, your agent does not fill them in: use the text the user wrote after the workflow name.)
If no path is given, use the first that exists: `prd.md`, `PRD.md`, `docs/prd.md`.
If there is no PRD, stop and point the user at `docs/prd-template.md`.

## 1. Read everything first

- The whole PRD, plus any files it links to inside the repo.
- `AGENTS.md`, `spec/polylith-guide.md`, `spec/plan.md`, `spec/batches.md` (header, tracker, Batch 1, and the batch template at the bottom).
- The current workspace: `workspace.edn`, `deps.edn`, `components/`, `bases/`, `projects/`, if they exist.

Decide the mode:
- **Greenfield** (spec files still hold `{{...}}` placeholders, no bricks): write the full plan and all batches.
- **Existing plan** (spec already filled in): do NOT rewrite it. Diff the PRD against `spec/plan.md`, list what is new or changed, confirm that list with the user, then add each change as new batches the way the plan-batch workflow (`.agents/skills/plan-batch/SKILL.md`) does (contract in `spec/plan.md` marked `(Batch N)`, then the batch). Skip to step 7.

## 2. Extract the requirements

Build a numbered list in your working notes, one testable statement each:
IDs: `R` functional, `N` non-functional (keep the PRD's own IDs if it has them), `S` security/safety defaults you add (step 4), `A` assumptions (step 3). All of them appear in the traceability table in `spec/plan.md` Section 0.

- `R1..Rn` functional requirements (user stories, flows, rules, limits, roles, states, error cases),
- `N1..Nn` non-functional ones (platforms and screen sizes, languages, performance and scale, availability, security, privacy, audience such as children, accessibility, compliance, budget and hosting),
- integrations and data (what is stored, how long, who may see it), monetization, explicit non-goals.

Keep the PRD's own IDs if it has them. Every later decision must trace back to one of these.

## 3. Resolve gaps before designing

List ambiguities, contradictions and missing decisions. Ask the user (one batch of questions, at most about 4, each with a recommended option) only about decisions that change scope, architecture, cost, legal exposure or user-visible behaviour. For everything else choose the conventional option yourself and record it as an **Assumption** (`A1..An`) in the plan. Do not continue past a contradiction in the PRD without the user's answer. If no one can answer (an unattended run), take the option you would have recommended, record it as an Assumption marked `(unconfirmed)`, and list it under "would have asked" in your report.

## 4. Design the Polylith architecture

- **Components** by responsibility, not by layer. Prefer pure domain logic in `.cljc` (testable on the JVM and in the browser); server-only state, IO and persistence in `.clj`; browser engines (rendering, audio, DOM) in `.cljs` with their pure parts in a `.cljc` model namespace.
- **Bases** stay thin: HTTP/WebSocket server, SPA, CLI, workers. **Projects**: one per deployable artifact.
- The dependency graph must be acyclic: components depend only on other components' `ifc`. Draw it.
- **Contracts**: decide whether to use Malli for data contracts (`spec/polylith-guide.md` Section 8); recommended when bricks exchange non-trivial maps or the server takes untrusted structured input. Record the choice.
- **Libraries**: choose few and boring ones. Do not guess versions: look them up (`clojure -X:deps find-versions :lib <group/artifact>`, `npm view <pkg> version`) and pin them in the plan.
- **Security and safety by default**, whatever the PRD forgets: untrusted input parsed with `clojure.edn/read-string` and size-capped, server-authoritative rules, secrets from the environment compared in constant time, rate limits on anything guessable, no secrets or other users' data in responses or logs.

## 5. Write the spec

`spec/plan.md` (replace the skeleton, keep its section structure):
- **1. Product Summary** from the PRD, plus non-goals, constraints and the **Assumptions** list.
- **0. Requirements Traceability** table at the top: `R/N id | requirement (short) | brick(s) | batch`.
- **2. Workspace**: aliases, pinned versions, `.gitignore`.
- **3. Component Contracts**: one subsection per component with `ifc` functions, arities, argument and return shapes, edge cases (nil, empty, invalid, limits) and error keys, precise enough that a test can be written from the text alone.
- **4. Bases & Projects**: routes and messages (with exact payload shapes), wiring, configuration as environment variables with defaults.
- **5. UI** (if any): `:root` design tokens, target screen sizes (check 320-430 px wide for phones), every user-facing string in every supported language, ASCII wireframes per screen.
- **6. Operations**: hosting, data that must survive restarts, backups, cost.

`AGENTS.md`: fill Section 4 (product, safety and security invariants) and Section 6 (UI invariants) with short, testable NON-NEGOTIABLE rules from the PRD and your security defaults. Remove placeholder lines you do not use.

## 6. Cut the batches

The workspace skeleton already exists and passes `scripts/gate.sh`. Keep Batch 1 (workspace check & product libraries), filling in the chosen libraries; if the product has no browser code, keep its step that deletes the ClojureScript setup. Then order by dependency:
1. shared domain `.cljc` components (small, pure, quick wins),
2. server-side state and persistence components,
3. server base and the deployable project (with an e2e smoke helper in `development/`),
4. browser engines and the SPA base, screen by screen,
5. integrations (payments, email, third-party APIs) each in its own batch: first the interface plus a fake implementation under the `+default` profile (`spec/polylith-guide.md` Section 7), buildable now; the live implementation in a later batch gated on the owner having credentials,
6. a final batch: end-to-end verification on real browsers at the target sizes, README, and a release build. It also settles deployment: fill `extras/deploy-ec2` (`MAIN_NS`, `DOMAIN`, `AWS_REGION`, the health URL; production listens on `$PORT`, 8080 behind Caddy, while dev defaults to 3000) and list every environment variable in `spec/plan.md` 4.2, or delete `extras/` when the plan hosts elsewhere.

Browser code: Batch 1 creates the `web-app` base stub (`init!`), because the gate compiles ClojureScript as soon as any `.cljs` exists under `bases/`. Static files follow the convention in `spec/polylith-guide.md` Section 4.

Rules for each batch:
- **One session of work**: 1-3 bricks or one vertical slice, independently testable, ending in a commit. Split anything bigger.
- **Tier**: `lower-tier model` for mechanical work that copies an existing pattern (dictionaries, wiring), `mid-tier model` for ordinary TDD work, `higher-tier model` for risky cross-cutting work (security, money, concurrency, data migration, performance). The reviewer is always `higher-tier model`.
- **Execution Prompt**, following the template at the bottom of `spec/batches.md`: what to read first (exact plan sections and existing files), numbered TDD steps per brick with the edge cases the tests must cover (tests first, run and seen failing, Red evidence recorded per AGENTS.md 3.2), docs to update, real-browser scenarios when there is UI (`docs/browser-testing.md`), the Clean-Room Pre-Commit Gate (`scripts/gate.sh --release`), then tick + Executor Notes (files, Red evidence per new test, test summary) + the exact `feat(batch-N): ...` commit message and "Do not push or deploy".
- **Review Prompt**: an `[Executor Notes — Batch N]` placeholder (including Red evidence), a check that every new test has plausible Red evidence, what to verify in `git show HEAD`, the risky edge cases to attack in the live nREPL, browser re-checks, the gate, the exact `review(batch-N): ...` commit message, and `git tag stable-batch-N`.
- Add a tracker row per batch; leave every box `[ ]`.

## 7. Check your own work before committing

- Every edge case a Review Prompt tells the reviewer to attack has its expected result written in `spec/plan.md` (e.g. text after the first EDN form: rejected or ignored?), and every error key a contract uses appears in the plan's error-key list.
- Invisible or unusual characters in the spec are written as escapes (`U+00A0`, `U+2028`), never pasted raw.

- Every `R`/`N` requirement maps to at least one brick and batch; every brick in the plan is built by some batch; no batch depends on a later one.
- Every contract in a batch prompt exists in `spec/plan.md` with the same names and arities.
- No `{{...}}` placeholders remain in `AGENTS.md`, `spec/plan.md` or `spec/batches.md` (other than the batch template comment); no AI vendor or model names in any repo file; tracker rows match batch sections.

## 8. Commit and report

Commit only `AGENTS.md`, `spec/plan.md` and `spec/batches.md`:
`git commit -m "docs(spec): plan <project> from PRD"` (or `docs(spec): plan batches N-M from PRD changes`).

Report to the user: a one-paragraph architecture summary (bricks and how they depend), the assumptions you made, open questions, and the batch list (number, scope, executor tier). Next step: the run-batches workflow for batches 1 to <last> (or the new range).
