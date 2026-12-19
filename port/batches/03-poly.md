# Port Batch 3 — `poly` Workspace Tool

Executor: `mid-tier model` · Reviewer: `higher-tier model`

First read the **Port rule** at the top of `port/batches.md`. The workspace has no boundary checker yet: this batch writes `scripts/poly`, a small Lisp tool (not a brick) with its own FiveAM tests on fixture workspaces.

## Contract

Files: `scripts/poly` (bash wrapper), `scripts/lisp/ws.poly.asd` (systems `"ws.poly"` and `"ws.poly/test"`), code in `scripts/lisp/poly/`, tests and fixtures in `scripts/lisp/poly-test/`. `scripts/lisp/workspace.lisp` also registers `scripts/lisp/` with `(:directory ...)`, NOT `(:tree ...)`, so fixture `.asd` files are never found by ASDF. Package `ws.poly` exports `check-workspace`, `info`, `map-ifc`, `affected-systems`; each takes the workspace root as its first argument so tests can point it at a fixture.

Workspace model (no brick code is loaded, except by `map`):
- Top package: `:top-package` read from `<root>/workspace.sexp` with `*read-eval*` nil.
- Bricks: each directory `components/<c>/` and `bases/<b>/`; projects: `projects/<p>/` and `development/`. Each holds one `<name>.asd`.
- `.asd` files are read as data (`*read-eval*` nil, a scratch package using CL): every `(defsystem "<name>" ... :depends-on (...))` form; `/test` systems count as part of their primary system.
- Source scan: every `.lisp` file under a brick/project, with comments (`;`, `#| |#`), strings and `#\x` characters stripped, keeping line numbers.

`(check-workspace root)` → list of violation strings, each `"<path relative to root>:<line>: <rule>: <detail>"` (line 1 for whole-file rules). Rules:
1. `boundary`: a token `<pkg>:sym`, `<pkg>::sym`, `#:<pkg>` or `:<pkg>` (case-insensitive) where `<pkg>` is `<top>.<brick>.<x>`, `<brick>` is a known brick other than the file's own, and `<x>` is not `ifc`.
2. `base-dependency`: a component's system or test system depends on a base's system.
3. `cycle`: a dependency cycle among workspace systems (detail lists the cycle).
4. `ifc-shape`: a component without `src/ifc.lisp`, or one whose `ifc.lisp` holds anything other than exactly one top-level `(defpackage ...)` form.
5. `system-name`: a primary system not named `<top>.<...>`, or not defined in a file named `<system>.asd`.

`(affected-systems root all)` → sorted primary system names: all workspace systems when ALL, else the systems whose directory has a changed file since the newest `stable-*` tag (`git describe --tags --abbrev=0 --match 'stable-*'`; no tag = all), including uncommitted and untracked files, plus every workspace system that depends on one of them, directly or not. A change to `qlfile.lock`, `workspace.sexp` or `scripts/lisp/` = all.

`scripts/poly` commands (each runs `scripts/lisp.sh sbcl ...`, exit 0 on success):
- `check`: prints one line per violation (at most 30, then `... N more`) and `poly check: N violations`, exit 1; or `poly check: ok (C components, B bases, P projects)`.
- `info`: lists components, bases, projects, then one line per system: `<system> -> <workspace deps, comma-separated or ->`.
- `map [brick]`: loads the component systems (quietly) and prints, per component, `<brick> (<top>.<brick>.ifc)` then one line per exported symbol: `  (<name> <lambda list>)  <first docstring line>` for functions (lambda list via `sb-introspect`), `  [macro] (...)`, `  [class] <name>`, `  [variable] <name>`.
- `test [:all] [--lisp ecl]`: runs `scripts/check.sh` on each of `affected-systems`, one `ok`/`FAIL` line each, exit 1 if any failed.

Failing tests to start from (suite `:ws.poly`; fixtures under `scripts/lisp/poly-test/fixtures/`):
```lisp
(test clean-workspace-has-no-violations
  (is (null (ws.poly:check-workspace (fixture "clean")))))
(test core-leak-is-a-boundary-violation
  (is (find-if (lambda (v) (search ": boundary: " v)) (ws.poly:check-workspace (fixture "leak")))))
(test component-on-base-is-reported
  (is (find-if (lambda (v) (search ": base-dependency: " v)) (ws.poly:check-workspace (fixture "base-dep")))))
```

## Read only

- `scripts/lisp/workspace.lisp`, `scripts/lisp.sh`, `scripts/check.sh`, `scripts/gate.sh`, `workspace.sexp`
- `components/hello/` (all files), and the `.asd` files in `bases/hello-cli/`, `projects/hello-cli/`, `development/`

## Steps

1. Create the systems, a stub `ws.poly` whose functions return NIL, and the fixtures: `clean` (a copy of the shape of `hello` + `hello-cli`, top package `fx`), and one fixture per rule that breaks only that rule (`leak`, `base-dep`, `cycle`, `ifc-shape`, `system-name`). Each fixture has its own `workspace.sexp`.
2. Tests first (`scripts/check.sh ws.poly`): the three above, one per remaining rule, a comment or string mentioning `fx.a.core::x` that must NOT be reported, line numbers in the message, the dotted top package case (`com.fx`), and `affected-systems` on a temporary git repo (create it under `target/`, commit, tag `stable-x`, change one component: that component and its dependents only). Record each FAIL line.
3. Implement until green; keep functions under about 30 lines.
4. `scripts/poly check` on this workspace prints `ok`; `scripts/poly info` and `scripts/poly map` print the `hello` example correctly.
5. Add two steps to `scripts/gate.sh`, before the system checks: `scripts/poly check` and `scripts/check.sh ws.poly`.
6. `scripts/gate.sh --release` from a cold shell.
7. Fill the Handoff, tick `Executed` for batch 3 in `port/batches.md`, check `git status`, commit `feat(port-3): poly workspace tool`. Do not push.

## Handoff

- Done: Added `scripts/poly` (check/info/map/test), `ws.poly` systems, all five rules, affected-systems git logic, fixtures, and gate steps; registered `scripts/lisp/` with `:directory` and removed qlot's recursive project system searcher so fixture `.asd` files stay hidden from ASDF; `scripts/poly check` is ok and `info`/`map` were verified on the hello example.
- Files: `scripts/poly`, `scripts/lisp/ws.poly.asd`, `scripts/lisp/poly/*.lisp`, `scripts/lisp/poly-test/test.lisp`, `scripts/lisp/poly-test/fixtures/*`, `scripts/lisp/workspace.lisp`, `scripts/gate.sh`, `port/batches.md`.
- Red evidence: stub run `27 checks, 25 failed` (clean passes on NIL stub): `FAIL CORE-LEAK-IS-A-BOUNDARY-VIOLATION: ... evaluated to NIL`; `FAIL COMPONENT-ON-BASE-IS-REPORTED: ... NIL`; `FAIL DEPENDENCY-CYCLE-IS-REPORTED: (LENGTH VS) evaluated to 0`; `FAIL MISSING-IFC-IS-REPORTED: V evaluated to ""`; `FAIL IFC-WITH-EXTRA-FORM-IS-REPORTED: V evaluated to ""`; `FAIL SYSTEM-NAME-OUTSIDE-TOP-PACKAGE-IS-REPORTED: V evaluated to ""`; `FAIL SYSTEM-NAME-FILE-MISMATCH-IS-REPORTED: V evaluated to ""`; `FAIL COMMENTS-AND-STRINGS-MENTIONING-CORE-ARE-IGNORED: (LENGTH VS) evaluated to 0`; `FAIL VIOLATIONS-CARRY-RELATIVE-FILE-AND-LINE: (OR V "") evaluated to ""`; `FAIL DOTTED-TOP-PACKAGE-IS-HANDLED: (LENGTH VS) evaluated to 0`; `FAIL AFFECTED-SYSTEMS-FOLLOWS-COMPONENT-AND-BASE-CHANGES: ... evaluated to NIL`.
- Mutation checks: dropping `x != ifc` -> `FAIL CLEAN-WORKSPACE-HAS-NO-VIOLATIONS ... uses #:fx.hello.ifc`; skipping `strip-lisp` -> `FAIL COMMENTS-AND-STRINGS-MENTIONING-CORE-ARE-IGNORED: (LENGTH VS) evaluated to 6`.
- Gate: `scripts/gate.sh --release` passed (poly check, check ws.poly, 4 systems, release build); `scripts/check.sh ws.poly --lisp ecl` passed.
- Gotchas: qlot's `project-system-searcher` walks the repo recursively and finds fixture `.asd` files, so `workspace.lisp` removes it; `map-ifc` explicitly registers fixture component `.asd` files before quiet-loading.

## Review

- Each rule: break it in a fresh fixture of your own; confirm exactly that rule is reported, once, with the right file and line.
- No false positives: a brick's own `core` used by its own tests; `#:{{top_ns}}.hello.ifc` in another brick; package names inside strings and comments.
- `affected-systems`: change only `components/hello/src/core.lisp` → `hello`, `hello-cli`, `development`, `projects.hello-cli` (all depend on it); change only `bases/hello-cli/` → `hello-cli`, `development`, `projects.hello-cli`.
- `scripts/poly` never loads brick code except in `map`; fixture systems never appear in `scripts/poly info` for the real workspace.

## Review notes

- Verified: each rule against my own broken copies of the `clean` fixture: boundary (mixed case, `:pkg` keyword, `pkg::sym`, a nested `<brick>.sub.ifc`, a leak from `development`) reported once per token with the right file and line; `#:fx.hello.ifc` and a brick's own `core` in its own tests, strings and comments not reported; a base dependency through a `/test` system reported with its cycle; `affected-systems` after a component or base edit gives the dependents the Review list names; `scripts/poly info` shows no fixture systems; `scripts/poly check` loads no brick code.
- Defects fixed (test-first, Red then Green; suite 27 -> 31 checks):
  1. A `.asd` naming a package the tool had not loaded (e.g. `(fiveam:run! ...)`) crashed `poly check` with a backtrace. Red: `ASD-NAMING-A-PACKAGE-THAT-IS-NOT-LOADED-IS-READABLE ... "Package NOT-LOADED-PKG does not exist."`. Fix: `drop-package-prefixes` in `util.lisp` (line numbers unchanged); `main` now prints one `poly: ERROR:` line and exits 1 on any other read error (checked with `#.(...)`).
  2. A file moved out of a component (`git mv`) listed only its new path, so the old component was missed by `affected-systems`. Red: `AFFECTED-SYSTEMS-SEES-A-FILE-MOVED-OUT-OF-A-COMPONENT: (MEMBER "fx.hello" ...) was NIL`. Fix: `git diff --no-renames`.
  3. A brick directory with no `.asd` was invisible, so `poly check` said ok. Red: `BRICK-WITHOUT-ASD-IS-REPORTED: V evaluated to NIL`. Fix: reported as `system-name` with line 1.
- Gate: `scripts/gate.sh --release` passed from a cold shell after the fixes (poly check, check ws.poly, 4 systems, release build); `scripts/check.sh ws.poly --lisp ecl` passed (31 checks).
- Open for the product owner: removing qlot's `project-system-searcher` in `workspace.lisp` is a global bootstrap change (the contract only asked for `:directory`); it is what keeps fixture `.asd` files hidden, and the gate shows libraries still resolve. `drop-package-prefixes` does not follow nested `#| |#` comments in `.asd` files. Changes to `scripts/check.sh` or `qlfile` do not count as "all" (the contract lists only `qlfile.lock`, `workspace.sexp`, `scripts/lisp/`).
