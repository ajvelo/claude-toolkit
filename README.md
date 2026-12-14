# claude-toolkit

[![CI](https://github.com/ajvelo/claude-toolkit/actions/workflows/ci.yml/badge.svg)](https://github.com/ajvelo/claude-toolkit/actions/workflows/ci.yml)
![License](https://img.shields.io/badge/license-MIT-green)
![Shell](https://img.shields.io/badge/shell-bash-blue)
![Claude Code](https://img.shields.io/badge/Claude%20Code-compatible-purple)

An opinionated Claude Code workspace for orchestrating a multi-language
project setup. Clone it once, start Claude Code from the toolkit directory,
and every session gets the same skills, sub-agents, safety hooks, and
knowledge base, regardless of which repository you're working on.

![installer demo](assets/demo.gif)

> **Positioning**: this is a *template toolkit* for multi-project teams. The
> example registry covers five representative stacks (Flutter, TypeScript,
> Kotlin, Python, Terraform). Fork it, replace the registry with your own
> projects, and the skills immediately operate on your stack.

---

## What's in the box

- **21 skills** — slash commands for ticket-to-PR workflows, an unattended ticket pipeline (`/ship-pipeline`), investigation, build/test/analyze, onboarding, and releases. Skills support auto-triggering from natural language and per-skill tool restrictions.
- **`/ship-pipeline` pipeline** — an unattended pipeline that carries Jira tickets from pickup to a monitored production release, parking at a gate for your approval before anything leaves your machine. See [docs/SHIP.md](docs/SHIP.md).
- **11 specialist sub-agents** — debuggers and reviewers (Kotlin, Flutter mobile and web, API, database, Kafka, E2E) plus UX/QA/code review agents.
- **7 safety hooks** — bash safety (pre-tool-use), write guard (secrets/migrations), auto-format (post-edit), bash-triage (post-run), desktop notification, status line, pre-compact.
- **Working rules in `AGENTS.md`** — autonomy limits, PR size and stacking, verification on a real run, fresh-eyes audits, fact-checking, clock-sourced timestamps, and memory hygiene. `CLAUDE.md` imports it, so any agent that reads `AGENTS.md` gets the same rules.
- **Utility scripts** — registry drift check, two-machine memory sync, a Claude Code spend report, and a Markdown → Jira ADF converter.
- **Generic installer** — auto-discovers your repo paths on disk (`$HOME`, `$HOME/code`, `$HOME/projects`, custom), writes a resolved path file, and symlinks per-project instructions.
- **Curated knowledge base** — language idioms, architecture gotchas, integration patterns. Shipped sparsely on purpose: the real value is appending to it over time (the toolkit prompts Claude to do this automatically).
- **MCP templates** — opt-in wiring for Sentry, Jira/Confluence, PostHog, Notion, Figma, context7, Playwright, Chrome DevTools, with CLI alternatives (`gh`, `sentry`, `acli`) preferred where they cover the job.

---

## Why a toolkit and not a dotfile?

Most Claude Code customisation lives as `~/.claude/settings.json` plus a
handful of slash commands. That scales to one project. Once you're jumping
between a Flutter app, a Kotlin API, a Python service, and Terraform in the
same day, a monolithic config turns into noise — and Claude's guardrails
start contradicting each other across stacks.

This toolkit factors the customisation:

- **Skills** know about the workflow (ticket → branch → code → PR), not the stack
- **Per-project instruction files** carry stack-specific build/test/lint commands
- **A project registry** maps shortnames to on-disk paths, so skills work regardless of where you clone things
- **Hooks** enforce org-level rules (no force-push to `main`, no `.env` in commits) uniformly
- **Knowledge files** accumulate discoveries so every new session starts informed

The result is a single `claude` invocation from the toolkit directory that
works the same whether you're building a feature, investigating a bug, or
reviewing a PR — in any of your projects.

---

## Quick install

```bash
# Clone the toolkit
git clone https://github.com/ajvelo/claude-toolkit.git ~/claude-toolkit

# Run the installer (one-time)
cd ~/claude-toolkit && ./install.sh

# Start Claude Code from the toolkit directory
cd ~/claude-toolkit && claude
```

The installer will:

1. Symlink all safety hooks to `~/.claude/hooks/`
2. Merge hook configuration into `~/.claude/settings.json`
3. Configure the status line
4. Auto-discover repo paths on disk (`$HOME`, `$HOME/code`, `$HOME/projects`, custom search paths)
5. Write resolved paths to `~/.claude/project-repos.env` + `.json`
6. Symlink per-project instruction files for the discovered repos

Repos can live anywhere — the installer finds them. To customise search:

```bash
# Primary search directory
export PROJECT_REPOS_DIR=~/code && ./install.sh

# Extra search paths
./install.sh --search-dir ~/work

# Find repos even if renamed on disk (scans git remotes, slower)
./install.sh --deep-scan

# Per-repo manual overrides in ~/.claude/project-repos.local.env:
# PROJECT_REPO_API=/custom/path/to/api
```

### Make it yours

Point the toolkit at your own projects, any stack, any GitHub owner:

```bash
scripts/add-project.sh --remove-examples          # drop the five demo projects
scripts/add-project.sh ~/code/my-app --jira APP-  # detect the stack, register it
./install.sh                                      # link projects/my-app.md into the repo
```

`add-project.sh` reads the repo's build files (Flutter/Dart, Node/TS, Gradle/Android,
Swift/iOS, Python, Go, Rust, PHP, Ruby, Terraform) and the `origin` remote, then adds
a row to `repos.conf` and the registry table in `AGENTS.md`, and writes a starter
`projects/my-app.md` with the check commands it found. Review that file and add the
repo's conventions. `--dry-run` shows what it would write; `--name` and `--base` override
the defaults. Optionally add stack-specific skills or knowledge — see `docs/CUSTOMIZATION.md`.

---

## First five minutes

Once installed, try these in any Claude Code session started from the toolkit:

```
/jira API-1234                # Look up a ticket
/sentry web                   # Check Sentry errors for a project
/start API-1234 api           # Full ticket-to-PR workflow
/start INF-99 api,infra       # Multi-repo ticket (auto-orders the work)
/investigate API-1234         # Trace a bug across the dependency chain
/explore-repo demo-server     # Discover any repo you haven't touched yet
/snowflake "last week's sign-ups"   # Query analytics data (if Snowflake MCP configured)
/onboard                      # Guided setup — clones repos, sets up MCP servers
```

Skills like `/jira`, `/sentry`, `/investigate`, and `/explore-repo` also
**auto-trigger from natural language** — just mention a ticket or describe a bug.

---

## `/ship-pipeline`: the ticket pipeline

![/ship-pipeline demo](assets/ship-demo.gif)

Label a ticket `claude-ready` and an unattended loop picks it up. The loop is `ship-watch`, a token-free shell watcher in a tmux window: every few minutes it runs `ship-state pending` and starts a fresh headless `claude -p` tick (`ship-tick`) only when there is work, so idle hours cost nothing. A tick plans it, implements it in a worktree, runs QA, and watches production for a week after merge. It never commits, pushes, opens a PR or writes to Jira on its own: a hook blocks those commands and the ticket waits for you at a gate. Setup and the full stage list are in [docs/SHIP.md](docs/SHIP.md).

---

## Skill catalogue

### Workflow

| Skill         | Example                         | What it does                                                 |
|---------------|---------------------------------|--------------------------------------------------------------|
| `/start`      | `/start API-1234 api`           | Ticket-to-PR workflow — Jira → branch → explore → plan → implement → validate → PR. Handles multi-repo tickets. |
| `/pr`         | `/pr api create`                | Commit, create draft PR, review comments, fix, check CI.     |
| `/verify`     | `/verify web /dashboard`        | Parallel verification — tests, ticket match, visual.          |
| `/review-pr`  | `/review-pr #42`                | Team-based PR review (UX, code, QA agents in parallel).      |
| `/ship-pipeline`       | `/ship-pipeline API-42`                  | Ticket pipeline with an unattended loop: pickup → plan → implement → draft PR → monitor. Parks at a gate before every outward action. |
| `/monitor`    | `/monitor API-42`               | Post-merge checks for a shipped ticket (Sentry, SQL, PostHog, GitHub) against a pre-merge baseline. |

### Onboarding

| Skill         | Example                         | What it does                                                 |
|---------------|---------------------------------|--------------------------------------------------------------|
| `/onboard`    | `/onboard`                      | Guided onboarding — clones repos, configures MCP, verifies.  |

### Investigation (auto-trigger)

| Skill            | Example                          | What it does                                                |
|------------------|----------------------------------|-------------------------------------------------------------|
| `/investigate`   | `/investigate MOB-42`            | Cross-project bug tracing + support-ticket triage           |
| `/jira`          | `/jira WEB-89`                   | Ticket lookup, maps prefix → project                        |
| `/sentry`        | `/sentry web`                    | Sentry error summary for a project                          |
| `/explore-repo`  | `/explore-repo demo-api`         | Discover and onboard a repo you haven't worked on yet       |
| `/snowflake`     | `/snowflake "active users last 7d"` | Run a parameterised analytics query                      |
| `/posthog`       | `/posthog web_checkout_v2`       | Feature flags, experiments, analytics                       |
| `/sonarqube`     | `/sonarqube api`                 | Code-quality metrics and quality gates                      |

### Build / Test / Analyze

| Skill         | Example                         | What it does                                                 |
|---------------|---------------------------------|--------------------------------------------------------------|
| `/kt`         | `/kt build api`                 | Kotlin build, test, analyze, or docker                       |
| `/flutter`    | `/flutter test mobile`          | Flutter build, test, or analyze                              |
| `/server`     | `/server test --filter=users`   | Python server test, analyze, or docker                       |
| `/e2e-test`   | `/e2e-test web --headed`        | Playwright E2E tests                                         |

### Release

| Skill         | Example                         | What it does                                                 |
|---------------|---------------------------------|--------------------------------------------------------------|
| `/release`    | `/release api`                  | Create a release tag with changelog preview                  |

See `docs/SKILLS.md` for detailed per-skill docs (frontmatter, tools, behaviour).

---

## Sub-agents

Sub-agents activate based on the type of problem in play. Each has a
scoped tool set and a system prompt tuned for its domain.

| Agent                      | Activates on                        | Focus                                                        |
|----------------------------|-------------------------------------|--------------------------------------------------------------|
| `kotlin-debugger`          | Stack traces, DI errors, ORM issues | Bean resolution, ORM queries, precision arithmetic           |
| `kotlin-test-writer`       | "Write tests for..."                | Kotest, MockK, TestContainers, property-based testing        |
| `api-debugger`             | HTTP errors, auth issues            | Auth session debugging, stub servers, DTO mapping            |
| `flutter-web-debugger`     | Flutter web bugs                    | Browser routing, state, DI, cookies/CORS                     |
| `flutter-mobile-debugger`  | App crashes, navigation issues      | Routing, state, platform channels, connectivity              |
| `e2e-debugger`             | Playwright test failures            | Selectors, timeouts, auth flows, cross-browser, flakiness    |
| `database-specialist`      | DB or analytics issues              | Schema, migrations, query optimization, consistency          |
| `kafka-debugger`           | Event-processing issues             | Consumer lag, deserialization, topic routing, dead letters   |
| `code-reviewer`            | PR code-quality review              | Architecture fit, convention checks, dead-code detection     |
| `qa-reviewer`              | PR test-coverage review             | Edge cases, regression risk, test-plan completeness          |
| `ux-reviewer`              | PR UX review                        | Consistency, user flow, accessibility                        |

---

## Safety hooks

**bash-safety** (PreToolUse — Bash) blocks:
- Force-push to protected branches (`main`, `master`, `develop`, `dev`, `release/*`)
- Deleting a protected branch (checked per command segment, so `git checkout main && git branch -D feature/x` still works)
- `git reset --hard` on protected branches
- `git add .` when `.env` files are present
- `--no-verify` commits
- Direct production deployment (`kubectl`/`helm`/`docker` targeting prod)

**write-guard** (PreToolUse — Write/Edit) blocks:
- `.env*`, `.keystore`, `.jks`, `.pem`, `.key`, `.p12`, `credentials.json`, `secrets.yaml`
- Already-committed SQL migration files

**auto-format** (PostToolUse — Write/Edit):
- Dart (`dart format`), Kotlin (`ktlint`), Go (`gofmt`), TypeScript (`prettier`), Python (`ruff format`)

**bash-triage** (PostToolUse — Bash):
- Explains common failures (JDK mismatches, Gradle daemon issues, port conflicts, missing node_modules, Docker daemon, GPG signing)

**notification** (Notification): Desktop alerts when Claude finishes a task (skipped inside cmux, which notifies on its own).

**statusline** (StatusLine): Project shortname, branch, and ticket in the status bar.

**pre-compact** (PreCompact): Injects the branch, ticket, uncommitted files and `/ship-pipeline` state before the model compacts context, so they survive the summary.

---

## Scripts

| Script | What it does |
|--------|--------------|
| `scripts/discover-repos.sh` | Finds registered repos on disk; writes `~/.claude/project-repos.{env,json}` (run by `install.sh`) |
| `scripts/check-registry-sync.sh` | Fails when the `AGENTS.md` registry table and `repos.conf` disagree (run by `install.sh` and CI) |
| `scripts/memory-sync.sh <ssh-host>` | Two-way sync of personal Claude memory with another machine; newer file wins, `archive/` retires |
| `scripts/memory_index.py` | Links unindexed memories into `MEMORY.md` and drops archived ones (used by `memory-sync.sh`) |
| `scripts/claude-cost.py` | Spend report from local session logs: `/ship-pipeline` loop vs interactive work, orchestrator vs subagents |
| `scripts/md-to-adf.py` | Markdown → Atlassian Document Format, for rich Jira descriptions via `acli` |
| `scripts/ship-*` | The `/ship-pipeline` pipeline commands (`ship-watch` watcher, `ship-tick` headless tick, `ship-state`, …) — see [docs/SHIP.md](docs/SHIP.md) |

---

## Project structure

```
claude-toolkit/
├── AGENTS.md                 # Toolkit-level instructions (the rules)
├── CLAUDE.md                 # One line: @AGENTS.md (Claude Code loads this)
├── README.md                 # This file
├── LICENSE                   # MIT
├── install.sh                # Installer
├── repos.conf                # Project registry (pipe-delimited)
├── .claude/
│   ├── skills/               # 19 slash-command skills
│   └── agents/               # 11 specialist sub-agents
├── hooks/                    # 7 safety hooks (bash) + /ship-pipeline guards (ship_guard.py, ship-agent-model.sh)
├── knowledge/                # Cross-project patterns and gotchas
├── projects/                 # Per-project instruction files
├── templates/                # Settings templates
├── scripts/                  # discover-repos, registry check, memory sync, cost report, md-to-adf, ship-*
├── tests/                    # ship guard, ship state and memory index tests
├── examples/                 # installer and /ship-pipeline demo drivers
├── mcp/                      # MCP server config templates
└── docs/                     # Skill, agent, hook, MCP, customisation docs
```

---

## Documentation

- `AGENTS.md` — the toolkit's instructions for Claude (`CLAUDE.md` imports it)
- `docs/SKILLS.md` — detailed skill reference
- `docs/SHIP.md` — the `/ship-pipeline` pipeline: gates, setup, stages
- `docs/AGENTS.md` — sub-agent reference: activation triggers and capabilities (not the root `AGENTS.md`)
- `docs/HOOKS.md` — hook lifecycle and implementation details
- `docs/MCP-SETUP.md` — MCP server configuration
- `docs/CROSS-PROJECT.md` — multi-project workflow patterns
- `docs/CUSTOMIZATION.md` — adding skills, agents, hooks, knowledge
- `docs/TROUBLESHOOTING.md` — common issues and fixes

---

## Contributing / forking

This is a personal toolkit I share as a template. If you want to fork and
adapt it:

1. Register your projects with `scripts/add-project.sh` (see *Make it yours*)
2. Fill in each generated `projects/*.md` with that repo's conventions
3. Edit or delete example skills that don't map to your stack
4. `scripts/check-registry-sync.sh` confirms `repos.conf` and the `AGENTS.md` table agree
5. Drop your own knowledge files into `knowledge/` — `AGENTS.md` points Claude there automatically

See `docs/CUSTOMIZATION.md` for the full guide.
