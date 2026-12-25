# Polylith + Agents Workflow Template (Common Lisp)

A starting kit for Common Lisp **Polylith** projects built by AI coding agents in small, reviewed batches. You describe the product, a planner agent turns it into a spec and a list of batches, cheaper agents build each batch test-first, and a stronger agent reviews and fixes every batch before the next one starts. You choose the Lisps: SBCL, ECL or both. The tooling is ASDF, Qlot and FiveAM.

- **Polylith** splits the code into small **bricks**. **Components** are reusable building blocks with a public API (their `ifc` package). **Bases** are entry points such as a CLI or an HTTP server. **Projects** are deployable binaries assembled from bricks.
- **Batches** are units of work of about one agent session each, tracked in `spec/batches.md`. Each batch has one task file in `spec/batches/`.

## Getting started, from step 0

### Step 0: install the tools

| Tool | Why | How to get it |
|---|---|---|
| git | the workflow commits and tags every batch | your OS package manager |
| SBCL and/or ECL, at the versions in `.lisp-versions` | every brick compiles and passes its tests on the Lisps you choose in Step 2 (Qlot also needs SBCL, and building clfmt needs ECL) | OS packages at those versions, or Roswell: `ros install sbcl-bin/2.6.10` and `ros install ecl/26.5.5` |
| Roswell | installs Qlot (and the Lisps, if you want) | [roswell installation](https://github.com/roswell/roswell#installation) |
| Qlot | installs the libraries pinned in `qlfile.lock` into `.qlot/` | `ros install qlot`, then put `~/.roswell/bin` on your PATH |
| clfmt (recommended) | the gate's format check; without it the step is skipped with a warning | see below |
| an AI coding agent CLI, one or more | plans, builds and reviews the batches | any agent that can run headless (`-p`-style) and reads `AGENTS.md` |
| Node 22+ and Chromium (only for a web UI) | JS syntax check and real-browser tests | your OS package manager |

Put Roswell's scripts on your PATH, e.g. in `~/.bashrc`:

```bash
export PATH="$HOME/.roswell/bin:$PATH"
```

clfmt has no binary release: build it with ECL, at the version CI pins (`CLFMT_REV` in `.github/workflows/ci.yml`):

```bash
git clone https://github.com/fosskers/clfmt.git && cd clfmt
git checkout <CLFMT_REV>
ecl -norc --load build.lisp            # writes ./clfmt
chmod +x clfmt && mv clfmt ~/.local/bin/   # any directory on your PATH
```

(It links to ECL's library: rebuild it after an ECL upgrade.)

Check that everything is found:

```bash
sbcl --version     # SBCL 2.6.10...
ecl --version      # ECL 26.5.5
qlot --version     # Qlot 1.8.x
clfmt < /dev/null && echo clfmt ok
```

### Step 1: make your project from the template

```bash
git clone --depth 1 https://github.com/ki-carik/polylith-agent-template-cl.git acme-shop
cd acme-shop
```

Keep the template's `.git` until Step 2 has run: `init.sh` records the template's URL and commit in `.template-version`, which `scripts/template-update.sh` uses later. (On GitHub you can also press **Use this template** and clone the new repository; then run `scripts/template-update.sh --from https://github.com/ki-carik/polylith-agent-template-cl.git` once, after Step 2 is committed: it notes where updates come from.)

### Step 2: name it and choose the Lisps: `scripts/init.sh <project-name> <top-package>`

```bash
scripts/init.sh acme-shop acme
```

The two names do different jobs:

**`<project-name>`** is your product's name for people and files. Use lowercase letters, digits and dashes, starting with a letter: `acme-shop`, `todo-cli`.
- It fills `{{PROJECT_NAME}}` in titles across `AGENTS.md` and the spec files, and names the things you deploy (a service, its user and data folder, cloud resources).
- Nothing in the code depends on it, so you can change it later with a search and replace.

**`<top-package>`** is the prefix of every Lisp system and package in your workspace. Use one or more dot-separated parts, each lowercase letters and digits, no dashes: `acme`, `com.acme`.
- With `acme`, the example component becomes system `acme.hello` (file `components/hello/acme.hello.asd`), packages `acme.hello.core` (its code) and `acme.hello.ifc` (its public API), and test system `acme.hello/test` with suite `:acme.hello`.
- **Why it exists:** ASDF system names and Lisp package names are global in a Lisp image, shared with every library you load. Without the prefix, a brick named `log` or `http` would clash with a Quicklisp library of the same name.
- **How to choose it:** short and yours. You type it often, so `acme` beats `com.acme.shop`. Check that no library you plan to use already has a package of that name.
- **Choose it once:** it ends up in every file name and package, so renaming it later touches the whole workspace.

Then it asks which Lisps every brick must build and pass its tests on:

```text
Which Lisps must every brick build and pass its tests on?
  1) SBCL and ECL  (portable code, checked on both; the default)
  2) SBCL only     (fast, self-contained binaries)
  3) ECL only      (embeddable; binaries need ECL where they run)
Choice [1]:
```

- **SBCL and ECL:** every check runs on both, so the code stays portable. Checks take about twice as long.
- **SBCL only:** the fastest loop and self-contained binaries. Code may use SBCL features freely.
- **ECL only:** for code meant to be embedded in C programs, or to run where ECL runs. Release binaries link `libecl`, so ECL must be installed where they run, and `extras/deploy-ec2` would need adapting.

To skip the question (for scripts or CI), pass `--lisps sbcl,ecl`, `--lisps sbcl` or `--lisps ecl`. The choice is the `:lisps` line in `workspace.sexp`: edit it later to change it, and every script follows.

What `init.sh` does: it replaces the placeholders in every file (`{{PROJECT_NAME}}`, `{{TOP_NS}}` and the lowercase `{{top_ns}}` that Lisp code uses), renames the `.asd` files that carry the placeholder, creates your local `scripts/agents.conf`, removes the template's `LICENSE` (see [Licence](#licence)), and lists the placeholders left for planning to fill. For example:

```text
before                                              after scripts/init.sh acme-shop acme
components/hello/{{top_ns}}.hello.asd               components/hello/acme.hello.asd
(defsystem "{{top_ns}}.hello" ...)                  (defsystem "acme.hello" ...)
(defpackage #:{{top_ns}}.hello.core ...)            (defpackage #:acme.hello.core ...)
# AGENTS.md — {{PROJECT_NAME}}                      # AGENTS.md — acme-shop
```

Component and base names (`hello`, `todo`, `api-server`) are not set here: the planner chooses them for your product. They may contain dashes.

### Step 3: install the libraries and commit

```bash
rm -rf .git && git init               # your project gets its own history
qlot install                          # libraries pinned in qlfile.lock -> .qlot/ (gitignored)
git add -A && git commit -m "chore: start from polylith agent template"
```

### Step 4: prove the workspace works

```bash
scripts/gate.sh --release
```

The first run compiles every library on each chosen Lisp and takes a few minutes; later runs take about a minute. A passing run prints one line per step:

```text
ok    versions
ok    START-HERE.md
ok    poly check
ok    check ws.poly (sbcl)
ok    check ws.poly (ecl)
ok    poly test :all (sbcl)
ok    poly test :all (ecl)
ok    format
skip  js  (no bases/*/static/**/*.js files)
ok    build acme.projects.hello-cli (sbcl)
gate passed 2026-12-20T00:00:00Z at a3ac475
```

Look around the reference example, which stays until your plan replaces it:

```bash
scripts/check.sh acme.hello           # compile strictly + run its tests: "ok acme.hello (sbcl): 6 checks, 0 failed"
scripts/poly map                      # every component's public API: "(greet name)  Return ..."
projects/hello-cli/bin/hello-cli Ada  # the binary the gate built: "Hello, Ada!"
```

### Step 5: choose your agents

Open `scripts/agents.conf` (gitignored; `init.sh` made it from `scripts/agents.conf.example`). It maps the three **tiers** used in the batch files to an agent CLI and a model:

```text
# how to run each agent headless: {model} and {prompt} are filled in
agent.mycli=mycli --model {model} --max-turns 400 -p {prompt}
agent.othercli=othercli run --auto --model {model} {prompt}

# which agent and model each tier uses ("default" = the agent's own default)
tier.lower-tier model=othercli fast-model
tier.mid-tier model=othercli fast-model
tier.higher-tier model=mycli strongest-model
```

- **`lower-tier model`** does mechanical work, **`mid-tier model`** does ordinary test-first batches, and **`higher-tier model`** does planning and every review. Give the higher tier your strongest model.
- **`self`** instead of an agent means "the session that runs the batches does this step itself". It's the default until you edit the file.
- **Desktop notifications** work out of the box (`scripts/notify.sh`). For a phone push, set `notify.ntfy_topic` (see the comments in the file).
- **Warning:** headless agents run commands without asking you. Use them only in a repo you trust, and with no production credentials in the environment.

### Step 6: describe the product

```bash
cp docs/prd-template.md prd.md && $EDITOR prd.md
```

Write it in plain words. Numbered requirements, the users, the platforms, and what is out of scope help the planner most.

### Step 7: plan

Open your strongest agent in the repo and run the `prd-to-plan` workflow: type `/prd-to-plan` if the agent has slash commands, or say "run the prd-to-plan workflow". It:

- reads the PRD and asks only about decisions that change scope, cost or behaviour, recording everything else as assumptions;
- designs the bricks, picks and pins the libraries, and writes `spec/plan.md` with a requirements-to-batch table;
- fills `AGENTS.md` Sections 4 and 6;
- writes one task file per batch in `spec/batches/` and a row per batch in `spec/batches.md`, keeping each batch to about 800 changed lines at most (bigger ones cost far more; see "Lessons baked in");
- writes where the project stands and the next step into `START-HERE.md`;
- commits `docs(spec): ...`.

Read `spec/plan.md` and a few task files before going on: this is the cheapest moment to change your mind. Split any batch that looks big.

### Step 8: build

```bash
scripts/run-batches.sh 1 6            # or, inside an agent: /run-batches 1 6
```

Each agent reads `AGENTS.md`, its task file and only the files the task lists, and looks APIs up with `scripts/poly map` instead of opening bricks. For each batch:
- an executor agent builds it test-first, passes the gate, fills the task file's **Handoff**, ticks `Executed` and commits `feat(batch-N)`;
- a reviewer agent starts fresh from `scripts/review-pack.sh N`, attacks the change, fixes what it finds, ticks `Reviewed`, commits `review(batch-N)` and tags `stable-batch-N`.

The script retries a failed step once, then moves it up a tier. You get a desktop notification when a batch is reviewed and when one needs you. The loop is plain shell, so it spends no tokens while agents work. Agent output goes to `target/runs/`, but read the task files' **Review notes** rather than the logs.

### Step 9: afterwards

- **Coming back after a break:** open `START-HERE.md`, or ask your agent "What is next?". It is one page: where the project is, what you can try, the one next step, what waits for you, what is decided, and what is to be decided later and when. Planning and every review bring it up to date. You may edit it too: a decision you write there counts.
- **Read the result:** `git log --oneline`, then each task file's **Review notes**, especially "Open for the product owner".
- **Push when you're happy.** CI (`.github/workflows/ci.yml`) runs the same gate on every push. Batches never push or deploy.
- **Deploy, if you want a server on AWS:** follow `extras/deploy-ec2/README.md` (one EC2 instance, HTTPS, deploys with one command). Delete `extras/deploy-ec2/` if you host elsewhere.
- **Add a feature:** run the `plan-batch` workflow (`/plan-batch add CSV export`), then `scripts/run-batches.sh N`.
- **Change the PRD:** edit `prd.md` and run `prd-to-plan` again. It adds batches only for what changed.
- **Get template fixes:** `scripts/template-update.sh` (see "Updating from the template" below).

## Day to day: commands

| Command | What it does |
|---|---|
| `scripts/check.sh <system> [--lisp sbcl\|ecl]` | The Red -> Green loop for one system in a fresh Lisp, on every Lisp in `:lisps` (or the one named): strict compile (every warning fails), its FiveAM suite, one line per failure (a warning with its file), full log in `target/check/<lisp>/`. |
| `scripts/poly check \| info \| map [brick] \| test [:all] [--lisp sbcl\|ecl]` | Brick boundaries, structure and wiring (undeclared dependencies, bricks missing from `development/`, a fake in a deployable project); the dependency graph; every component's public API; tests of what changed since the last `stable-*` tag. |
| `scripts/gate.sh [--release \| --fix-format]` | The Clean-Room Pre-Commit Gate: versions, `poly check`, the tool's own tests and `poly test :all` on each Lisp in `:lisps`, the clfmt format check, `node --check` on static JS, and with `--release` every project's binary. `--fix-format` reformats with clfmt (and fails if clfmt is missing). |
| `scripts/expand.sh <system> '<form>' [--package p] [--all]` | Prints a macro call's expansion. |
| `scripts/repl.sh start \| port \| stop \| restart` | A Swank server with every brick loaded, for your editor (SLIME, SLY, Lem). Agents don't need it. |
| `scripts/serve.sh` | For a web project: builds the server when a source is newer and runs it at http://localhost:8080 until Ctrl-C (`PORT=8090` for another port). Fill in the three values at its top once: the project that builds the server, its settings for this computer, a note. |
| `node scripts/browser/look.mjs <address>...` | For a web project: looks at pages in a real browser at five widths, in every language, and reports what is cut off, hidden, too small, too pale or failing. |
| `scripts/lisp.sh <sbcl\|ecl> '<form>'` | Runs one form in a fresh Lisp with the workspace set up. |
| `scripts/run-batches.sh N [M]`, `scripts/review-pack.sh N` | The unattended execute-then-review loop, and the reviewer's one-file starting point. |
| `scripts/notify.sh "<title>" "<message>"` | Desktop notification, terminal bell, optional phone push. |
| `scripts/lisps.sh [--default]` | The Lisps in `:lisps` (or the first one), as every script reads them. |
| `scripts/template-update.sh [--from <url\|path>]` | Brings later template fixes into your project, keeping your edits (see "Updating from the template"). |

## Updating from the template

The template keeps improving (fixes to `poly`, the gate, the workflows). It owns these paths in your project: `scripts/`, `.agents/`, `.claude/settings.json`, `.github/workflows/ci.yml`, `AGENTS.md`, `spec/polylith-guide.md`, `spec/batches/TEMPLATE.md`, `docs/browser-testing.md`, `docs/prd-template.md`, `extras/deploy-ec2/`, `extras/fetch/`, `extras/settings/`, `extras/storage/` and `extras/web/`. Everything else (your bricks, `spec/plan.md`, the tracker, `README.md`, `workspace.sexp`, `qlfile`) is yours and never touched.

```bash
scripts/template-update.sh                  # from the source and commit in .template-version
scripts/template-update.sh --from ../polylith-agent-template-cl   # another location (path or URL)
```

Each owned file gets a three-way merge between the template commit you started from, the newer template and your copy, with your project name and top package filled in first. So your own edits (a planned product rule in `AGENTS.md`, a tweak to `gate.sh`) are kept, and a line both sides changed is marked `<<<<<<< yours ... >>>>>>> template` for you to resolve. It needs a clean working tree, commits nothing and updates `.template-version`; then `git diff`, resolve conflicts, `scripts/gate.sh --release`, commit. An update can bring new `scripts/poly check` rules that report wiring your project already had: `spec/polylith-guide.md` Section 5 says how to fix each. A project made before `START-HERE.md` existed gets the rules for it, not the file: ask your agent to write it. Projects without `.template-version` (made before it existed) first copy `scripts/template-update.sh` from the template, then run it with `--from`; it finds the template commit that best matches your first commit.

## What is inside

| Path | What it is |
|---|---|
| `workspace.sexp`, `qlfile`, `qlfile.lock`, `.lisp-versions` | Workspace metadata (top package, `ifc`, Lisps, projects), pinned libraries, pinned Lisp versions. |
| `.template-version` | Written by `init.sh`: the template's source and commit plus your names, for `scripts/template-update.sh`. |
| `components/hello/`, `bases/hello-cli/`, `projects/hello-cli/` | The reference example: a component whose `ifc.lisp` is only a re-exporting `defpackage`, a CLI base, and the project that builds it into a binary. |
| `development/` | Every brick in one system (fakes for external services) and `src/dev.lisp`, a small start/stop lifecycle for REPL work, with tests. |
| `scripts/` | The commands above, `scripts/lisp/workspace.lisp` (bootstrap for every Lisp process), `scripts/lisp/poly/` (the `poly` tool and its tests), `agent.sh` and `agents.conf.example` (tier to agent mapping), `init.sh`, `template-update.sh`. |
| `AGENTS.md` | Rules every agent reads first: Polylith invariants, Red -> Green -> Refactor with `check.sh`, the gate, the batch loop, the review checklist, and slots for your product and UI rules. |
| `spec/polylith-guide.md` | How bricks are built here: layout, the `hello` files quoted, `.asd` patterns, `poly`, the dev lifecycle, fake vs live implementations, contracts with `check-type`/conditions/CLOS, pitfalls. |
| `START-HERE.md` | One page on where the work stands, for you and for the next agent session; `AGENTS.md` Section 5 has its rules. |
| `spec/found.md` | Faults found in libraries, tools or the template while working, and whether they are fixed. |
| `spec/plan.md` | Spec skeleton the planner fills: requirements table, product summary, libraries, one contract per brick, bases and projects, UI, operations. |
| `spec/batches.md`, `spec/batches/` | The tracker, Batch 1 (workspace check and library pins) and `TEMPLATE.md` for every later task file. |
| `.agents/skills/` (`prd-to-plan`, `plan-batch`, `run-batches`) + `docs/prd-template.md` | The workflows, as plain `SKILL.md` instructions any agent can follow. |
| `.github/workflows/ci.yml` | Runs `scripts/gate.sh --release` on every push and pull request. |
| `CLAUDE.md`, `.gemini/settings.json`, `.claude/` | Point agents whose rules file is not `AGENTS.md` at it; skill symlinks; notification hooks. |
| `docs/browser-testing.md`, `scripts/browser/`, `scripts/serve.sh` | Headless Chromium checks for a web UI (`look.mjs` checks whole pages, `cdp.mjs` is the driver for your own), and the app at your own computer. Only needed with a web base. |
| `extras/deploy-ec2/` | Optional deploy kit: one small x86_64 EC2 instance running your server project's SBCL binary (built in an Amazon Linux 2023 container, so it runs there), Caddy HTTPS, SSM deploys, settings in Parameter Store. |
| `extras/fetch/` | Optional component, with tests: opens an address that a user or another server chose, without letting it reach your own machines. Its `README.md` says when you need it. |
| `extras/settings/` | Optional component, with tests and a guide: every setting of the program in one table, checked at the start; secrets that do not show themselves; settings only for tests that a real server refuses. |
| `extras/storage/` | Optional components, with tests and a guide whose examples run as tests: data in one SQLite file (statements, transactions, steps that change the tables, backups), and an example store to copy, in memory for tests and in SQLite for real use, that both pass the same cases. |
| `extras/web/` | Optional web base, with tests and a guide whose examples run as tests: pages, files and JSON, and the project that builds it into one program. Its `README.md` says how to add it. |
| `extras/test.sh` | In the template only (`init.sh` removes it): tries the optional parts in a new project, on both Lisps. Run it after a change in `extras/`. |

Web is optional: a browser UI is plain JS/HTML/CSS in `bases/<web>/static/` with no build step, and the JS check, `AGENTS.md` Section 6 and `docs/browser-testing.md` apply only when such a base exists.

## Using it with any agent

The workflows are plain Markdown in `.agents/skills/<name>/SKILL.md`, in the open `SKILL.md` format (a `name` and `description` header, then instructions). `AGENTS.md` lists them and tells every agent to read the file when you name the workflow, so they work in any agent that reads `AGENTS.md`, with or without its own skill support:

- **Agents with slash commands or skills** that scan `.agents/skills/` or `.claude/skills/`: type `/prd-to-plan`, `/plan-batch add sharing`, `/run-batches 3 5`.
- **Any other agent**: say it in words, e.g. "run the prd-to-plan workflow", "plan-batch: add sharing", "run batches 3 to 5". The agent finds the workflow through `AGENTS.md`.
- **An agent that only scans its own folder** (e.g. `.<tool>/skills/`): add symlinks there the way `.claude/skills/` does, or rely on `AGENTS.md`.
- **An agent whose rules file is not `AGENTS.md`**: point it at `AGENTS.md`, as `CLAUDE.md` and `.gemini/settings.json` do.

On Windows, clone with symlinks enabled (`git config --global core.symlinks true` plus Developer Mode); otherwise `.claude/skills/` holds plain text files and those agents fall back to `AGENTS.md`.

## Lessons baked in

- **Reviews pay for themselves.** Reviewers regularly find real defects in green batches: a rate limit bypassable with one header, state changed in memory when the disk write failed, a CI workflow that could never have found its own compiler.
- **Ask for proof of Red.** One commit per batch hides whether tests came first, so executors record each new test's `FAIL` line from `scripts/check.sh` in the Handoff, and reviewers check it (and break the code to confirm when it is missing). A test that never failed proves nothing.
- **Compiler warnings are failures.** An undefined function or variable is usually a misspelled or invented symbol; `check.sh` stops on it before a test runs.
- **Small batches are much cheaper.** Every agent turn re-sends the whole context, so cost grows far faster than size. In a 22-batch project, the four batches over 1,500 changed lines used about half of all tokens; batches of 600-1,000 lines cost a fraction each. The planning workflows aim for at most about 800.
- **Agents read only what their task lists.** When the rules said "read the guide and the plan first", most runs did, whole, and carried them for every later turn (5-9% of all tokens). Task files now quote the contract and name the sections to read.
- **Name things exactly in task files.** Task files that list the files, functions and edge cases to read and test produce far better batches than ones that describe intent, and they keep each agent from scanning the whole repository.
- **Test in a real browser, on the release build, at 320-430px, in every language** when there is a UI. Unit tests miss layout bugs.
- **Leftover processes** (Swank servers, dev servers, headless browsers) pile up unless every step stops what it started, by its PID file, never by a pattern.
- **One page says where the work stands.** In a 29-batch project, `START-HERE.md` let the owner come back at any time and continue. It also grew to 2,260 words and asked for things already done. So it has a length limit, fixed owners (the planner and the reviewer), and rules against copying what goes stale.
- **Fake what you do not have yet.** Put each external service behind a protocol component with a fake implementation that `development/` loads; only the live implementation waits for keys.
- **Headless agents run unattended** with your user's rights: use them only in repos you trust and without production credentials in the environment.
- **Repo files never name AI vendors or models**: they say tiers; the mapping lives in the gitignored `scripts/agents.conf`.

## Licence

The template is under [MIT-0](https://spdx.org/licenses/MIT-0.html): use, change and share it as you like, also in closed projects, without naming it. It comes without any warranty.

That is the licence of the template, not of what you make with it. `scripts/init.sh` removes the `LICENSE` file, so a new project has none: nobody else may use its code until you add one. For a project that you want to share, [choosealicense.com](https://choosealicense.com) helps to choose. The libraries in `qlfile` have licences of their own.
