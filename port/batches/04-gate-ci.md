# Port Batch 4 — Full Gate & CI

Executor: `mid-tier model` · Reviewer: `higher-tier model`

First read the **Port rule** at the top of `port/batches.md`. `scripts/gate.sh` is still the minimal SBCL-only gate (plus the two `poly` steps from Batch 3), and `.github/workflows/ci.yml` still installs Clojure. This batch makes both final.

## Contract

`scripts/gate.sh [--release] [--fix-format]`, cold processes only, stops at the first failing step, one summary line per step (kept in `target/gate/summary.txt`, full logs in `target/gate/`), in this order:
1. `versions`: compare `sbcl --version` and `ecl --version` with `.lisp-versions`; a mismatch prints a `warn` line, never fails. A missing `ecl` fails: ECL is required.
2. `poly check`; 3. `check ws.poly` (the tool's tests);
4. `poly test :all` on SBCL; 5. `poly test :all --lisp ecl`;
6. `sblint` on components, bases and development, only if `sblint` is on PATH (else a `skip` line);
7. `format`: for each `.lisp`/`.asd` file in components, bases, development, projects and `scripts/lisp/`, `clfmt < file` must equal the file (show the first differing file and a `diff -u` of at most 20 lines); `skip` line with a warning when `clfmt` is not on PATH;
8. `js`: `node --check` on every `bases/*/static/**/*.js`, only when such files exist;
9. with `--release`: `asdf:make` of each project on SBCL (as today).
`--fix-format` runs `clfmt -i` on the same files and exits (no other step).
The final line stays `gate passed <UTC time> at <short sha>[ + uncommitted changes]`.

`.github/workflows/ci.yml` (job `gate`, on push and pull_request, ubuntu-latest, timeout 45 min):
- `actions/checkout` with `fetch-depth: 0` (poly test reads `stable-*` tags);
- installs Roswell, then SBCL and ECL at the versions in `.lisp-versions` (`ros install sbcl-bin/<v>`, `ros install ecl/<v>`; put their `bin` on PATH so `sbcl` and `ecl` resolve), and Qlot (`ros install qlot`);
- builds clfmt from https://github.com/fosskers/clfmt with ECL (its README: `ecl --load build.lisp`) and puts it on PATH;
- caches `~/.roswell`, `.qlot/`, `~/.cache/common-lisp` and the clfmt build, keyed on `.lisp-versions` and `qlfile.lock`;
- `qlot install`, then `scripts/gate.sh --release`.
The workflow cannot run locally: check it with `actionlint` if installed, else say so in the Handoff.

## Read only

- `scripts/gate.sh`, `scripts/poly` (usage lines), `scripts/check.sh` (usage lines), `.lisp-versions`, `.github/workflows/ci.yml`

## Steps

1. Rewrite `scripts/gate.sh` to the Contract. Keep its structure (`run_step`, `say`).
2. Prove each step can fail, then revert: a style-warning in `components/hello/src/core.lisp` (fails `poly test`), a `::` into `hello.core` from `bases/hello-cli/src/core.lisp` (fails `poly check`), trailing whitespace in a `.lisp` file (fails `format` when clfmt is installed; if it is not installed here, say so), a wrong version in `.lisp-versions` (only `warn`). Record each failing summary line.
3. Rewrite `.github/workflows/ci.yml` to the Contract.
4. `scripts/gate.sh --release` from a cold shell; `scripts/gate.sh --fix-format` exits 0.
5. Fill the Handoff, tick `Executed` for batch 4 in `port/batches.md`, check `git status`, commit `feat(port-4): full gate and CI`. Do not push.

## Handoff

- Done: rewrote `scripts/gate.sh` (versions check with warn-only mismatch and required ECL, poly check, ws.poly tests, poly test SBCL+ECL, optional sblint/format/js, release builds, `--fix-format`); rewrote `.github/workflows/ci.yml` (Roswell, pinned SBCL/ECL from `.lisp-versions`, Qlot, ECL-built clfmt, cache keyed on `.lisp-versions` and `qlfile.lock`, `qlot install`, gate `--release`).
- Files: `scripts/gate.sh`, `.github/workflows/ci.yml`.
- Red evidence:
  - style-warning in `components/hello/src/core.lisp`: `FAIL  poly test :all (sbcl)  (log: target/gate/poly-test-sbcl.log)` (`FAIL compile {{top_ns}}.hello: 1 problem`).
  - `{{top_ns}}.hello.core::greet` in `bases/hello-cli/src/core.lisp`: `FAIL  poly check  (log: target/gate/poly-check.log)` (`bases/hello-cli/src/core.lisp:23: boundary: uses {{top_ns}}.hello.core::greet`).
  - trailing whitespace in `components/hello/src/ifc.lisp`: `FAIL  format  (log: target/gate/format.log)` (`format differs: components/hello/src/ifc.lisp`); real `clfmt` is not installed here, proved with a temporary stub `clfmt`.
  - `sbcl 9.9.9` in `.lisp-versions`: `warn  versions  (sbcl expected 9.9.9, got 2.6.10.void.1)`, gate continued and passed.
- Gate: `scripts/gate.sh --release` passed cold (ok on versions/poly/ws.poly/SBCL/ECL/build; skip on sblint, format, js); `scripts/gate.sh --fix-format` exited 0; `actionlint` not installed (YAML checked with PyYAML).
- Gotchas: `clfmt` and `sblint` absent locally (`--fix-format` warns and exits 0 without clfmt); SBCL here reports `2.6.10.void.1`, accepted as matching pinned `2.6.10`; format excludes `*/fixtures/*` like `asd_files`; clfmt builds in `~/clfmt` and is cached in CI.

## Review

- Run `scripts/gate.sh --release` cold and read every summary line; break one brick on ECL only (e.g. `#+ecl (error "x")` at the top of a test) and confirm step 5 fails.
- The workflow: versions read from `.lisp-versions` (not repeated), caches keyed correctly, `fetch-depth: 0`, no secrets, nothing pushed or deployed.
- `--fix-format` changes only whitespace.

## Review notes

- Verified: cold `--release` gate, every summary line read; `#+ecl (error "x")` in `components/hello/test/ifc-test.lisp` gives `FAIL  poly test :all (ecl)` (`FAIL compile {{top_ns}}.hello: 1 problem`) with SBCL `ok`. Built the real clfmt (pinned rev, `ecl --load build.lisp`): the tree is clean (`ok    format`); trailing spaces + 3 blank lines in `hello/src/core.lisp` give `FAIL  format` with a 20-line `diff -u`; `--fix-format` then leaves only whitespace changes and the check passes again. Workflow: versions read once from `.lisp-versions`, `fetch-depth: 0`, no secrets, no push/deploy; every `run:` block passes shellcheck; the clfmt build step ran locally with a temp `HOME`, both the fresh and cached paths.
- Defects fixed:
  - CI clfmt: ECL writes the program without the execute bit, so the `-x` cache check never held (rebuild every run) and bash's `command -v` still found the file. Red: `FAIL  format` with `clfmt: Permission denied` on every run. Now `chmod +x`, a smoke run that fails the step, the clone is pinned to a commit (`CLFMT_REV`), and that rev is in the cache key.
  - CI Lisp PATH: Roswell installs to `impls/<arch>/<os>/<impl>/<version>`, but the glob had one `*` level, so it skipped silently and `sbcl --version` would fail. Red: a fake layout showed the glob `missed`. Now `find` locates each bin dir and the step fails if one is missing; installs are skipped on a cache hit; `ros use sbcl-bin/<v>` runs before `ros install qlot` so qlot does not run on the ECL installed last; empty pins fail the versions step; `permissions: contents: read`.
  - gate.sh: a missing `.lisp-versions` (or a failing `--version`) aborted the gate silently under `set -e`. Red: `awk: fatal: cannot open file` with rc=2 and no summary line. Now it is a `warn  versions  (sbcl expected ?, ...)` line, as the Contract says.
- Gate: `scripts/gate.sh --release` passed cold, with the real clfmt on PATH (`ok    format`); sblint and js skipped (not installed / no files).
- Open for the product owner: the workflow has still not run on GitHub (`actionlint` is not installed here), so check the first CI run. sblint is not installed in CI, so lint runs only where it is installed. To bump clfmt, change `CLFMT_REV`. `--fix-format` without clfmt warns and exits 0.
