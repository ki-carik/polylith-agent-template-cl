# Polylith Guide for Clojure + ClojureScript (`{{TOP_NS}}` Workspace)

The Polylith conventions this workspace follows (from `polylith/clj-poly` practice, including ClojureScript).

---

## 1. Workspace Layout

```text
{{PROJECT_NAME}}/
├── workspace.edn              ; Polylith metadata (:top-namespace "{{TOP_NS}}", :interface-ns "ifc", :dialects ["clj" "cljs"])
├── deps.edn                   ; Root development workspace (:dev, :test, :nrepl, :poly, :build, :lint, :fmt, :cljs aliases)
├── build.clj                  ; tools.build uberjar for a project (clojure -T:build uber)
├── package.json               ; NPM deps + shadow-cljs scripts (only if the workspace has ClojureScript)
├── shadow-cljs.edn            ; Reads source paths from deps.edn (:deps {:aliases [:dev :cljs :test]})
├── .clj-kondo/config.edn      ; Lint rules; library configs are imported into .clj-kondo/imports
├── .cljfmt.edn                ; Formatting rules (checked by the gate)
├── .github/workflows/ci.yml   ; Runs scripts/gate.sh --release on every push
├── scripts/gate.sh            ; The Clean-Room Pre-Commit Gate (one command)
├── development/
│   ├── src/dev.clj            ; REPL lifecycle: ordered parts [key start-fn stop-fn]; (start!) (stop!) (restart!) (status)
│   └── test/                  ; Workspace-level tests (e2e helpers, dev smoke)
├── components/                ; Reusable single-responsibility building blocks
│   └── <name>/                ; deps.edn, src/{{TOP_NS_PATH}}/<name>/{ifc,core}.clj[cs], test/...
├── bases/                     ; Thin entry points (HTTP/WebSocket server, SPA, CLI)
│   └── <name>/
└── projects/                  ; Deployable artifacts (one deps.edn each)
    └── server/
```

---

## 2. Why `:interface-ns "ifc"` and `:dialects ["clj" "cljs"]`?

1. **`:interface-ns "ifc"`**: `interface` is a reserved word in JavaScript. A ClojureScript namespace `{{TOP_NS}}.x.interface` compiles to a JS property named `interface` and breaks the Closure Compiler. `ifc` works across `.clj`, `.cljc` and `.cljs`.
2. **`:dialects ["clj" "cljs"]`**: by default `clj-poly` only scans `.clj`/`.cljc`. Declaring both makes `poly check` and `poly info` also parse `.cljs` bricks and enforce dependency rules across the full stack.

**Dotted top namespaces** (e.g. `com.acme`) work too: namespaces read `com.acme.<brick>.ifc`, the source path is `src/com/acme/<brick>/ifc.cljc` (each dot becomes a folder), and brick lib names in `deps.edn` are `com.acme/<brick>`.

### Reference `workspace.edn`
```clojure
{:top-namespace "{{TOP_NS}}"
 :interface-ns "ifc"
 :default-profile-name "default"
 :dialects ["clj" "cljs"]
 :compact-views #{}
 :vcs {:name "git"
       :auto-add false}
 :tag-patterns {:stable "stable-*"
                :release "v[0-9]*"}
 :projects {"development" {:alias "dev"}
            "server" {:alias "server"}}}
```

---

## 3. Anatomy of a Polylith Component

```text
components/<name>/
├── deps.edn
├── src/{{TOP_NS_PATH}}/<name>/
│   ├── ifc.cljc       ; Public interface ONLY (thin delegation + docstrings)
│   └── core.cljc      ; Internal implementation (private to this component)
└── test/{{TOP_NS_PATH}}/<name>/
    └── ifc_test.cljc  ; Unit tests exercising {{TOP_NS}}.<name>.ifc
```

### Component `deps.edn` Pattern
```clojure
{:paths ["src"]          ; add "resources" only if the brick has a resources/ dir
 :deps {}
 :aliases {:test {:extra-paths ["test"]
                  :extra-deps {}}}}
```

### Thin Interface (`ifc`) Delegation Pattern
**Good**:
```clojure
(ns {{TOP_NS}}.example.ifc
  (:require [{{TOP_NS}}.example.core :as core]))

(defn plan-limits
  "Returns the limit map {:max-users :max-items} for `tier` (:free or :premium)."
  [tier]
  (core/plan-limits tier))
```

**Forbidden**:
- Implementation logic inside `ifc`.
- Requiring `{{TOP_NS}}.example.core` from another brick (breaks encapsulation; `poly check` fails).

---

## 4. Wiring Bricks in Root `deps.edn` & `projects/<name>/deps.edn`

In root `deps.edn`:
- Put shared external libraries and every brick's `:local/root` under `:aliases -> :dev -> :extra-deps`:
  ```clojure
  {{TOP_NS}}/example    {:local/root "components/example"}
  {{TOP_NS}}/api-server {:local/root "bases/api-server"}
  ```
- Under `:aliases -> :test -> :extra-paths`, list `"development/test"` and every brick's `"components/<name>/test"` / `"bases/<name>/test"` so both `poly test` and the live nREPL see the tests.
- In `shadow-cljs.edn`, set `{:deps {:aliases [:dev :cljs]} ...}` so shadow-cljs inherits all source paths from `deps.edn`.

In `projects/<name>/deps.edn`: list only the bricks that artifact needs, as `:local/root "../../components/<name>"`. Paths resolve relative to the project dir, which is why `build.clj` wraps `create-basis` in `b/with-project-root`.

**After any `deps.edn` change, restart the nREPL** (AGENTS.md 3.1 Classpath Refresh Rule).

---

## 5. Essential `poly` CLI Commands

| Command | Purpose |
|---|---|
| `scripts/gate.sh [--release]` | The whole gate: everything below that applies, plus lint, format and ClojureScript checks. |
| `clojure -M:poly check` | Validates structure, `ifc` usage, missing deps and cycles. Must exit 0 for every batch. |
| `clojure -M:poly info` | Table of bases, components, projects and change status. |
| `clojure -M:poly deps` | Component-to-component dependency matrix. |
| `clojure -M:poly libs` | Library versions across bricks and projects. |
| `clojure -M:poly test :all :dev` | All JVM and `.cljc` tests, including the development project (where `.cljc` models of `.cljs`-only bricks are tested). Plain `poly test` runs only what changed since the last stable tag. |
| `clojure -M:poly test :all :dev brick:a:b` | Only the named bricks. |

---

## 6. Common Pitfalls

- **Advanced compilation renames JS properties** you access on untyped objects. Add `^js` hints on interop locals (e.g. `(when-let [^js session (.-audioSession js/navigator)] ...)`) and grep the release bundle for the property name when in doubt.
- **`.cljs`-only bricks** cannot be tested on the JVM: keep their pure logic in a `.cljc` model namespace (tested by `poly test` via the development project) and test the engine with `npm run test:cljs` against fakes of the browser API.
- **A brick missing from a project's `deps.edn`** passes in the dev REPL but fails in the built artifact: build and smoke-run the jar (`clojure -T:build uber`, then `java -jar ...`).
