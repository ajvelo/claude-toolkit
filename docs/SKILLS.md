# Skills reference

21 skills organised by workflow. Skills support auto-triggering, per-skill
tool restrictions, and isolated execution.

---

## Skill features

| Feature | What it does | Skills that use it |
|---------|--------------|--------------------|
| **Auto-trigger** | Claude invokes from natural language | `jira`, `sentry`, `investigate`, `explore-repo`, `posthog`, `onboard`, `demo`, `clickhouse` |
| `disable-model-invocation: true` | Only runs when you type `/skill-name` | All others |
| `when_to_use` | Trigger phrases shown in the skill listing, so routing lives next to the skill | All |
| `context: fork` | Runs in an isolated sub-agent, keeps main context clean | `explore-repo` |
| `allowed-tools` | Restricts which tools the skill can use | Most skills |

---

## Onboarding

### `/onboard` *(auto-trigger)*
Full guided onboarding. Assesses current state, installs toolkit, clones
projects (respects custom paths), configures MCP servers, runs
stack-specific setup, and verifies everything works.

```
/onboard                          # Guided setup (asks what to clone)
/onboard core                     # Clone 5 core projects from the registry
/onboard all                      # Clone everything in repos.conf
/onboard api,web                  # Clone specific projects
```

Auto-triggers on: "onboard me", "set me up", "get started".

---

## Workflow

### `/start`
Ticket-to-PR workflow. Fetches ticket, creates a branch, spawns parallel
exploration agents, plans implementation, writes code + tests, validates,
self-reviews, and offers to create a draft PR. Auto-detects stack (Flutter,
Kotlin, Python, Node, Go, …). Also handles **multi-repo tickets** — plans
deploy order (backend-first), implements sequentially with checkpoints, and
verifies cross-repo contracts. **Bug / support tickets** auto-investigate
first (error tracker, codebase search, data layer) to determine root cause
and target repo(s) before planning.

```
/start WEB-1246 web
/start API-456 api
/start MOB-123 mobile
/start INF-99 api,infra                   # multi-repo
/start BUG-663                            # auto-investigates first
```

### `/ship-pipeline`
End-to-end ticket pipeline. Carries a Jira ticket from pickup through plan,
implementation in a git worktree, QA, draft PR and seven days of post-merge
monitoring, with its state in `~/.claude/work/<KEY>.md`. `ship-up` opens a
tmux session whose loop window runs `ship-watch`, a token-free shell watcher
that starts a fresh headless `claude -p` tick (`ship-tick`) only when
`ship-state pending` lists work; each tick ends with `TICK DONE`. Unattended
ticks park at a gate (plan approval, publish, push, Jira writes) instead of
acting, and `/ship-pipeline` in the second window clears them. Details in
[SHIP.md](SHIP.md).

```
/ship-pipeline                                     # what changed, what's waiting on you
/ship-pipeline API-42                              # start or resume a ticket
/ship-pipeline API-42 abandon
```

### `/monitor`
Runs a shipped ticket's monitoring spec (Sentry, a read-only SQL source,
PostHog, GitHub) against a pre-merge baseline and logs `ok`, `regression`
or `unavailable`. Read-only; regressions go through `/ship-pipeline`'s `jira-write`
gate.

```
/monitor API-42
/monitor due
```

### `/pr`
Commit + draft PR + CI status. Reviews diff against the base branch to
catch unrelated changes, confirms staging, pushes, creates a draft PR with
a formatted title. Also supports reading review comments, implementing
fixes, and watching CI.

```
/pr web create
/pr api review
/pr api fix
/pr ci --watch
```

### `/verify`
Parallel implementation verification. Spawns up to 3 agents:
`test-analyzer`, `ticket-matcher`, `visual-health`. Flags: `--quick`,
`--fix`, `--visual-only`.

```
/verify web /dashboard
/verify api --quick
/verify --visual-only
```

### `/demo` *(auto-trigger)*
Records a presentation-grade `.webm` of a browser UI flow with Playwright:
visible cursor, click ripples and step captions. Samples frames to check
the overlay rendered before reporting the file. `--fast` skips the overlay.

```
/demo log in, open /settings and toggle dark mode
/demo --fast check the dashboard renders
```

### `/review-pr`
Team-based PR review. Spawns UX, Code, and QA reviewer agents in parallel.
Auto-detects UI changes for a Playwright visual walkthrough. Posts the
review directly to the PR.

```
/review-pr <owner>/<repo>#42
/review-pr https://github.com/<owner>/<repo>/pull/1847
```

---

## Investigation

### `/investigate` *(auto-trigger)*
Cross-project bug investigation. Checks ticket system, error tracker,
codebase, optionally data warehouse; produces a triage report + fix plan.

```
/investigate MOB-4521
/investigate BUG-6463
/investigate "checkout fails after selecting option X"
```

### `/jira` *(auto-trigger)*
Ticket lookup, search, transitions and edits. Prefers the `acli` CLI
(Markdown descriptions go through `scripts/md-to-adf.py`), falls back to
the Atlassian MCP. Maps prefixes to codebases.

```
/jira WEB-1246
/jira "my open issues"
```

### `/sentry` *(auto-trigger)*
Error tracker. Prefers the `sentry` CLI, falls back to the MCP. Maps
shortnames to projects, and covers the traps in reading counts
(non-member projects omitted, releases without traffic, issue ids that
change per deploy).

```
/sentry api
/sentry "NullPointerException in OrderService"
```

### `/explore-repo` *(auto-trigger, fork)*
Repository onboarding. Detects stack, structure, entry points, deps.

```
/explore-repo demo-api
/explore-repo <owner>/<repo>
```

### `/snowflake`
Query Snowflake for debugging and analytics. Uses `snowsql` with SSO.

```
/snowflake "top users by activity this week"
/snowflake "SELECT * FROM PROD.DOMAIN.USERS WHERE id = 12345 LIMIT 10"
```

### `/clickhouse` *(auto-trigger)*
Read-only ClickHouse queries via `clickhouse client`. Bakes in the rules
that otherwise return silently wrong numbers: deduplicate CDC-replicated
tables with `argMax`, filter soft deletes, discover columns instead of
guessing, `uniqExact` on fan-out models, date filter first.

```
/clickhouse "orders created per day last week"
/clickhouse --staging "SELECT … FROM db.table WHERE id = 42"
```

### `/posthog`
Query PostHog for feature flags, experiments, events. Prefers
`posthog-cli api`; the MCP is added on demand.

```
/posthog <flag-name>
/posthog "conversion funnel for checkout"
```

### `/sonarqube`
Code-quality metrics, issues, and quality gates.

```
/sonarqube api
/sonarqube web issues
```

---

## Build / Test / Analyze

### Kotlin
```
/kt build api
/kt build api some-module
/kt test api --tests "OrderServiceTest"
/kt analyze api --auto-correct
/kt docker api postgres
```

### Flutter
```
/flutter build mobile
/flutter test mobile test/features/account/
/flutter analyze mobile
```

### Python server
```
/server test -k users
/server analyze
/server docker
```

### E2E
```
/e2e-test web --headed
```

---

## Release

### `/release`
Create release tags. Never pushes automatically.

```
/release api v1.15.0
/release api module-name v1.8.0
```

---

## Prerequisites

All skills require:
- GitHub CLI (`gh`) authenticated
- Relevant repos cloned locally (auto-discovered by `install.sh` — repos can live anywhere)

Some skills additionally need:
- **Jira**: `acli` authenticated, or the Atlassian MCP (`docs/MCP-SETUP.md`)
- **Sentry**: the `sentry` CLI, or the Sentry MCP
- **Figma / PostHog / Notion**: MCP servers configured (`docs/MCP-SETUP.md`); Figma and PostHog on demand
- **ClickHouse**: `clickhouse client` and a read-only user
- **Kotlin skills**: correct JDK for the target project
- **Flutter skills**: FVM installed with correct Flutter SDK
- **Snowflake**: `snowsql` installed with a named connection configured
- **Visual review**: Playwright MCP server
- **Demo recording**: Playwright (project install or `npx`) plus its ffmpeg
