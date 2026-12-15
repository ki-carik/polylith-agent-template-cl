# Polylith + Agents Workflow Template

A starting kit for Clojure / ClojureScript **Polylith** projects built by AI coding agents in small, reviewed batches: a planner writes the spec, a cheaper model executes each batch with live-nREPL TDD, and a stronger model reviews and fixes it before the next batch starts.

## What is inside

| Path | What it is |
|---|---|
| `workspace.edn`, `deps.edn`, `development/`, `shadow-cljs.edn`, `package.json` | A working, empty Polylith workspace with pinned versions (Clojure 1.12.8, clj-poly 0.3.33, nREPL 1.8.0, shadow-cljs 3.6.0, clj-kondo, cljfmt, tools.build). `development/src/dev.clj` is a small start/stop lifecycle with tests. Passes the gate as soon as it is committed. |
| `scripts/nrepl.sh` | `start` / `port` / `restart` / `stop` this workspace's nREPL (port read from `.nrepl-port`, PID kept), so agents never hardcode a port or kill another project's REPL. |
| `scripts/gate.sh` | The Clean-Room Pre-Commit Gate as one command: `poly check`, `poly test :all :dev`, clj-kondo (library configs imported), cljfmt, and, once there is ClojureScript, shadow compile/release with zero warnings plus `npm run test:cljs`. `--release` also builds every project's jar; `--fix-format` reformats. |
| `.github/workflows/ci.yml` | Runs `scripts/gate.sh --release` on every push and pull request. |
| `.clj-kondo/config.edn`, `.cljfmt.edn` | Lint and format rules the gate enforces. |
| `CLAUDE.md`, `.gemini/settings.json` | Point agents whose default rules file is not `AGENTS.md` at it (an import, and a `context.fileName` setting). |
| `AGENTS.md` | Rules every agent reads first: Polylith invariants (`ifc`, both dialects, brick boundaries), live nREPL TDD with dynamic port discovery, the Clean-Room Pre-Commit Gate, the batch loop, and slots for your product/UI invariants. |
| `spec/polylith-guide.md` | Workspace layout, brick anatomy, `deps.edn` wiring, `poly` commands, the dev lifecycle, profiles for fake/live implementations, optional Malli contracts, common pitfalls. |
| `spec/plan.md` | Spec skeleton: product summary, workspace deps, one contract section per brick, bases/projects, UI, operations. |
| `spec/batches.md` | Batch tracker, tier guide, a complete Batch 1 (check the workspace and pin the product's libraries), and a copyable template for every later batch. |
| `.agents/skills/prd-to-plan/` + `docs/prd-template.md` | `prd-to-plan [prd.md]`: digest a PRD into a requirements-traced `spec/plan.md`, the `AGENTS.md` invariants and every batch with its executor and review prompts. On an existing plan it adds only the new or changed parts as new batches. |
| `.agents/skills/plan-batch/` | `plan-batch <feature>`: plan a change into `spec/plan.md` and add it as the next batch (prompts name real functions; commits `docs(spec): ...`). |
| `.agents/skills/run-batches/` | `run-batches N [M]`: run each batch's executor then reviewer, verify the commits and checkboxes, retry/escalate, clean up leftover processes. |
| `scripts/agent.sh` + `scripts/agents.conf.example` | Maps a tier (`lower-/mid-/higher-tier model`) to a headless agent CLI and model; `self` means "the session running `run-batches` does the step itself, in a subagent if it can start one". |
| `.claude/skills/*` | Symlinks to `.agents/skills/*`, so agents that only scan their own skills folder find the same files. Add one for any other agent that does the same. |
| `scripts/init.sh` | Fills `{{PROJECT_NAME}}` / `{{TOP_NS}}` everywhere except README.md and itself, and lists the remaining placeholders. Safe to re-run. |
| `docs/browser-testing.md` + `scripts/browser/cdp.mjs` | Headless Chromium over CDP (no dependencies): phone viewports, trusted taps, layout/clipping checks, console errors, audio level in dBFS, and how to stop the browser reliably. |
| `build.clj` | `clojure -T:build uber [:project '"name"']` packages `projects/<name>` (default `server`) into one runnable jar, once that project exists. |
| `extras/deploy-ec2/` | Optional: one small EC2 instance + Caddy HTTPS + SSM deploys, with the one-time AWS setup. |

## Using it with any agent

The workflows are plain Markdown in `.agents/skills/<name>/SKILL.md`, in the open `SKILL.md` format (a `name` and `description` header, then instructions). `AGENTS.md` lists them and tells every agent to read the file when you name the workflow, so they work in any agent that reads `AGENTS.md`, with or without its own skill support:

- **Agents with slash commands or skills** that scan `.agents/skills/` or `.claude/skills/`: type `/prd-to-plan`, `/plan-batch add sharing`, `/run-batches 3 5`.
- **Any other agent**: say it in words, e.g. "run the prd-to-plan workflow", "plan-batch: add sharing", "run batches 3 to 5". The agent finds the workflow through `AGENTS.md`.
- **An agent that only scans its own folder** (e.g. `.<tool>/skills/`): add symlinks there the way `.claude/skills/` does, or rely on `AGENTS.md`.
- **An agent whose rules file is not `AGENTS.md`**: point it at `AGENTS.md`, as `CLAUDE.md` and `.gemini/settings.json` do.

`run-batches` sends each step to the headless agent CLI that `scripts/agents.conf` maps its tier to, so one batch can be executed by one tool and reviewed by another. A tier set to `self` is done by the session running the workflow, in a subagent if that agent can start one.

On Windows, clone with symlinks enabled (`git config --global core.symlinks true` plus Developer Mode); otherwise `.claude/skills/` holds plain text files and those agents fall back to `AGENTS.md`.

## Start a new project

```bash
cp -r polylith-agent-template my-project && cd my-project
rm -rf .git && git init
scripts/init.sh my-project myns          # project name + top namespace (see below); creates scripts/agents.conf
$EDITOR scripts/agents.conf               # map tiers to your agent CLIs (or leave all = self)
git add -A && git commit -m "chore: start from polylith agent template"
scripts/gate.sh                           # should pass on the empty workspace
```

poly reads git history, so commit before the first `scripts/gate.sh`. Delete `shadow-cljs.edn` and `package.json` if the project will have no browser code (Batch 1 does this when the plan says so).

### Prerequisites

| Tool | Why | Install |
|---|---|---|
| JDK 21+ | runs Clojure, shadow-cljs 3 and the server | your OS package manager, or [Adoptium Temurin](https://adoptium.net) |
| Clojure CLI | deps, REPL, poly, build | [clojure.org/guides/install_clojure](https://clojure.org/guides/install_clojure) |
| Babashka + bbin | runs the REPL helper tools below | [babashka install](https://github.com/babashka/babashka#installation), then [bbin](https://github.com/babashka/bbin#installation) |
| `clj-nrepl-eval`, `clj-paren-repair` | agents evaluate code in the live nREPL and repair unbalanced parens ([clojure-mcp-light](https://github.com/bhauman/clojure-mcp-light)) | `bbin install https://github.com/bhauman/clojure-mcp-light.git --tag v0.2.3 --as clj-nrepl-eval --main-opts '["-m" "clojure-mcp-light.nrepl-eval"]'` and the same with `--as clj-paren-repair --main-opts '["-m" "clojure-mcp-light.paren-repair"]'` |
| `clj-kondo` (optional) | faster lint; without it the gate uses the `:lint` alias | [clj-kondo install](https://github.com/clj-kondo/clj-kondo/blob/master/doc/install.md) |
| Node 22+ and npm | shadow-cljs and ClojureScript tests | [nodejs.org](https://nodejs.org) or your version manager |
| Chromium | real-browser checks (`docs/browser-testing.md`) | your OS package manager |
| `shellcheck`, AWS CLI (optional) | editing scripts; `extras/deploy-ec2` | OS package manager; [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |

Check: `clojure --version`, `clj-nrepl-eval --help`, `node --version`.

### Project name vs top namespace

`scripts/init.sh <project-name> <top-namespace>` takes two different names:

- **`<top-namespace>`** is the Clojure prefix of all your code: every brick's namespace and source folder starts with it, and it is the `:top-namespace` in `workspace.edn`. You type it in every `ns` form, so keep it short: the product or company name (`acme`), or a dotted name (`com.acme`). Each dot becomes a folder (`src/com/acme/...`).
- **`<project-name>`** is the app's name outside the code: the jar (`target/server/<project-name>.jar`), the systemd service, Linux user and `/var/lib/<project-name>`, the AWS resources of the deploy kit (instance Name tag, bucket `<project-name>-deploy-<account>`, settings under `/<project-name>/`), and the titles in `AGENTS.md` and the spec files.

Rules `init.sh` enforces:

| Name | Allowed | Examples |
|---|---|---|
| project name | lowercase letters, digits and dashes, starting with a letter | `todo-app`, `acme-shop` |
| top namespace | one or more dot-separated parts of lowercase letters and digits, each starting with a letter (no dashes: they become `_` in folder names) | `acme`, `com.acme` |

Also avoid namespaces that already exist (`clojure`, `java`, `js`) and JavaScript reserved words (`class`, `default`, `new`, `interface`), which break the ClojureScript build. Pick the namespace once: renaming it later touches every file and folder.

Example, `scripts/init.sh todo-app com.acme`, after a few batches. `todo-app` shows up in files, services and AWS; `com.acme` only in code:

```text
todo-app/                                   ← your folder (any name)
├── workspace.edn                           :top-namespace "com.acme"
├── deps.edn                                com.acme/todo {:local/root "components/todo"}
├── build.clj                               → target/server/todo-app.jar
├── AGENTS.md                               "# AGENTS.md — todo-app"
├── components/
│   ├── todo/                               ← component name (chosen while planning)
│   │   ├── deps.edn
│   │   ├── src/com/acme/todo/
│   │   │   ├── ifc.cljc                    (ns com.acme.todo.ifc)    ← public API
│   │   │   └── core.cljc                   (ns com.acme.todo.core)   ← private logic
│   │   └── test/com/acme/todo/
│   │       └── ifc_test.cljc               (ns com.acme.todo.ifc-test)
│   └── user/
│       └── src/com/acme/user/ifc.clj       (ns com.acme.user.ifc)
├── bases/
│   ├── api-server/
│   │   └── src/com/acme/api_server/core.clj  (ns com.acme.api-server.core)  ← dash in ns = _ in file
│   └── web-app/
│       └── src/com/acme/web_app/core.cljs    (ns com.acme.web-app.core)
├── projects/
│   └── server/deps.edn                     bundles com.acme/todo, com.acme/api-server, ...
└── extras/deploy-ec2/                      instance Name=todo-app, bucket todo-app-deploy-<acct>,
                                            settings /todo-app/..., /opt/todo-app/todo-app.jar,
                                            systemd unit todo-app.service, user todo-app
```

With `scripts/init.sh todo-app acme` everything is the same, except the code reads `acme.todo.ifc`, folders are `src/acme/todo/`, and brick lib names are `acme/todo`.

Component and base names (`todo`, `user`, `api-server`) are not set by `init.sh`: `/prd-to-plan` chooses them while planning, and they may contain dashes (a dash in a namespace becomes `_` in the file path, as usual in Clojure).

## The loop

1. **Plan**: copy `docs/prd-template.md` to `prd.md` and fill it in (plain words; numbered requirements help). Then, with your strongest model, run `/prd-to-plan`. It reads the PRD, asks only about decisions that change scope, cost or behaviour (and records the rest as assumptions), designs the bricks, pins library versions, writes `spec/plan.md` with a requirements-to-batch table, fills `AGENTS.md` Sections 4 and 6, writes every batch, and commits `docs(spec): ...`. You can also plan by hand from the skeletons.
2. **Run**: `/run-batches 1 5` executes and reviews batches 1-5 in order. Each executor works test-first against a live nREPL, passes the gate, ticks `Executed`, writes notes for the reviewer and commits `feat(batch-N)`. Each reviewer attacks the diff, fixes what it finds, ticks `Reviewed` and commits `review(batch-N)`.
3. **Change something later**: for one feature, `/plan-batch make the theme picker matter in play`; for a revised PRD, edit `prd.md` and run `/prd-to-plan` again (it only adds batches for what changed). Then `/run-batches N [M]`.

Batches never push or deploy; you do that after reading the reports.

## Lessons baked in

- **Reviews pay for themselves.** Reviewers regularly found real defects in green batches: a rate limit bypassable with one header, state changed in memory when the disk write failed, labels clipped at 360px, music too quiet for phone speakers.
- **Test in a real browser, on the release build, at 320-430px, in every language.** Unit tests did not catch any of the UI bugs above.
- **Ask for proof of Red.** One commit per batch hides whether tests came first, so executors record each new test's failing output in their notes and reviewers check it (and break the code to confirm when it is missing). A test that never failed proves nothing.
- **Name things exactly in prompts.** Prompts that list the files, functions and edge cases to read and test produced far better batches than prompts that describe intent.
- **Executors can run out of turns right before committing**: `/run-batches` detects a ticked box without a commit and re-runs once.
- **Leftover processes** (nREPLs, dev servers, headless browsers) pile up unless every step stops what it started, by PID or by a unique path, never by a pattern that can match its own shell.
- **Fake what you do not have yet.** An integration without credentials blocked a whole batch in an earlier project. Put each external service behind a component interface with a fake implementation chosen by the `+default` profile; only the live implementation waits for keys.
- **Headless agents run unattended** with your user's rights (see `scripts/agents.conf.example`): use them only in repos you trust and without production credentials in the environment.
- **Repo files never name AI vendors or models**: they say tiers; the mapping lives in the gitignored `scripts/agents.conf`.
