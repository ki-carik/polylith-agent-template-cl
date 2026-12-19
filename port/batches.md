# Port tracker (temporary: removed when the Common Lisp port is finished)

Batches 3-5 of the Common Lisp port, run with
`scripts/run-batches.sh 3 5 --spec port --prefix port`.

**Port rule for every agent**: `AGENTS.md` Sections 1-3 and 6, `README.md`, `spec/polylith-guide.md` and `spec/plan.md` still describe the old Clojure template until Batch 5 rewrites them: ignore every nREPL, `clj-nrepl-eval`, `deps.edn`, ClojureScript and clj-kondo instruction in them. Sections 4 (rules 1-3), 5 and 7 apply. The workflow is: `scripts/check.sh <system>` for Red -> Green, `scripts/gate.sh --release` before committing. Commit as `feat(port-N): ...` / `review(port-N): ...`; tag `stable-port-N`.

| Batch | Task | Executor | Reviewer | Executed | Reviewed |
|---|---|---|---|---|---|
| 3 | [poly workspace tool](batches/03-poly.md) | mid-tier model | higher-tier model | [x] | [x] |
| 4 | [Full gate & CI](batches/04-gate-ci.md) | mid-tier model | higher-tier model | [x] | [x] |
| 5 | [Rules & docs for Common Lisp](batches/05-docs.md) | lower-tier model | higher-tier model | [x] | [ ] |
