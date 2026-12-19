# Batch 1 — Workspace Check & Library Pins

Executor: `mid-tier model` · Reviewer: `higher-tier model` · Plan: `spec/plan.md` Section 2

The workspace skeleton (`workspace.sexp`, `qlfile`, the `hello` example bricks, `development/`, `scripts/`) already passes the gate. This batch proves that on this machine and pins every library the plan names, so later batches only add them to a brick's `:depends-on`.

## Contract

- `qlfile` lists every library in `spec/plan.md` 2.2 (`ql <project>`, the Quicklisp project name, which can differ from the system name), and `qlfile.lock` pins each one.
- Each library's systems load on every Lisp in `:lisps` (`scripts/lisps.sh`) from a cold process.
- A library that does not load on one of them is reported in the Handoff with the error line; it is not silently dropped.
- No brick depends on a library yet.

## Read only

- `spec/plan.md` Section 2, `qlfile`, `workspace.sexp`, `scripts/gate.sh` (usage lines only).

## Steps

1. `qlot install`, then `scripts/gate.sh --release`: it must pass before you change anything (a first run compiles the libraries and can take minutes).
2. Add each library to `qlfile`, run `qlot install`, and load each system cold on each Lisp `scripts/lisps.sh` prints:
   `scripts/lisp.sh <lisp> '(ql:quickload "<system>" :silent t)'`.
3. Fix any name or version problem in `spec/plan.md` 2.2 and say so in the Handoff.
4. Run `scripts/gate.sh --release`.
5. Fill the Handoff, tick `Executed` for Batch 1 in `spec/batches.md`, check `git status` (commit `qlfile` and `qlfile.lock`, nothing under `.qlot/`), and `git commit -m "feat(batch-1): pin libraries"`. Do not push or deploy.

## Handoff

- Done:
- Files:
- Red evidence: (none expected: no new tests)
- Gate:
- Gotchas:

## Review

- Every library in `spec/plan.md` 2.2 is in `qlfile` and pinned in `qlfile.lock`; no other library was added.
- Load two of them cold on ECL yourself.
- The gate passes from a cold shell.

## Review notes

- Verified:
- Defects fixed:
- Gate:
- Open for the product owner:
