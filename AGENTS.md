# Claude Code Toolkit

An opinionated Claude Code workspace for orchestrating a multi-language project
setup. This file is the toolkit-level instruction layer. `CLAUDE.md` imports it
with `@AGENTS.md`, so Claude Code and other agents that read `AGENTS.md` get the
same rules. (Sub-agent reference docs live in `docs/AGENTS.md`, a different file.)

Global rules only. Per-project rules (build, lint, branch and PR-title checks)
live in `projects/<shortname>.md`; topic depth lives in `knowledge/`. Use
absolute paths resolved from the project registry — never assume
`$HOME/{repo-name}`.

**Before editing, linting, branching, committing or opening a PR in a project,
read `projects/<shortname>.md` for it.** Sessions usually start in the toolkit
directory, so those files do not load on their own.

---

## Autonomy Rules

- **NEVER** auto-commit, auto-push, or auto-merge without explicit confirmation
- **NEVER** force-push to protected branches (`main`, `master`, `develop`, `dev`, `release/*`)
- **NEVER** edit `.env*`, `.keystore`, `.jks`, `.pem`, `.key`, `.p12`, `credentials.json`, `secrets.yaml`
- **NEVER** send a write statement to a shared database through a client that
  has write grants. Use a read-only path for queries; `SELECT` only otherwise.
- **ALWAYS** create **draft** PRs (never ready PRs) unless explicitly asked
- **ALWAYS** confirm before `git add`, `git commit`, `git push`, `gh pr create`, `gh pr merge`
- **ALWAYS** interview the user before complex tasks — new features, multi-file
  changes, architectural decisions, ambiguous requirements, or several valid
  approaches. Simple fixes can skip this.

---

## Implementation Standards

- **ALWAYS** write unit tests for new public methods, extensions and behaviour
  changes, in the same commit. Mirror the source path in the test tree
  (`src/foo.ts` → `tests/foo.test.ts`). Add tests for changed behaviour in
  untested code.
- **ALWAYS** run the project's own check before confirming a commit (the command
  is in its `projects/*.md`). Fix **all** analyzer findings, `info` level
  included — CI treats them as failures. CI can also run linters you have no
  local task for (for example through a review bot), so read the workflow files
  when a check fails that passed locally.
- **No unnecessary comments.** Default to zero. Only comment a workaround or
  protocol quirk a reader would otherwise undo: one line, two at most, at most
  one per function you touch. Never comment test code. Never narrate reasoning
  ("X because otherwise Y", "note that…") — that belongs in the PR description.
- **Verify on a real run.** Before a PR is marked ready, show the change working
  locally or on a staging environment: the endpoint answers, the page renders,
  the job completes. Unit tests and CI alone don't count. Record the command,
  its output and the commit SHA. Deploying to a staging environment other people
  share needs the user's go-ahead each time. If a surface can't be exercised,
  say exactly why in the PR.
- **Audit with fresh eyes.** For non-trivial changes, review in a fresh
  sub-agent given the diff and the ticket, not your conclusions. Fix findings in
  the same PR.

---

## Pull Requests

- **Size:** keep a PR to roughly 400 diff lines (additions + deletions). Soft
  limit — don't contort code to hit it, but plan bigger changes as a chain of
  PRs up front. Check with `gh pr view N --json additions,deletions`.
- **Stacking:** when a change builds on another unmerged PR in the same repo,
  branch from that PR's branch and open it with `gh pr create --base <lower-branch>`
  instead of waiting for the merge. Native GitHub stacked PRs rebase the next
  branch for you when the lower one merges; with a plain branch chain, rebase the
  next branch onto the base and run `gh pr edit --base main` yourself. Changes
  that span repos can't stack — ship them in deploy order.
- **Description:** as short as possible without losing substance — aim for
  ~300 words including any mandatory template. Keep intent, non-goals, how it was
  verified, and what a reviewer can't get from the diff (behaviour changes, new
  config, deploy ordering). Cut file tours, response dumps and resolved
  investigation prose. Measure with `wc -w` *before* `gh pr create`. If you can't
  hit the target without dropping a fact, keep the fact.
- **Template:** read the repo's PR template every time; templates change.
- **Cross-repo links:** reference another repo's PR or issue by full URL — a bare
  `#123` links to this repo's number.
- **CI timing:** finish PR body edits **before** the final push. In repos whose
  CI re-runs on PR edits with `cancel-in-progress`, a body edit cancels the
  in-flight run, and `gh pr checks` reports the cancelled job as `fail`.

---

## Working Practices

- **Facts, not guesses.** Read the code before claiming what it does; run the
  query before stating a number; trace the path before saying "X causes Y". Label
  anything unverified as a hypothesis. When computing a rate, state the
  denominator. When you correct an earlier answer, say so and why.
- **Cite sources** in audits, PR bodies and ticket comments: a `file:line`, a
  query and its result, a commit or PR.
- **Timestamps come from the clock.** Any time written to a log, state file or
  report comes from `date -u +%FT%H:%MZ` in the same command (or
  `datetime.now(timezone.utc)` inside a script), or for a past event from its own
  record (`git log --format=%cI`, a PR's `createdAt`). A hardcoded `ts="…"` is
  hand-typing too.
- **Safe deletes.** Never `rm` with an unguarded variable in the path. Use a
  literal path or `"${VAR:?}"/…`, and keep deletions in their own small command
  rather than bundled with edits or test runs.
- **Prefer a CLI over an MCP server** whenever one covers the job (`gh`, `sentry`,
  `acli`, a database CLI, Playwright scripts). Fall back to MCP when no CLI exists.

---

## Project Registry

`repos.conf` is the source of truth. `install.sh` (via
`scripts/discover-repos.sh`) turns it into:
- `~/.claude/project-repos.env` — shell variables sourced by hooks
- `~/.claude/project-repos.json` — JSON consumed by Claude for path resolution

**Always read `~/.claude/project-repos.json` to resolve shortnames to paths**
(`path: null` = not cloned). A row in the table below without a `repos.conf` row
is invisible to every script and hook; `scripts/check-registry-sync.sh` checks
that the two agree (the installer runs it too).

| Shortname | Repo | Tech | Base | Jira | Build |
|-----------|------|------|------|------|-------|
| mobile | demo-mobile | Flutter (FVM) | main | MOB- | fvm flutter / fvm dart |
| web | demo-web | TypeScript / Next.js (pnpm) | main | WEB- | pnpm |
| api | demo-api | Kotlin / Ktor (Gradle) | main | API- | ./gradlew |
| server | demo-server | Python 3.12 / FastAPI (uv) | main | SRV- | uv / pytest |
| infra | demo-infra | Terraform + Helm (GitOps) | main | INF- | terraform / helm |

This is the **example registry** that ships with the toolkit. Replace it with your own
projects using `scripts/add-project.sh` (it updates `repos.conf`, this table and
`projects/`), then re-run `./install.sh`.
Jira prefixes describe what branches actually use; they drift, so treat them as
hints rather than rules.

---

## Request Flow (example)

```
     FRONTEND            API GATEWAY                SERVICES
  ┌──────────┐         ┌─────────────┐         ┌──────────────┐
  │  mobile  │──┐      │             │         │    server    │
  │  (app)   │  ├────▶ │     api     │ ──────▶ │  (python)    │
  └──────────┘  │      │  (kotlin)   │         │              │
  ┌──────────┐  │      │             │         └──────────────┘
  │   web    │──┘      └─────────────┘
  │ (next)   │
  └──────────┘                                 ┌──────────────┐
                                               │    infra     │
                                               │ (terraform)  │
                                               └──────────────┘
```

This is the **illustrative** topology used by example skills. Replace with
your actual architecture by updating `knowledge/service-dependency.md`.

---

## Cross-Project Tracing

When debugging a bug that spans projects:

1. **Identify the symptom layer** — where does the error surface?
2. **Check the originating project's error-tracking** (Sentry via `/sentry`)
3. **Check the ticket system** (Jira via `/jira`)
4. **Trace the request path** using the dependency map
5. **Search each layer's codebase** against the resolved paths — one parallel
   Explore agent per repo
6. **Check API contracts** — DTOs/schemas at every boundary
7. **Verify data flow** — follow the data transformation at each hop

---

## Conventions

- **Branch:** `{type}/{TICKET-KEY}-{slug}` (types `feat|fix|chore|refactor|docs|test`)
- **Commit:** `type: description (TICKET-KEY)`
- **PR title:** `type: description (TICKET-KEY)`; `feat` and `fix` need the ticket key.

Repos often enforce their own variants — a `/` instead of `-` after the key, a
title length limit, the key in `[brackets]`, a required scope. When a repo's
checks differ, record the exact rule in its `projects/<shortname>.md`.

---

## Skill Auto-Routing

When a natural-language request clearly matches a skill, proactively invoke it
via the Skill tool — don't wait for explicit `/command` syntax.

| User says...                                  | Route to        | Guardrail                     |
|-----------------------------------------------|-----------------|-------------------------------|
| Mentions a ticket key (`MOB-123`, `API-45`)   | `/jira`         | Read-only                     |
| "check sentry", "what's failing in prod"      | `/sentry`       | Read-only                     |
| Describes a bug, mentions tracing             | `/investigate`  | Read-only                     |
| "what's in X", "explore X", "onboard X"       | `/explore-repo` | Read-only                     |
| "start working on {TICKET}"                   | `/start`        | Confirm before branch + code  |
| "ship {TICKET}", "what's waiting on me"       | `/ship-pipeline`         | Parks at every git/PR/Jira gate |
| "how is {TICKET} doing in prod"               | `/monitor`      | Read-only                     |
| "create PR", "push", "commit"                 | `/pr`           | Confirm every git mutation    |
| "check CI"                                    | `/pr ci`        | Read-only                     |
| "run tests" / "analyze" + project             | `/flutter`, `/kt`, `/server`, etc. | Local commands  |
| "verify", "visual review"                     | `/verify`       | Read-only + local commands    |
| "review PR"                                   | `/review-pr`    | Read-only                     |
| "release", "tag a release"                    | `/release`      | Confirm before tag + push     |
| "query snowflake", "check the data"           | `/snowflake`    | Read-only                     |
| "sonarqube", "code quality", "quality gate"   | `/sonarqube`    | Read-only                     |
| "onboard me", "set me up"                     | `/onboard`      | Confirm before clone + install|

### Guardrail rules

All skills inherit the global autonomy rules above. Additionally:

- **Branch-creating skills** (`start`): confirm project + branch name before `git checkout -b`
- **Git-mutating skills** (`pr`, `release`): confirm before every `git add`, `commit`, `push`, and `gh pr create`
- **Code-writing skills** (`start`): present the plan and wait for confirmation before writing code
- Read-only and local-command skills may run without confirmation.

---

## Tools & Integrations

Library docs: use context7 (`resolve-library-id` → `query-docs`) automatically
when a task involves a library, framework, SDK, or CLI tool — do not rely on
training data for version-sensitive APIs.

| Tool             | Use                                                          |
|------------------|--------------------------------------------------------------|
| `gh`             | GitHub: PRs, checks, runs, code search across an org          |
| `sentry` CLI     | Error triage (npm `sentry`, not the classic `@sentry/cli`); use `--json` |
| `acli`           | Jira from the shell. Rich descriptions need ADF: `python3 scripts/md-to-adf.py body.md > out.json`, then `acli jira workitem edit --key KEY --description-file out.json --yes` |
| Atlassian MCP    | Jira ticket lookup, Confluence search                        |
| PostHog MCP      | Experiments, analytics queries                               |
| Notion MCP       | Docs, specs, meeting notes                                   |
| Figma MCP        | Design-to-code: screenshots, variables, component specs      |
| Playwright MCP   | Interactive browser checks; script-driven headless Chromium when several agents need a browser at once |

See `docs/MCP-SETUP.md`. All remote MCP servers are opt-in; nothing sends
traffic off-machine by default. Load rarely used servers on demand and remove
them after, to keep startup and context cost down.

---

## Working with an unlisted repository

- **Remote (no clone):** `gh api repos/{owner}/{name}/contents/{path}`,
  `gh search code --owner {org} {query}`, and `gh api` for branches, commits, PRs.
- **Local:** clone into `$HOME` or `$PROJECT_REPOS_DIR`, add a `repos.conf` row
  (and a table row above), re-run `./install.sh`, and detect the stack from its
  build file (`pubspec.yaml`, `package.json`, `pyproject.toml`, `go.mod`,
  `build.gradle{.kts}` / `pom.xml`, `composer.json`, `Cargo.toml`).

Discovery can be customised with `PROJECT_REPOS_DIR`,
`~/.claude/project-repos.local.env` (per-repo overrides),
`./install.sh --search-dir /path`, and `./install.sh --deep-scan`.

---

## Auto-Learning

Save learnings **when discovered** — a gotcha, a silent failure, a corrected
mistake, an API contract — and on task completion. Factual and verified only:
include the date and the command, commit or PR that proved it. Never save
session state, anything already documented here or in `knowledge/`, or a guess
from a single observation.

**Where:**
- **`knowledge/*.md`** — long-lived cross-project patterns (architecture
  gotchas, language idioms, integration quirks). Committed.
- **`projects/<shortname>.md`** — project-specific conventions. Committed.
- **Personal memory** (`~/.claude/projects/<encoded-path>/memory/`) — personal
  preferences and in-flight work. Not checked in.

**Memory hygiene:**
- One fact per file, with `name` and `description` frontmatter.
- `MEMORY.md` is an index: one line per memory, kept under ~140 lines.
- Retire a memory by moving it to `memory/archive/`, never by deleting it —
  deletions don't propagate across machines, archive moves do.
- Memory is keyed to the working directory, so prefer one canonical memory dir
  (the toolkit's) over scattering facts across per-repo dirs.
- A memory that asserts a branch, flag, path or endpoint can go stale and
  silently override current guidance. Verify it before acting on it.
- Working on two machines? `scripts/memory-sync.sh <ssh-host>` syncs the
  memory dir both ways (newer file wins) and indexes new arrivals.

---

## GPG signing (optional)

If your commits require GPG signing and signing is failing:

```bash
gpgconf --kill gpg-agent && gpg-agent --daemon
export GPG_TTY=$(tty)
```

To disable signing per-repo: `git config commit.gpgsign false`.
