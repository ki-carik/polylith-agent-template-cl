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

- Done:
- Files:
- Red evidence:
- Gate:
- Gotchas:

## Review

- Each rule: break it in a fresh fixture of your own; confirm exactly that rule is reported, once, with the right file and line.
- No false positives: a brick's own `core` used by its own tests; `#:{{top_ns}}.hello.ifc` in another brick; package names inside strings and comments.
- `affected-systems`: change only `components/hello/src/core.lisp` → `hello`, `hello-cli`, `development`, `projects.hello-cli` (all depend on it); change only `bases/hello-cli/` → `hello-cli`, `development`, `projects.hello-cli`.
- `scripts/poly` never loads brick code except in `map`; fixture systems never appear in `scripts/poly info` for the real workspace.

## Review notes

- Verified:
- Defects fixed:
- Gate:
- Open for the product owner:
