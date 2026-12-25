# Batch N — <Title>

Executor: `mid-tier model` · Reviewer: `higher-tier model` · Plan: `spec/plan.md` Section <x.y>

<One short paragraph: why this batch exists and what it depends on.>

## Contract

<At most 80 lines, quoted from spec/plan.md so the executor never opens it. For each brick:>
- Package `{{TOP_NS}}.<brick>.ifc` exports: `<symbol>` ...
- `(<function> <lambda list>)` → <return value>; <behaviour for nil, empty, wrong type, limits>.
- CLOS: class `<name>` with slots <slot (initarg, accessor, type)>; generic `<gf>` and its methods.
- Conditions: `<condition>` (slots) signalled when <...>.
- Failing tests to start from (FiveAM, suite `:{{top_ns}}.<brick>`):
  ```lisp
  (test <name> (is (equal <expected> (<brick>:<function> <args>))))
  (test <name> (signals <condition> (<brick>:<function> <bad args>)))
  ```

## Read only

- <exact files, and the definitions in them, the executor must open; nothing else>
- `scripts/poly map <brick>` for the public API of the bricks this one uses.

## Steps

1. `<brick>` (TDD, `scripts/check.sh {{top_ns}}.<brick>`): create the `.asd` (copy `components/hello`), a stub `core` whose functions return NIL, the re-exporting `ifc`, and the tests above plus the edge cases: <list>. Run, see each test fail on its own assertion, record the FAIL lines. Then implement until green.
2. <next brick or base, same pattern>
3. Add new bricks to `development/{{top_ns}}.development.asd`; update `spec/plan.md` Section <x.y> only if what was built differs.
4. Real browser, if this batch has UI: <scenarios, sizes> per `docs/browser-testing.md`; stop the browser.
5. `scripts/gate.sh --release` from a cold shell.
6. Fill the Handoff, tick `Executed` for Batch N in `spec/batches.md`, check `git status`, `git commit -m "feat(batch-N): <summary>"`. Do not push or deploy.

## Handoff

- Done:
- Files:
- Red evidence: (per new test: name + its FAIL line)
- Gate:
- Gotchas:

## Review

<The risky edge cases the reviewer must attack, each with its expected result as written in spec/plan.md.>

## Review notes

- Verified:
- Defects fixed: (each with its test name and Red evidence)
- Gate:
- Open for the product owner: (also in `START-HERE.md`: "Waiting for you" or "To decide later")
