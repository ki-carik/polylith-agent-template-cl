# Start here

*One page: where this project stands. `AGENTS.md` Section 5 says who keeps it up to date.*

**What this is.** {{PROJECT_NAME}}, a new project. What it will do is not written down yet.

**Where we are.** At the start: the workspace and a small example program are there. Nothing is planned or built.

**What you can try now.** `scripts/gate.sh --release` checks everything and builds the example; then `projects/hello-cli/bin/hello-cli Ada` answers "Hello, Ada!".

**Next step.** Describe the product in plain words: `cp docs/prd-template.md prd.md`, and fill it in. Then ask your agent to run the `prd-to-plan` workflow.

**Waiting for you.**
- `prd.md`, as above.
- Which agent does which work: `scripts/agents.conf` (README, Step 5).

**Decided**
- Nothing yet.

**To decide later**

| What | When it comes up |
|---|---|
| Where the program will run: a small server at AWS (`extras/deploy-ec2`), or somewhere else | when the plan is written |

**Where things are**: `prd.md` (what the product is), `spec/plan.md` (the plan), `spec/batches.md` (progress), `spec/found.md` (faults found in libraries and tools), `AGENTS.md` (rules for agents), `README.md` (the commands).
