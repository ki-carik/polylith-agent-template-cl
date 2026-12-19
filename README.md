# Polylith + Agents Workflow Template

A starting kit for Common Lisp **Polylith** projects built by AI coding agents in small, reviewed batches: a planner writes the spec, a cheaper model executes each batch test-first with `scripts/check.sh`, and a stronger model reviews and fixes it before the next batch starts.

## What is inside

| Path | What it is |
|---|---|
| `workspace.sexp`, `qlfile`, `qlfile.lock`, `.lisp-versions`, `development/`, `projects/` | A working, empty Polylith workspace on SBCL and ECL with pinned libraries (FiveAM, SLIME/Swank) and the `hello` reference bricks. `development/src/dev.lisp` is a small start/stop lifecycle with tests. Passes the gate as soon as it is committed. |
| `scripts/check.sh` | The Red -> Green loop for one system in a fresh Lisp (SBCL, or `--lisp ecl`): strict compile with warnings as failures, one line per failure, full log in `target/check/`. |
| `scripts/poly` | Workspace tool: `check`, `info`, `map [brick]`, `test [:all] [--lisp ecl]` — brick boundaries and structure, public API summary, and tests on SBCL and ECL. |
| `scripts/gate.sh` | The Clean-Room Pre-Commit Gate as one command: versions, `poly check`, `poly test :all` on SBCL and ECL, lint and format when present, static JS syntax check, and `--release` builds every project's binary; `--fix-format` reformats. |
| `scripts/expand.sh` | Prints a macro call's expansion before and after writing the macro. |
| `scripts/lisp.sh` | Runs one form in a fresh Lisp with the libraries from `.qlot/` and every brick registered; no init files are read. |
| `scripts/repl.sh` | A Swank server with the development system loaded, for editors (`start` / `port` / `stop` / `restart`, free port, PID kept). Agents do not need it: they use `check.sh`. |
| `scripts/notify.sh`, `scripts/review-pack.sh`, `scripts/run-batches.sh` | Batch-run helpers: desktop/phone notifications, the reviewer's single-file pack, and the unattended execute-then-review loop. |
| `.github/workflows/ci.yml` | Runs `scripts/gate.sh --release` on every push and pull request. |
| `CLAUDE.md`, `.gemini/settings.json`, `.claude/settings.json` | Point agents whose default rules file is not `AGENTS.md` at it (an import, a `context.fileName` setting, and notification hooks). |
| `AGENTS.md` | Rules every agent reads first: Polylith invariants (`ifc` re-exports, SBCL and ECL, brick boundaries), Red -> Green -> Refactor with `check.sh`, the Clean-Room Pre-Commit Gate, the batch loop, and slots for your product/UI invariants. |
| `spec/polylith-guide.md` | Workspace layout, brick anatomy with the `hello` files quoted, `.asd` patterns, `poly` commands, the dev lifecycle, fake vs live systems, contracts with `check-type`/conditions/CLOS, common pitfalls. |
| `spec/plan.md` | Spec skeleton: product summary, workspace libraries and Lisp versions, one contract section per brick, bases/projects, UI, operations. |
| `spec/batches.md` | Batch tracker, tier guide, a complete Batch 1 (check the workspace and pin the product's libraries), and a copyable template for every later batch. |
| `.agents/skills/prd-to-plan/` + `docs/prd-template.md` | `prd-to-plan [prd.md]`: digest a PRD into a requirements-traced `spec/plan.md`, the `AGENTS.md` invariants and every batch with its executor and review prompts. On an existing plan it adds only the new or changed parts as new batches. |
| `.agents/skills/plan-batch/` | `plan-batch <feature>`: plan a change into `spec/plan.md` and add it as the next batch (prompts name real functions; commits `docs(spec): ...`). |
| `.agents/skills/run-batches/` | `run-batches N [M]`: run each batch's executor then reviewer, verify the commits and checkboxes, retry/escalate, clean up leftover processes. |
| `scripts/agent.sh` + `scripts/agents.conf.example` | Maps a tier (`lower-/mid-/higher-tier model`) to a headless agent CLI and model; `self` means "the session running `run-batches` does the step itself, in a subagent if it can start one". |
| `.claude/skills/*` | Symlinks to `.agents/skills/*`, so agents that only scan their own skills folder find the same files. Add one for any other agent that does the same. |
| `scripts/init.sh` | Fills `{{PROJECT_NAME}}` / `{{TOP_NS}}` / `{{top_ns}}` everywhere except `README.md` and itself, renames `.asd` files carrying `{{top_ns}}`, creates `scripts/agents.conf`, and lists the remaining placeholders. Safe to re-run. |
| `docs/browser-testing.md` + `scripts/browser/cdp.mjs` | Headless Chromium over CDP (no dependencies): phone viewports, trusted taps, layout/clipping checks, console errors, audio level in dBFS, and how to stop the browser reliably. Needed only when the project has a web base. |
| `extras/deploy-ec2/` | Optional: one small EC2 instance + Caddy HTTPS + SSM deploys, with the one-time AWS setup (written for a JVM jar: adapt it to run the project binary). |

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
scripts/init.sh my-project myns          # project name + top package (see below); creates scripts/agents.conf
$EDITOR scripts/agents.conf               # map tiers to your agent CLIs (or leave all = self)
git add -A && git commit -m "chore: start from polylith agent template"
qlot install                              # fetch the libraries pinned in qlfile.lock into .qlot/
scripts/gate.sh --release                 # should pass on the empty workspace
```

`poly` reads git history, so commit before the first `scripts/gate.sh`. Web is optional: a browser UI is plain JS/HTML/CSS in `bases/<web>/static/` with no build step, and the gate's JS syntax check plus `docs/browser-testing.md` apply only when such a base exists.

### Prerequisites

| Tool | Why | Install |
|---|---|---|
| Roswell | installs and switches SBCL, ECL and Qlot | [roswell installation](https://github.com/roswell/roswell#installation) |
| SBCL and ECL at the versions in `.lisp-versions` | compile and test every brick on both | `ros install sbcl-bin/2.6.10`, `ros install ecl/26.5.5`, then `ros use sbcl-bin/2.6.10` (or OS packages at those versions) |
| Qlot | installs the libraries pinned in `qlfile` / `qlfile.lock` | `ros install qlot`, then add `~/.roswell/bin` to PATH |
| `clfmt` (optional) | format check in the gate | build the binary from [fosskers/clfmt](https://github.com/fosskers/clfmt) and put it on PATH |
| `sblint` (optional) | lint step in the gate | install it and put it on PATH |
| Node 22+ (only with a web base) | `node --check` on static JS files | [nodejs.org](https://nodejs.org) or your version manager |
| Chromium (only with a web base) | real-browser checks (`docs/browser-testing.md`) | your OS package manager |
| `shellcheck`, AWS CLI (optional) | editing scripts; `extras/deploy-ec2` | OS package manager; [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |

Check: `sbcl --version`, `ecl --version`, `qlot --version`.

### Project name vs top package

`scripts/init.sh <project-name> <top-namespace>` takes two different names:

- **`<top-namespace>`** is the top package prefix of all your code: ASDF systems are `<top-namespace>.<brick>` (`components/<brick>/<top-namespace>.<brick>.asd`), packages are `<top-namespace>.<brick>.core`, `.ifc` and `.ifc-test`. You type it in every package and system name, so keep it short: the product or company name (`acme`), or a dotted name (`com.acme`). Systems and packages are lowercase; every `.asd` file carries it too, and `scripts/init.sh` renames those files.
- **`<project-name>`** is the app's name outside the code: the built binary (`projects/<name>/bin/<binary>`), the systemd service, Linux user and `/var/lib/<project-name>`, the AWS resources of the deploy kit (instance Name tag, bucket `<project-name>-deploy-<account>`, settings under `/<project-name>/`), and the titles in `AGENTS.md` and the spec files.

Rules `init.sh` enforces:

| Name | Allowed | Examples |
|---|---|---|
| project name | lowercase letters, digits and dashes, starting with a letter | `todo-app`, `acme-shop` |
| top namespace | one or more dot-separated parts of lowercase letters and digits, each starting with a letter | `acme`, `com.acme` |

Also avoid a top package that collides with an existing library's packages. Pick the top package once: renaming it later touches every file and folder.

Example, `scripts/init.sh todo-app com.acme`, after a few batches. `todo-app` shows up in files, services and AWS; `com.acme` only in code:

```text
todo-app/                                   ← your folder (any name)
├── workspace.sexp                         :top-package "com.acme"
├── qlfile, qlfile.lock                    Qlot pins every library
├── .lisp-versions                         sbcl and ecl versions
├── AGENTS.md                              "# AGENTS.md — todo-app"
├── components/
│   ├── todo/                              ← component name (chosen while planning)
│   │   ├── com.acme.todo.asd              system com.acme.todo and com.acme.todo/test
│   │   ├── src/
│   │   │   ├── core.lisp                  (defpackage com.acme.todo.core)  ← private logic
│   │   │   └── ifc.lisp                   (defpackage com.acme.todo.ifc)   ← public API
│   │   └── test/ifc-test.lisp             suite :com.acme.todo
│   └── user/
│       └── com.acme.user.asd              src/core.lisp, src/ifc.lisp, test/ifc-test.lisp
├── bases/
│   ├── api-server/
│   │   ├── com.acme.api-server.asd        no ifc package: nothing depends on a base
│   │   └── src/core.lisp                  (defpackage com.acme.api-server.core)
│   └── web-app/static/                    index.html, css/style.css, js/ (plain files, no build)
├── projects/
│   └── server/
│       ├── com.acme.projects.server.asd   depends on the bricks it ships; asdf:make
│       └── bin/todo-app                   built binary (SBCL)
├── development/
│   ├── com.acme.development.asd           every brick, fakes for external services
│   └── src/dev.lisp                       (start) (stop) (status) (reload)
└── extras/deploy-ec2/                     instance Name=todo-app, bucket todo-app-deploy-<acct>,
                                           settings /todo-app/..., /opt/todo-app/todo-app,
                                           systemd unit todo-app.service, user todo-app
```

Component and base names (`todo`, `user`, `api-server`) are not set by `init.sh`: `/prd-to-plan` chooses them while planning, and they may contain dashes (the system `com.acme.api-server` and package `com.acme.api-server.ifc` are lowercase).

## The loop

1. **Plan**: copy `docs/prd-template.md` to `prd.md` and fill it in (plain words; numbered requirements help). Then, with your strongest model, run `/prd-to-plan`. It reads the PRD, asks only about decisions that change scope, cost or behaviour (and records the rest as assumptions), designs the bricks, picks libraries (Quicklisp projects and the systems they provide) and pins their versions, writes `spec/plan.md` with a requirements-to-batch table, fills `AGENTS.md` Sections 4 and 6, writes every batch, and commits `docs(spec): ...`. You can also plan by hand from the skeletons.
2. **Run**: `/run-batches 1 5` executes and reviews batches 1-5 in order. Each executor works test-first with `scripts/check.sh` (SBCL and `--lisp ecl`), passes the gate, ticks `Executed`, writes notes for the reviewer and commits `feat(batch-N)`. Each reviewer attacks the diff, fixes what it finds, ticks `Reviewed` and commits `review(batch-N)` (and tags `stable-batch-N`).
3. **Change something later**: for one feature, `/plan-batch make the theme picker matter in play`; for a revised PRD, edit `prd.md` and run `/prd-to-plan` again (it only adds batches for what changed). Then `/run-batches N [M]`.

Batches never push or deploy; you do that after reading the reports.

## Lessons baked in

- **Reviews pay for themselves.** Reviewers regularly found real defects in green batches: a rate limit bypassable with one header, state changed in memory when the disk write failed, labels clipped at 360px, music too quiet for phone speakers.
- **Test in a real browser, on the release build, at 320-430px, in every language.** Unit tests did not catch any of the UI bugs above.
- **Ask for proof of Red.** One commit per batch hides whether tests came first, so executors record each new test's failing output from `scripts/check.sh` in their notes and reviewers check it (and break the code to confirm when it is missing). A test that never failed proves nothing.
- **Name things exactly in prompts.** Prompts that list the files, functions and edge cases to read and test produced far better batches than prompts that describe intent.
- **Executors can run out of turns right before committing**: `/run-batches` detects a ticked box without a commit and re-runs once.
- **Leftover processes** (Swank servers, dev servers, headless browsers) pile up unless every step stops what it started, by PID or by a unique path, never by a pattern that can match its own shell.
- **Fake what you do not have yet.** An integration without credentials blocked a whole batch in an earlier project. Put each external service behind a component interface with a fake system that `development/` loads; only the live system waits for keys.
- **Headless agents run unattended** with your user's rights (see `scripts/agents.conf.example`): use them only in repos you trust and without production credentials in the environment.
- **Repo files never name AI vendors or models**: they say tiers; the mapping lives in the gitignored `scripts/agents.conf`.
