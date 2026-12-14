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
├── shadow-cljs.edn            ; Reads source paths from deps.edn (:deps {:aliases [:dev :cljs :test]}); output -> bases/api-server/resources/public/js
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
- A library a brick uses goes in **that brick's own `deps.edn`**; root `deps.edn` and every project get it transitively through the brick's `:local/root`. Only tooling and development-only libraries go directly under `:dev`.
- Put every brick's `:local/root` under `:aliases -> :dev -> :extra-deps`:
  ```clojure
  {{TOP_NS}}/example    {:local/root "components/example"}
  {{TOP_NS}}/api-server {:local/root "bases/api-server"}
  ```
- Under `:aliases -> :test -> :extra-paths`, list `"development/test"` and every brick's `"components/<name>/test"` / `"bases/<name>/test"` so both `poly test` and the live nREPL see the tests.
- `shadow-cljs.edn` uses `{:deps {:aliases [:dev :cljs :test]} ...}` so shadow-cljs inherits every source and test path from `deps.edn`.

**Where the browser app lives (convention)**: the SPA's code is the `web-app` base; the server is the `api-server` base. Everything the browser downloads sits in `bases/api-server/resources/public/`: `index.html`, `css/style.css`, and the shadow-cljs output `js/` (gitignored, built by `npx shadow-cljs release app` before the uberjar). The server project bundles `api-server`, which serves `public/` from the classpath; `web-app` is NOT in the server project.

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

## 6. The Development Lifecycle (`development/src/dev.clj`)

The REPL system is an ordered vector of parts, `[key start-fn stop-fn]`. `start-fn` gets the config map (defaults from `default-config`, overridden by `(dev/start! {...})`) and returns the running value; `stop-fn` gets that value back. Parts start in order and stop in reverse, and a part that fails to start rolls back the ones already started, so the REPL never holds a half-started system.

Wire a base when it exists, e.g. the HTTP server:
```clojure
(ns dev
  (:require [{{TOP_NS}}.api-server.core :as api]))   ; bases may be required from development
(def parts
  [[:store (fn [cfg] ({{TOP_NS}}.store.ifc/open (:data-dir cfg))) {{TOP_NS}}.store.ifc/close!]
   [:http  (fn [cfg] (api/start! (assoc cfg :store (running :store)))) api/stop!]])
```
then `(dev/start!)`, `(dev/running :http)`, `(dev/restart!)`. Tests pass their own `:parts` (see `development/test/dev_test.clj`). If the system grows past a handful of parts with real dependency graphs, switching to Integrant is reasonable; record that choice in `spec/plan.md`.

---

## 7. Swapping Implementations with Profiles (fakes for integrations)

Polylith lets two components implement the **same interface** (same `{{TOP_NS}}.<interface>.ifc` namespace, different component directories), and a **profile** picks one for the development project. Use it whenever a batch depends on something you may not have yet (payment provider, email, third-party API):

```text
components/payment-fake/src/{{TOP_NS_PATH}}/payment/ifc.clj   ; deterministic, no network
components/payment-live/src/{{TOP_NS_PATH}}/payment/ifc.clj   ; the real provider
```
```clojure
;; root deps.edn: profile aliases start with +. Do NOT list these bricks under :dev.
:+default {:extra-deps {{{TOP_NS}}/payment-fake {:local/root "components/payment-fake"}}
           :extra-paths ["components/payment-fake/test"]}
:+live    {:extra-deps {{{TOP_NS}}/payment-live {:local/root "components/payment-live"}}
           :extra-paths ["components/payment-live/test"]}
```
- `workspace.edn` already has `:default-profile-name "default"`, so `poly check` / `poly test` use `+default` automatically; `clojure -M:poly test :all :dev +live` tests the real one.
- Start the nREPL with the profile too: `clojure -M:dev:test:+default:nrepl`.
- Each deployable project (`projects/server/deps.edn`) names the implementation it ships, normally the live one.
- Both implementations must keep identical `ifc` functions and arities; `poly check` reports a mismatch.

---

## 8. Optional: Data Contracts with Malli

If `spec/plan.md` 2.2 lists `metosin/malli`, contracts are data as well as prose:
- Each component keeps its schemas in an internal `{{TOP_NS}}.<name>.schema` namespace and exposes the ones callers need through `ifc` (`(def Item schema/Item)`), so other bricks never require `schema` directly.
- `ifc` tests validate what the public functions return (`(is (m/validate ifc/Item (ifc/add-item ...)))`) and use `malli.generator` to throw many generated inputs at pure functions.
- Bases validate untrusted input with `m/validate` / `m/explain` at the edge and turn errors into the plan's error keys; never let a raw explanation reach users.
- In the dev REPL, `malli.dev/start!` instruments functions that carry `:malli/schema` metadata, catching contract drift between bricks during TDD.

Without Malli, keep the contracts precise in `spec/plan.md` and test them in each `ifc_test`.

---

## 9. Common Pitfalls

- **The first `.cljs` file under `bases/` turns on ClojureScript compilation in the gate**, which needs the `:app` build's `:init-fn` (`{{TOP_NS}}.web-app.core/init!`) to exist. Batch 1 creates that stub; never add browser code before it exists.

- **Advanced compilation renames JS properties** you access on untyped objects. Add `^js` hints on interop locals (e.g. `(when-let [^js session (.-audioSession js/navigator)] ...)`) and grep the release bundle for the property name when in doubt.
- **`.cljs`-only bricks** cannot be tested on the JVM: keep their pure logic in a `.cljc` model namespace (tested by `poly test` via the development project) and test the engine with `npm run test:cljs` against fakes of the browser API.
- **A brick missing from a project's `deps.edn`** passes in the dev REPL but fails in the built artifact: build and smoke-run the jar (`clojure -T:build uber`, then `java -jar ...`).
