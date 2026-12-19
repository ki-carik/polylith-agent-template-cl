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

- Done:
- Files:
- Red evidence: (the failing summary line of each proof in step 2)
- Gate:
- Gotchas:

## Review

- Run `scripts/gate.sh --release` cold and read every summary line; break one brick on ECL only (e.g. `#+ecl (error "x")` at the top of a test) and confirm step 5 fails.
- The workflow: versions read from `.lisp-versions` (not repeated), caches keyed correctly, `fetch-depth: 0`, no secrets, nothing pushed or deployed.
- `--fix-format` changes only whitespace.

## Review notes

- Verified:
- Defects fixed:
- Gate:
- Open for the product owner:
