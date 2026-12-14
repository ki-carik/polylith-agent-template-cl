# {{PROJECT_NAME}} — Technical Specification (`spec/plan.md`)

The single source of truth for what is built. Batches in `spec/batches.md` point at sections of this file; executors implement them and reviewers verify against them. Keep each contract precise enough to test: names, arities, return shapes, limits, error keys.

---

## 0. Requirements Traceability

Every requirement and where it is built. IDs: `R` functional and `N` non-functional (from the PRD, keeping its own IDs), `S` security/safety defaults the planner adds, `A` assumptions (Section 1).

| ID | Requirement (short) | Brick(s) | Batch |
|---|---|---|---|
| {{R1}} | {{...}} | {{...}} | {{N}} |

---

## 1. Product Summary

- **One sentence**: {{what it is and who it is for}}.
- **Core user flow**:
  1. {{step}}
  2. {{step}}
- **Non-goals**: {{what this project deliberately does not do}}.
- **Constraints**: {{users, devices, languages, budget, hosting}}.

### 1.1 Assumptions

- **A1** {{decision the planner made without the product owner; mark `(unconfirmed)` if nobody could be asked}}

---

## 2. Polylith Workspace & Dependency Specification (Batch 1)

### 2.1 `workspace.edn`
See `spec/polylith-guide.md` Section 2 (`:top-namespace "{{TOP_NS}}"`, `:interface-ns "ifc"`, `:dialects ["clj" "cljs"]`).

### 2.2 Root `deps.edn` Libraries & Aliases
| Alias | Purpose |
|---|---|
| `:dev` | `development/src` + every brick as `:local/root` + shared libraries |
| `:test` | every brick's `test` path + `development/test` |
| `:nrepl` | `nrepl.cmdline` without `--port` (writes `.nrepl-port`) |
| `:poly` | `polylith/clj-poly` CLI |
| `:build` | `tools.build` (`clojure -T:build uber`) |
| `:lint` / `:fmt` | clj-kondo and cljfmt (used by `scripts/gate.sh`) |
| `:cljs` | shadow-cljs + UI libraries (only with ClojureScript) |

The skeleton already pins Clojure and the tooling. Product libraries (exact versions, looked up, never guessed): {{list them here; Batch 1 adds them}}.

### 2.3 `package.json` & `shadow-cljs.edn` (only with ClojureScript)
Builds: `:app` (browser) and `:test` (`:node-test`, `:ns-regexp "-test$"`). Scripts: `watch`, `compile`, `release`, `test:cljs`.

### 2.4 `.gitignore`
`.nrepl-port`, `.cpcache/`, `.clj-kondo/.cache/`, `.lsp/.cache/`, `target/`, `.shadow-cljs/`, `node_modules/`, compiled JS output, local data dirs, `scripts/agents.conf`.

---

## 3. Component Contracts (`{{TOP_NS}}.<component>.ifc`)

<!-- One subsection per brick. Template: -->

### 3.1 `components/{{name}}` (`.cljc` — Batch {{N}})
Namespace: `{{TOP_NS}}.{{name}}.ifc`

{{One paragraph: responsibility and why it is a separate brick.}}

- `({{fn}} {{args}})` -> {{return shape}}. {{Edge cases: nil, empty, invalid, limits.}}
- `({{fn}} {{args}})` -> {{return shape}}.
- Errors: {{error keys / exceptions and when}}.
- Schemas (if Malli is used): {{schema names exposed through ifc}}.

---

## 4. Bases & Projects

### 4.1 `bases/{{name}}` (Batch {{N}})
- Routes / entry points: {{list}}.
- Wiring: which component `ifc` functions each entry point calls.

### 4.2 `projects/{{name}}`
- Bricks bundled: {{list}}. Runs as: `java -jar target/{{name}}/{{PROJECT_NAME}}.jar -m {{main-ns}}`.
- Configuration (environment variables): {{name — meaning — default}}.

---

## 5. UI/UX Design System (if any)

- `:root` tokens: {{colors, radii, borders, shadows, fonts}}.
- Screen budget and wireframes: {{ASCII wireframes per screen at the target phone size}}.

---

## 6. Operations

- Hosting: {{where and how; see extras/deploy-ec2 in the template for one option}}.
- Data that must survive restarts and how it is backed up: {{...}}.
