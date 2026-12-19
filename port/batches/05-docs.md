# Port Batch 5 — Rules & Docs for Common Lisp

Executor: `lower-tier model` · Reviewer: `higher-tier model`

First read the **Port rule** at the top of `port/batches.md`; this batch removes the need for it. The code is ported; the prose still describes Clojure. Rewrite it so a new agent, reading only `AGENTS.md` and a task file, works correctly in this Common Lisp workspace.

## Contract

Facts the docs must state (and nothing that contradicts them):
- Stack: SBCL and ECL (`.lisp-versions`), ASDF, Qlot (`qlfile`, `qlfile.lock`, `qlot install`), FiveAM. Scripts load `.qlot/setup.lisp` themselves; no init files are read.
- Layout: `components/<c>/{{top_ns}}.<c>.asd` with `src/core.lisp`, `src/ifc.lisp` (only a `defpackage` that imports from core and re-exports; no wrapper functions, so CLOS works across bricks), `test/ifc-test.lisp` (suite `:{{top_ns}}.<c>`, system `{{top_ns}}.<c>/test`); bases have no ifc; `projects/<p>/` builds a binary (`asdf:make`, SBCL); `development/` loads every brick (fakes for external services). The `hello` bricks are the reference example.
- System names are lowercase and carry the top package: `{{top_ns}}.<brick>` (Quicklisp lowercases names). Packages: `{{top_ns}}.<brick>.core`, `.ifc`, `.ifc-test`.
- Commands: `scripts/check.sh <system> [--lisp ecl]` (the Red -> Green loop: strict compile, one line per failure, log in `target/check/`), `scripts/expand.sh` (macros), `scripts/repl.sh start|stop` (Swank for editors; agents do not need it), `scripts/poly check|info|map|test`, `scripts/gate.sh [--release|--fix-format]`, `scripts/lisp.sh`, `scripts/notify.sh`, `scripts/run-batches.sh`, `scripts/review-pack.sh`, `scripts/init.sh`.
- Red evidence = the `FAIL ...` lines `check.sh` prints for a stub core returning NIL. ECL does not report undefined functions at compile time; SBCL does.
- Portability rule: brick code runs on SBCL and ECL; implementation packages (`sb-*`, `ext:`) only behind `#+sbcl`/`#+ecl` or a portable library.
- Untrusted input: size-capped, parsed as JSON (e.g. jzon), never with the Lisp reader; `*read-eval*` nil everywhere. Secrets compared with `ironclad:constant-time-equal`. Client IP: the HTTP server's TCP peer address.
- Web is optional: plain JS/HTML/CSS in `bases/<web>/static/`, no build step; Section 6 and `docs/browser-testing.md` apply only then; design tokens in `bases/<web>/static/css/style.css`.

## Read only

- `AGENTS.md`, `README.md`, `spec/polylith-guide.md`, `spec/plan.md`, `scripts/init.sh` (comments only), the usage comment at the top of each `scripts/*.sh` and `scripts/poly`, `components/hello/` (as the example to quote).

## Steps

1. `AGENTS.md`: rewrite Sections 1, 2, 3 and 4 (rules 1, 3, 4) and 6 to the Contract; Section 3 becomes "Red -> Green -> Refactor with check.sh" (no nREPL, no ports); keep Sections 5 and 7 as they are except wording that contradicts the Contract. Keep it short: rules, not explanations.
2. `spec/polylith-guide.md`: rewrite for Common Lisp (layout, brick anatomy with the `hello` files quoted, `.asd` patterns, `poly` commands, the dev lifecycle in `development/src/dev.lisp`, fake vs live systems, contracts with `check-type`/conditions/CLOS, common pitfalls such as `::`, uppercase system names, forgetting the brick in `development/*.asd`).
3. `spec/plan.md` skeleton: Section 2 becomes libraries (Quicklisp project and system), Lisp versions, ASDF systems; drop `deps.edn`, ClojureScript and Malli wording; keep every `{{...}}` placeholder the planner fills.
4. `README.md`: rewrite the "What is inside" table and quick start for this workspace (install SBCL, ECL, Roswell + Qlot; `scripts/init.sh`; `qlot install`; `scripts/gate.sh`). Keep the "Using it with any agent" section.
5. `grep -rniE 'clojure|nrepl|cljs|cljc|deps\.edn|shadow-cljs|kondo|cljfmt|malli|uberjar' --exclude-dir=.git --exclude-dir=.qlot --exclude-dir=port --exclude-dir=extras .` prints nothing.
6. `scripts/gate.sh --release` from a cold shell.
7. Fill the Handoff, tick `Executed` for batch 5 in `port/batches.md`, check `git status`, commit `feat(port-5): rules and docs for Common Lisp`. Do not push.

## Handoff

- Done: Rewrote rules and docs for the Common Lisp workspace (SBCL/ECL, ASDF, Qlot, FiveAM, check.sh/gate.sh); AGENTS.md Sections 1-4 and 6, guide with quoted hello files, plan skeleton, README table/quick start, optional-web/browser-testing wording.
- Files: AGENTS.md, spec/polylith-guide.md, spec/plan.md, README.md, docs/browser-testing.md, port/batches/05-docs.md, port/batches.md
- Red evidence: (none: docs only)
- Gate: scripts/gate.sh --release passed (versions, poly check, check ws.poly, poly test :all SBCL+ECL, build hello-cli); sblint/clfmt skip (not on PATH), js skip (no static JS).
- Gotchas: Step 5 grep matched only ignored target/ artifacts; removed target/ before the gate, re-ran grep after gate with no matches. Web bases are plain static JS/HTML/CSS with no build step.

## Review

- Follow `AGENTS.md` cold as a new agent would: create a throwaway component from the guide alone in a scratch copy of the repo; every command named in the docs exists and works as described.
- Every fact in the Contract is stated correctly; nothing still mentions Clojure tooling (step 5's grep).
- No vendor or model names in repo files.

## Review notes

- Verified: followed the guide cold in a scratch copy after `scripts/init.sh demo-app acme`: new component `acme.greeter` (asd, thin ifc, stub core) gave `FAIL GREET-ALL-GREETS-EACH: ... evaluated to NIL` on SBCL and ECL, then `ok` after the real core; `poly check`/`map`/`info`/`test :all` behave as documented and a `acme.hello.core::greet` use is flagged (`boundary: uses acme.hello.core::greet`). `expand.sh` and `repl.sh start|port|stop` work as documented. Quoted hello/hello-cli/project `.asd` and Lisp files match the repo verbatim; dev.lisp API, script usages and every Contract fact match. Step 5 grep and vendor-name grep print nothing. The `scripts/run-batches.sh` hunk in the pack is the separate `fix(run-batches)` commit, not the executor's.
- Defects fixed: (1) guide Section 7 (fake vs live) could not be followed: a caller's single `.asd` cannot depend on the fake in development and the live system in a project, and the fake/live pair shared one package. Rewrote it as a CLOS protocol component plus fake and live components that register `*provider*`, callers depending only on the protocol; verified in the scratch copy (protocol, fake, live, a caller and development pass `check.sh` on SBCL and ECL, `poly check` ok, the caller with the live system loaded returns `"live-3"`). (2) Guide Sections 4 and 9 said a brick left out of `development/*.asd` is not run by the workspace tests; `poly test` runs it anyway (checked). Now: `(dev:reload)`/Swank never load it and nothing warns. (3) `spec/plan.md` still asked for "arities" and "error keys": now lambda lists and conditions. (4) README: `ros install qlot` needs `~/.roswell/bin` on PATH.
- Gate: `scripts/gate.sh --release` passed from a clean env (versions, poly check, check ws.poly, poly test :all SBCL+ECL, build hello-cli); sblint/clfmt skipped (not on PATH), js skipped (no static JS).
- Open for the product owner: the fake/live pattern in guide Section 7 is a design choice (load-time registration of `*provider*`); `prd-to-plan` should plan integrations as three components accordingly. clfmt and sblint have not checked this machine's runs (CI runs clfmt).
