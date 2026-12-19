# {{PROJECT_NAME}} — Technical Specification (`spec/plan.md`)

The single source of truth for what is built. Batches in `spec/batches.md` point at sections of this file; executors implement them and reviewers verify against them. Keep each contract precise enough to test: names, lambda lists, return values, limits, conditions.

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

### 2.1 `workspace.sexp`
See `spec/polylith-guide.md` Section 2 (`:top-package "{{top_ns}}"`, `:interface "ifc"`, `:lisps`, the Lisps chosen by `scripts/init.sh`: see `workspace.sexp`).

### 2.2 Libraries (Quicklisp project and system)
Libraries are pinned with Qlot: `qlfile` lists Quicklisp projects, `qlfile.lock` pins their exact versions, and `qlot install` fetches them into `.qlot/` (scripts load `.qlot/setup.lisp` themselves; no init files). Each brick lists the ASDF systems it uses in its `.asd` `:depends-on`. Product libraries (Quicklisp project, the system name it provides, and the pinned version — looked up, never guessed): {{list them here; Batch 1 adds them to qlfile, runs qlot install, and commits qlfile.lock}}.

### 2.3 Lisp versions
`.lisp-versions` pins the SBCL and ECL versions (`scripts/gate.sh` checks those in `:lisps`; CI installs both). {{Lisp versions to pin, if different from the skeleton}}.

### 2.4 ASDF systems
Every brick is one ASDF system named `{{top_ns}}.<brick>` (lowercase, top package included) declared in `components/<brick>/{{top_ns}}.<brick>.asd`. A component exposes `{{top_ns}}.<brick>.ifc`; bases have no `ifc` package; `projects/<name>/{{top_ns}}.projects.<name>.asd` lists the bricks a binary ships and builds it with `asdf:make` (SBCL).

### 2.5 `.gitignore`
`.qlot/`, `*.fasl`, `*.fas`, `target/`, `.swank-port`, `.swank-pid`, `projects/*/bin/`, local data dirs, `scripts/agents.conf`, `.commandcode/`.

---

## 3. Component Contracts (`{{top_ns}}.<component>.ifc`)

<!-- One subsection per brick. Template: -->

### 3.1 `components/{{name}}` (Batch {{N}})
Package: `{{top_ns}}.{{name}}.ifc` (system `{{top_ns}}.{{name}}`)

{{One paragraph: responsibility and why it is a separate brick.}}

- `({{fn}} {{args}})` -> {{return shape}}. {{Edge cases: nil, empty, invalid, limits.}}
- `({{fn}} {{args}})` -> {{return shape}}.
- Errors / conditions: {{condition names, slots and when they are signalled}}.
- Contracts (check-type / conditions / CLOS): {{exposed classes, generic functions and symbols}}.

---

## 4. Bases & Projects

### 4.1 `bases/{{name}}` (Batch {{N}})
- Routes / entry points: {{list}}.
- Wiring: which component `ifc` functions each entry point calls. Bases have no `ifc` package.

### 4.2 `projects/{{name}}`
- Bricks bundled: {{list}}.
- Binary: `projects/{{name}}/bin/{{binary}}`, built by `asdf:make` on SBCL (`scripts/gate.sh --release`); entry point `{{top_ns}}.{{base}}.core:main`.
- Configuration (environment variables): {{name — meaning — default}}.

---

## 5. UI/UX Design System (if any)

- Design tokens in `bases/{{web}}/static/css/style.css` (`:root` custom properties): {{colors, radii, borders, shadows, fonts}}. Plain JS/HTML/CSS, no build step.
- Screen budget and wireframes: {{ASCII wireframes per screen at the target phone size}}.

---

## 6. Operations

- Hosting: {{where and how; extras/deploy-ec2 is one option: one EC2 instance running the server project's SBCL binary}}.
- Data that must survive restarts and how it is backed up: {{...}}.
