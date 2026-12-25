# Polylith Guide for Common Lisp (`{{top_ns}}` Workspace)

The Polylith conventions this workspace follows, on the Lisps in `:lisps` (SBCL, ECL or both) with ASDF, Qlot and FiveAM. To set up a new project from the template (tools, `scripts/init.sh`, first gate, agents, planning), follow **Getting started, from step 0** in `README.md`; this guide is about how the code is built.

---

## 1. Workspace Layout

```text
{{PROJECT_NAME}}/
├── workspace.sexp                ; Polylith metadata (:top-package "{{top_ns}}", :interface "ifc", :lisps, :projects ("hello-cli"))
├── qlfile                       ; Quicklisp projects every brick may use (fiveam, slime)
├── qlfile.lock                  ; Pinned versions: commit it; `qlot install` fetches into .qlot/
├── .lisp-versions               ; SBCL and ECL versions: CI installs both, the gate checks those in :lisps
├── .gitignore                   ; .qlot/, *.fasl, *.fas, target/, .swank-port, .swank-pid, projects/*/bin/, data/, scripts/agents.conf
├── .github/workflows/ci.yml     ; Runs scripts/gate.sh --release on every push
├── START-HERE.md                ; One page: where the work stands, the next step, what waits for the person
├── scripts/
│   ├── check.sh                 ; Red -> Green loop for one system (each Lisp in :lisps, or --lisp)
│   ├── expand.sh                ; Print a macro call's expansion
│   ├── gate.sh                  ; Clean-Room Pre-Commit Gate
│   ├── lisp.sh                  ; Run one form in a fresh Lisp with .qlot/ and every brick registered
│   ├── poly                     ; check | info | map [brick] | test [:all] [--lisp sbcl|ecl]
│   ├── repl.sh                  ; Swank server for editors (agents do not need it)
│   ├── notify.sh                ; Tell the person at the keyboard that an agent finished or needs them
│   ├── review-pack.sh           ; The one file a reviewer starts from
│   ├── run-batches.sh           ; Run executors and reviewers unattended
│   ├── agent.sh                 ; Map a tier to a headless agent CLI (scripts/agents.conf)
│   ├── lisps.sh                 ; The Lisps in :lisps, as every script reads them
│   ├── init.sh                  ; Fill the template placeholders in a new project
│   ├── template-update.sh       ; Merge later template fixes into this project
│   ├── serve.sh                 ; Build and run the web server at this computer (web bases only)
│   ├── browser/look.mjs         ; Check whole pages in a real browser, at every size (web bases only)
│   ├── browser/cdp.mjs          ; Headless Chromium driver (web bases only)
│   └── lisp/                    ; workspace bootstrap and the poly tool
├── development/                 ; The development project: every brick in one image
│   ├── {{top_ns}}.development.asd ; :depends-on every brick (fakes for external services) + src/dev.lisp
│   ├── src/dev.lisp             ; REPL lifecycle: (start) (stop) (status) (reload)
│   └── test/dev-test.lisp
├── components/                  ; Reusable single-responsibility bricks
│   └── hello/                   ; Reference example: .asd, src/core.lisp, src/ifc.lisp, test/ifc-test.lisp
├── bases/                       ; Thin entry points (CLI, HTTP server, ...); no ifc package
│   └── hello-cli/
├── projects/                    ; Deployable artifacts: each .asd builds one binary
│   └── hello-cli/
├── docs/                        ; PRD template and the real-browser checklist (web bases only)
└── extras/                      ; Optional: web/ (web server base), settings/ (settings from the environment), storage/ (data in SQLite), fetch/ (component that opens outside addresses), deploy-ec2/ (deploy kit)
```

Every script starts a fresh Lisp through `scripts/lisp.sh`, loads `.qlot/setup.lisp` itself and registers only this workspace's bricks (`.asd` files under `components/`, `bases/`, `development/`, `projects/`). No init files (`~/.sbclrc`, `~/.eclrc`) or global source registries (`~/quicklisp`, `~/common-lisp`) are read, so the result does not depend on the machine's Lisp setup.

---

## 2. `workspace.sexp`, `ifc`, and Lowercase System Names

Reference `workspace.sexp`:

```lisp
(:top-package "{{top_ns}}"
 :interface "ifc"
 :lisps ("sbcl" "ecl")
 :tag-patterns (:stable "stable-*" :release "v[0-9]*")
 :projects ("hello-cli"))
```

- **`:top-package`** is the prefix every ASDF system name and package carries: system `{{top_ns}}.<brick>`, packages `{{top_ns}}.<brick>.core`, `{{top_ns}}.<brick>.ifc` and `{{top_ns}}.<brick>.ifc-test`.
- **`:interface "ifc"`** names each component's public API package. `src/ifc.lisp` holds only a `defpackage` that imports symbols from core and exports them; there are no wrapper functions, so classes and generic functions are the same symbols in every brick and CLOS methods dispatch across brick boundaries.
- **`:lisps`** lists the implementations every brick must compile and pass its tests on: `("sbcl" "ecl")`, `("sbcl")` or `("ecl")`, chosen by `scripts/init.sh`. `check.sh`, `poly test` and the gate run on each; `poly`, `expand.sh` and `repl.sh` run on the first. `.lisp-versions` pins the versions.
- **System names are lowercase and carry the top package** (`{{top_ns}}.hello`); Quicklisp lowercases names. An `.asd` file is named after the primary system it defines: `components/hello/{{top_ns}}.hello.asd` defines `{{top_ns}}.hello` and `{{top_ns}}.hello/test`.
- **Dotted top packages** (`com.acme`) work too: systems read `com.acme.<brick>`, packages `com.acme.<brick>.ifc`, and `.asd` files `com.acme.<brick>.asd`.

---

## 3. Anatomy of a Polylith Component

```text
components/<name>/
├── {{top_ns}}.<name>.asd       ; system {{top_ns}}.<name> and its test system {{top_ns}}.<name>/test
├── src/
│   ├── core.lisp               ; package {{top_ns}}.<name>.core — implementation (private to the brick)
│   └── ifc.lisp                ; package {{top_ns}}.<name>.ifc — public API, only re-exports core symbols
└── test/
    └── ifc-test.lisp           ; package {{top_ns}}.<name>.ifc-test — FiveAM suite :{{top_ns}}.<name>
```

The `hello` component is the reference example to copy.

`components/hello/{{top_ns}}.hello.asd`:

```lisp
;;;; Reference component: copy this layout for every new component.
;;;; src/core.lisp holds the code; src/ifc.lisp is only the defpackage that
;;;; re-exports the public symbols. Other bricks use {{top_ns}}.hello.ifc only.

(defsystem "{{top_ns}}.hello"
  :description "Greets a person by name."
  :pathname "src/"
  :serial t
  :components ((:file "core")
               (:file "ifc"))
  :in-order-to ((test-op (test-op "{{top_ns}}.hello/test"))))

(defsystem "{{top_ns}}.hello/test"
  :description "Tests of the public API of {{top_ns}}.hello."
  :depends-on ("{{top_ns}}.hello" "fiveam")
  :pathname "test/"
  :components ((:file "ifc-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.hello)
               (error "Tests of {{top_ns}}.hello failed."))))
```

`components/hello/src/core.lisp`:

```lisp
(defpackage #:{{top_ns}}.hello.core
  (:use #:cl)
  (:documentation "Implementation of the hello component. Other bricks never use
this package: they use {{top_ns}}.hello.ifc."))

(in-package #:{{top_ns}}.hello.core)

(defparameter *blank* '(#\Space #\Tab #\Newline #\Return #\Page)
  "Characters trimmed from both ends of a name.")

(defun greet (name)
  "Return \"Hello, NAME!\" for NAME (a string or NIL), trimmed of surrounding
whitespace; a NIL or blank NAME greets the world. Signals TYPE-ERROR for any
other NAME."
  (check-type name (or null string))
  (let ((trimmed (and name (string-trim *blank* name))))
    (format nil "Hello, ~a!"
            (if (or (null trimmed) (string= trimmed "")) "world" trimmed))))
```

`components/hello/src/ifc.lisp`:

```lisp
(defpackage #:{{top_ns}}.hello.ifc
  (:use)
  (:documentation "Public API of the hello component: the only package other
bricks may use. It holds no code; it re-exports symbols defined in core.")
  (:import-from #:{{top_ns}}.hello.core
                #:greet)
  (:export #:greet))
```

`components/hello/test/ifc-test.lisp`:

```lisp
(defpackage #:{{top_ns}}.hello.ifc-test
  (:use #:cl #:fiveam)
  (:local-nicknames (#:hello #:{{top_ns}}.hello.ifc)))

(in-package #:{{top_ns}}.hello.ifc-test)

(def-suite :{{top_ns}}.hello :description "Public API of the hello component.")
(in-suite :{{top_ns}}.hello)

(test greet-names-the-person
  (is (string= "Hello, Ada!" (hello:greet "Ada"))))

(test greet-trims-surrounding-whitespace
  (is (string= "Hello, Ada!" (hello:greet (format nil " Ada~c " #\Tab)))))

(test greet-falls-back-to-world
  (is (string= "Hello, world!" (hello:greet nil)))
  (is (string= "Hello, world!" (hello:greet "")))
  (is (string= "Hello, world!" (hello:greet "   "))))

(test greet-rejects-non-strings
  (signals type-error (hello:greet 42)))
```

**Good** `ifc.lisp`: only `defpackage`, with `:use` empty and `:import-from` core, and `:export` of the public symbols. **Forbidden**: implementation logic in `ifc.lisp`; wrapper functions that forward to core (they break CLOS generic-function and class identity across bricks); any other brick using `{{top_ns}}.<name>.core` or the `::` reader syntax.

---

## 4. Wiring Bricks: ASDF Systems, Bases, Projects, Development, Libraries

### Component and test systems
Each brick's `.asd` declares its primary system and its `<system>/test` system as above. External libraries go in `:depends-on` by ASDF system name; test-only libraries (such as `fiveam`) go only in the test system. Keep the `(unless ... (error ...))` in the test system's `:perform`: `fiveam:run!` only returns NIL when a test fails, so without it `(asdf:test-system "{{top_ns}}.<brick>")` succeeds, and a script or CI that calls it exits 0, with failing tests. (`scripts/check.sh` runs the suite itself and does not depend on it.) A brick that calls another component lists that component's system in `:depends-on` and uses its `.ifc` package in code, e.g. `(:local-nicknames (#:hello #:{{top_ns}}.hello.ifc))`.

### Bases
A base is a thin entry point (CLI, HTTP server) that wires transport to component `ifc` packages. Bases have no `ifc` package: nothing depends on a base. `bases/hello-cli/{{top_ns}}.hello-cli.asd`:

```lisp
;;;; Reference base: a thin entry point that wires a transport (here the command
;;;; line) to component ifc packages. Bases have no ifc: nothing depends on a base.

(defsystem "{{top_ns}}.hello-cli"
  :description "Command-line entry point: prints a greeting."
  :depends-on ("{{top_ns}}.hello")
  :pathname "src/"
  :components ((:file "core"))
  :in-order-to ((test-op (test-op "{{top_ns}}.hello-cli/test"))))

(defsystem "{{top_ns}}.hello-cli/test"
  :description "Tests of the hello-cli base."
  :depends-on ("{{top_ns}}.hello-cli" "fiveam")
  :pathname "test/"
  :components ((:file "core-test"))
  :perform (test-op (o c)
             (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.hello-cli)
               (error "Tests of {{top_ns}}.hello-cli failed."))))
```

Its code (`bases/hello-cli/src/core.lisp`) exports `run` and `main` and calls only `hello:greet` through the `{{top_ns}}.hello.ifc` package. `main` calls `(uiop:quit (run (uiop:command-line-arguments)))`.

### Projects
A project builds one deployable binary from a base and the components it ships. `projects/hello-cli/{{top_ns}}.projects.hello-cli.asd`:

```lisp
;;;; Deployable project: a base plus the components it needs, built into one
;;;; binary by `scripts/gate.sh --release` (asdf:make, on SBCL).
;;;; Add a component's live implementation here; development/ uses the fakes.

(defsystem "{{top_ns}}.projects.hello-cli"
  :description "The hello-cli binary."
  :depends-on ("{{top_ns}}.hello-cli")
  :build-operation "program-op"
  :build-pathname "bin/hello-cli"
  :entry-point "{{top_ns}}.hello-cli.core:main")
```

List only the bricks the artifact needs (and the live implementation, never the fake, for external services). `scripts/gate.sh --release` (or `scripts/lisp.sh sbcl '(ws:build "{{top_ns}}.projects.hello-cli")'`) runs `asdf:make` and writes `projects/<p>/bin/<binary>`. The gate builds with SBCL when it is in `:lisps`, else with ECL (an ECL binary links `libecl`, so ECL must be installed where it runs). A brick missing from the project's `:depends-on` passes in development but fails in the built binary: build it and smoke-run it.

### Development project
`development/{{top_ns}}.development.asd` depends on every brick, and its test system `{{top_ns}}.development/test` tests `src/dev.lisp` (package `{{top_ns}}.dev`). Add each new brick to `:depends-on`; for an external service depend on its fake implementation, never the live one (Section 7). A brick left out is still tested by `scripts/poly test`, but `(dev:reload)` and the Swank image (`scripts/repl.sh`) never load it, so `poly check` reports it ("development"). A brick that another listed brick loads counts as loaded.

### Libraries (Qlot)
External libraries are pinned with Qlot: `qlfile` lists Quicklisp projects, `qlfile.lock` pins their exact versions, and `qlot install` fetches them into `.qlot/`. Add a library to `qlfile` (not to a brick), run `qlot install`, commit both files, and list the ASDF system name it provides in the brick's `.asd` `:depends-on`. The skeleton pins `fiveam` (tests) and `slime` (Swank for `scripts/repl.sh`). Scripts load `.qlot/setup.lisp` themselves; nothing from `~/quicklisp` or `~/common-lisp` is used.

---

## 5. Commands

| Command | Purpose |
|---|---|
| `scripts/check.sh <system> [--lisp sbcl\|ecl]` | The Red -> Green loop for one system in a fresh image, on each Lisp in `:lisps` (or the one named): loads its dependencies quietly, compiles the system and `<system>/test` from source with every warning and style-warning as a failure, and runs the FiveAM suite `:<system>`. Prints at most 30 problem lines and a summary line per Lisp. A warning names the file it comes from (`STYLE-WARNING: components/hello/src/core.lisp: The variable ACTION is defined but never used.`); an undefined function names only itself, as it is known when all files are compiled: search for its name; full log in `target/check/<lisp>/<system>.log`. Exit 0 only when all passes. Every brick, the dependencies too, is compiled into a new folder under `target/fasls/`, deleted at the end, so a compiled file from before an edit is never used and checks can run side by side; `scripts/gate.sh` and `scripts/poly test` share one such folder between their steps (`WS_FASLS`). The printed `FAIL ...` lines are the Red evidence to record. On SBCL, a brick whose package differs from its `defpackage` when it is defined again (for example after a separate `export`) also fails; put every export in the `defpackage`. Libraries only warn about this, because some do it on purpose. |
| `scripts/expand.sh <system> '<form>' [--package <pkg>] [--all] [--lisp sbcl\|ecl]` | Prints the macro expansion of FORM, read with `*read-eval*` off in PKG (default `<system>.core`; test packages work too). `--all` gives full `macroexpand` instead of `macroexpand-1`. Gensyms print as `#:G123` (shared as `#1=#:G123 ... #1#`), so compare shapes, not names. |
| `scripts/repl.sh start\|port\|stop\|restart` | A Swank server with the development system loaded, for people in an editor (SLIME, SLY, Lem). Free port on 127.0.0.1 written to `.swank-port`, PID in `.swank-pid`; SBCL only. Agents do not need it: they use `scripts/check.sh`. |
| `scripts/poly check` | Validates workspace structure: brick boundaries (other bricks' `.ifc` packages only), no component depends on a base, no dependency cycles, every component `src/ifc.lisp` is one `defpackage`, system names are lowercase under the top package and match their `.asd` file name, each project loads the right providers, `development/` loads every brick, and every brick declares the bricks it uses. The table below lists the rules. Must exit 0 for every batch. |
| `scripts/poly info` | Table of components, bases, projects and change status. |
| `scripts/poly map [brick]` | Prints every component's `ifc` exports with lambda lists and docstrings, without opening the brick's files. |
| `scripts/poly test [:all] [--lisp sbcl\|ecl]` | Runs `check.sh` on the affected systems: bricks changed since the latest `stable-*` tag plus their dependents. It tests all systems with `:all`, when there is no tag, or after a change to `qlfile`, `qlfile.lock`, `.lisp-versions`, `workspace.sexp`, `scripts/check.sh`, `scripts/lisp.sh` or `scripts/lisp/`. By default on each Lisp in `:lisps`; `--lisp` names one. |
| `scripts/gate.sh [--release\|--fix-format]` | The Clean-Room Pre-Commit Gate: `.lisp-versions` check, a warning when `START-HERE.md` is longer than a page, `poly check`, `check.sh ws.poly` and `poly test :all` on each Lisp in `:lisps`, `clfmt` format check (when on PATH), `node --check` on `bases/*/static/**/*.js` (when present), and with `--release` builds every project's binary with SBCL. Logs in `target/gate/`, one line per step in `target/gate/summary.txt`. `--fix-format` runs `clfmt -i` on source files and exits (it fails when clfmt is not on PATH). |
| `scripts/serve.sh` | Web projects: builds the server's binary when a source is newer, and runs it on `PORT` (8080) until Ctrl-C, `kill` or a closed terminal. `SERVER`, `SETTINGS` and `NOTE` at its top are the project's. |
| `node scripts/browser/look.mjs [--langs=en,id] [--cookie=locale] [--widths=...] <address>...` | Web projects: looks at each address at every width, in every language, with and without reduced motion; pictures in `target/look/`. Exit 0: nothing wrong; 1: something is; 2: it could not look. |
| `scripts/lisp.sh <sbcl\|ecl> '<form>'` | Runs one Lisp form in a fresh image with the pinned libraries and every brick registered; reads no init files. Exit 0 when the form returns, 1 when it signals an error. |
| `scripts/notify.sh "<title>" "<message>" [low\|normal\|critical]` | Tells the person at the keyboard an agent finished or needs them (desktop, terminal bell, optional phone push); never fails or blocks. |
| `scripts/review-pack.sh <N> [--spec <dir>] [--prefix <word>]` | Writes `target/review/<prefix>-<N>.md`: the task's Contract, Handoff and Review, the diff since before `feat(<prefix>-N)`, the gate summary and `AGENTS.md` Section 7. |
| `scripts/run-batches.sh <first> [<last>] [--spec <dir>] [--prefix <word>]` | Runs each batch's executor then reviewer unattended via `scripts/agent.sh`, verifies commits, checkboxes and tags, retries/escalates, stops leftover processes and notifies. |
| `scripts/agent.sh "<tier>" "<prompt>"` | Looks up the tier's agent and model in `scripts/agents.conf` (or `$AGENTS_CONF`) and runs it; `self` means the session itself runs the step. |
| `scripts/init.sh <project-name> <top-package>` | Fills `{{PROJECT_NAME}}`, `{{TOP_NS}}`, `{{top_ns}}` and `{{TOP_NS_PATH}}` everywhere except `README.md` and itself, renames files carrying `{{top_ns}}`, creates gitignored `scripts/agents.conf`, and lists remaining placeholders. Safe to re-run. |

### What `poly check` reports, and what to do

Each line reads `<file>:<line>: <rule>: <what is wrong>`, for example `components/cart/src/core.lisp:3: undeclared: uses {{top_ns}}.shop.ifc: add {{top_ns}}.shop to :depends-on of {{top_ns}}.cart`.

| Rule | It means | Do this |
|---|---|---|
| `boundary` | A file uses another brick's `.core` or other internal package. | Use its `.ifc`; export the symbol there if it is meant to be public. |
| `base-dependency` | A component depends on a base. | Move the shared code into a component. |
| `cycle` | Bricks depend on each other in a circle. | Move what both need into a third component. |
| `ifc-shape` | `src/ifc.lisp` is missing or holds more than one `defpackage`. | Move the other forms to `core.lisp`. |
| `system-name` | A system is outside the top package, or its `.asd` file has another name. | Rename the system or the file. |
| `undeclared` | A brick uses a component's `.ifc` that its own `.asd` does not list. It may still compile, because another dependency happens to load that component, and break when that one changes. | Add the system to `:depends-on`: of the brick when `src/` uses it, of its `/test` system when only `test/` does. |
| `development` | `development/` does not load a brick, by itself or through another. | Add it to `development/{{top_ns}}.development.asd`. Live providers are not asked for. |
| `provider` | A deployable project loads a fake, or uses a service without its live provider; or `development/` loads a live one (Section 7). | Depend on `<svc>-live` in `projects/`, on `<svc>-fake` in `development/`. When the line shows a way, such as `({{top_ns}}.shop -> {{top_ns}}.payment-fake)`, the fault is in that brick's `.asd`: it should depend on `<svc>` only. |

What a test system depends on never counts as loaded by a project or by `development/`: neither loads test systems.

---

## 6. The Development Lifecycle (`development/src/dev.lisp`)

`{{top_ns}}.dev` is an ordered list of parts, each `(key start-fn stop-fn)`. `start-fn` receives the config plist and returns the running value (a server, a store, a scheduler); `stop-fn` receives that value.

- `*parts*` — the parts used when `start` is not given `:parts`; empty until a base exists. Wire a base when you add one:
  ```lisp
  (setf dev:*parts*
        (list (list :store (lambda (config) (store:open (getf config :data-dir)))
                           (lambda (value) (store:close value)))
              (list :http  (lambda (config) (http:start (getf config :port)))
                           (lambda (value) (http:stop value)))))
  ```
- `(dev:start &rest options &key parts &allow-other-keys)` — stops any running system, then starts the parts in order. Options override `(dev:default-config)` (`:port` from `$PORT`, else 3000) in the config plist. If a part fails to start, the ones already started are stopped and the error is re-signalled, so the image never holds a half-started system. Returns `(dev:status)`.
- `(dev:stop)` — stops the parts in reverse order; a failing stop is reported and the remaining parts still stop; idempotent. Returns `(dev:status)`.
- `(dev:status)` — `(:running bool :parts (key ...) :config plist)`.
- `(dev:reload)` — recompiles and loads what changed in the development project (`asdf:load-system "{{top_ns}}.development"`).

Tests pass their own `:parts`, e.g. `(dev:start :port 1234 :parts (recording-parts log))` (see `development/test/dev-test.lisp`), and clean up with `unwind-protect`.

---

## 7. Fake vs Live Implementations (external services)

Every external service (payments, email, a third-party API) sits behind a component interface, so batches build and test without credentials. ASDF has no profiles and a brick's `:depends-on` is fixed, so the swap happens through CLOS in three components:

```text
components/payment/        {{top_ns}}.payment       protocol: generic functions, conditions, *provider*
components/payment-fake/   {{top_ns}}.payment-fake  class fake-provider + methods; deterministic, no network
components/payment-live/   {{top_ns}}.payment-live  class live-provider + methods; the real provider
```

- **Protocol** (`{{top_ns}}.payment`): `core.lisp` defines the generic functions (`(defgeneric charge (provider cents) ...)`), the conditions and `(defvar *provider* nil)`; `ifc.lisp` re-exports them. No implementation, no network, no libraries for the provider.
- **Implementations** depend on the protocol system, define their provider class and its methods on the protocol's generic functions, and register themselves as the last form of `core.lisp`: `(setf payment:*provider* (make-instance 'fake-provider))`. Their `ifc.lisp` exports the class. Credentials are read from the environment when the live provider is used, never at load time, so the live system compiles and its tests run without keys.
- **Callers** (components and bases) depend only on `{{top_ns}}.payment` and call `(payment:charge payment:*provider* cents)` through `{{top_ns}}.payment.ifc`, so their code is identical against fake or live. A caller's test system adds `"{{top_ns}}.payment-fake"` to its `:depends-on`.
- **Wiring**: `development/{{top_ns}}.development.asd` depends on `{{top_ns}}.payment-fake`; each deployable project (`projects/<p>/{{top_ns}}.projects.<p>.asd`) depends on `{{top_ns}}.payment-live`. Never load both into one image: the one loaded last would win `*provider*`. `scripts/poly check` reports a wrong provider ("provider", Section 5). It knows a service by its names: a component `<svc>` and a `<svc>-fake` that depends on it, so keep to these names. Until `<svc>-live` is written, a project may use the service without a provider, but may not ship the fake; calls then fail, as `*provider*` is nil.
- Every component keeps its own test system and suite; test the fake and the live provider against the same protocol cases (the live one with the network stubbed or skipped when its keys are absent).
- **Where the shared cases belong**: in the protocol's test folder, `components/payment/test/cases.lisp`, in a package of their own (`payment-cases`) that exports one function, such as `(check-provider provider)`. The test system of each provider loads that file by its path:

  ```lisp
  (defsystem "{{top_ns}}.payment-fake/test"
    :depends-on ("{{top_ns}}.payment-fake" "fiveam")
    :serial t
    :components ((:file "cases" :pathname "../payment/test/cases")
                 (:file "ifc-test" :pathname "test/ifc-test"))
    :perform (test-op (o c)
               (unless (uiop:symbol-call :fiveam :run! :{{top_ns}}.payment-fake)
                 (error "Tests of {{top_ns}}.payment-fake failed."))))
  ```

  Do not make a system `{{top_ns}}.payment/cases` or a package `{{top_ns}}.payment.cases` for them: `scripts/poly check` refuses the first ("system-name") and the second ("boundary"), as only `ifc` may be used from outside a brick.

**Stored data** can be split the same way: a version in memory for development and tests, and the real one in SQLite. `extras/storage/` has the SQLite component and such a store to copy; its guide, `components/db/README.md`, also says when a single component is enough.

An address that a user or another server chose is not such a service: any host can be behind it, your own machine too. Use the component in `extras/fetch/`; its `README.md` says when, how, and what goes wrong otherwise.

---

## 8. Contracts with `check-type`, Conditions and CLOS

Keep the public contract in the code, its docstrings and its tests:

- Validate at the edge with `(check-type arg (or null string))` for types and explicit checks for values, ranges and limits; signal your own conditions (defined with `define-condition`, with slots and `:report`) when a caller can recover or needs a specific error. Tests assert them with `(signals type-error ...)` / `(signals your-condition ...)`.
- Use CLOS where behaviour varies or identity matters: define classes and generic functions in `{{top_ns}}.<brick>.core` and re-export their symbols from `ifc.lisp`. Never put forwarding wrappers in `ifc.lisp`; methods in other bricks dispatch on the same generic function and classes because the symbols are imported, not copied.
- Export only what callers need from `ifc.lisp`; keep helpers internal to `core`. Document every exported symbol: `scripts/poly map` reads docstrings and lambda lists, and other bricks rely on that summary.
- Write tests with FiveAM against `{{top_ns}}.<brick>.ifc` only (`:local-nicknames`), covering nil, empty, wrong type, limits and every condition the contract signals. Never test a brick by requiring another brick's internal package.
- `spec/plan.md` Section 3 states each brick's exported symbols, lambda lists, return shapes, edge cases and conditions; the task file's Contract quotes it.

---

## 9. Common Pitfalls

- **`::` leaks internals.** `(pkg::sym)` reaches a non-exported symbol. Other bricks may use only exported `ifc` symbols (`pkg:sym` or a `:local-nicknames` nickname); `poly check` flags uses of another brick's `.core` or other internal packages.
- **Uppercase or mismatched system names.** Quicklisp and ASDF lowercase system names. Write `{{top_ns}}.hello` in lowercase everywhere (`.asd` file name, `:depends-on`, `scripts/check.sh`, `scripts/poly`), and make the `.asd` file name match its primary system name; `poly check` rejects system names outside the top package or in a differently named file.
- **Forgetting the brick in `development/{{top_ns}}.development.asd`.** New components must be added to its `:depends-on` (the fake implementation for external services); otherwise `(dev:reload)` and the Swank image never load them; `poly check` reports it ("development"). A brick missing from a project's `.asd` works in development but fails in the built binary — build and run the binary.
- **A dependency that works by luck.** `check.sh` passes when a brick uses a component that only another dependency loads. List every component the code uses in the brick's own `:depends-on`; `poly check` reports the missing ones ("undeclared").
- **Extra forms in `ifc.lisp`.** `poly check` requires `src/ifc.lisp` to contain exactly one `(defpackage ...)`. Wrapper functions or helpers belong in `core.lisp`.
- **Unlisted libraries.** Scripts use only `.qlot/setup.lisp`; a library used by a brick must be added to `qlfile`, installed with `qlot install`, and committed with `qlfile.lock`. Add its ASDF system name to the brick's `:depends-on`.
- **SBCL-only code** (when ECL is in `:lisps`). ECL does not report undefined functions at compile time; `scripts/check.sh <system>` runs both Lisps, and both must pass. Guard implementation packages (`sb-*`, `ext:`) with `#+sbcl` / `#+ecl` or use a portable library.
- **Committed build output and leftover processes.** Never commit `target/`, `.qlot/`, `projects/*/bin/`, `*.fasl` or data files. Stop any Swank server, web server or browser you started, by PID or its unique path (`scripts/repl.sh stop`), never by a generic pattern.

---

## 10. Optional: Web Bases

Web is optional and has no build step. Start from the base in `extras/web/` (its `README.md` says how to add it); then `bases/web/README.md` is the guide to routes, JSON, files, limits and tests. When the project has a browser UI, its files are plain JS/HTML/CSS in `bases/<web>/static/` (no bundler, no compiler): design tokens in `bases/<web>/static/css/style.css` `:root` custom properties, pages and scripts next to it. The gate runs `node --check` on `bases/*/static/**/*.js` when any exist. Follow `AGENTS.md` Section 6 and `docs/browser-testing.md` (headless Chromium over CDP) for layout and interaction checks on the release build.
