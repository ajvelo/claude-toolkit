# /ship-pipeline: a ticket pipeline that runs while you're away

`/ship-pipeline` takes a Jira ticket through **pickup → plan → implement → draft PR → QA → post-merge monitoring → close**. A shell watcher in a tmux window starts an unattended tick (a fresh headless Claude session) only when there is work; you approve every step that leaves your machine from a second window. Each ticket's progress lives in one markdown file, so any session (or a fresh one after a crash) can pick it up exactly where it stopped.

![/ship-pipeline demo](../assets/ship-demo.gif)

*The `ship-state` and guard output in the demo is real, run against the made-up tickets in [`examples/ship-demo/`](../examples/ship-demo/). The Claude session in the middle is a scripted replay. Rebuild it with [`examples/ship-demo.sh`](../examples/ship-demo.sh).*

## What it never does alone

Commit, push, open or edit PRs, write to Jira, or open a database shell. In a tick a hook (`hooks/ship_guard.py`, called from `bash-safety.sh` when `SHIP_UNATTENDED=1`) denies those commands, including `ship-publish`, and the ticket **parks** at a gate instead. A second hook (`hooks/ship-agent-model.sh`) denies any subagent the tick spawns without naming its model, so planning and implementation never silently run on the tick's cheaper model. The tmux status bar shows `ship:N waiting` until you clear it with `/ship-pipeline`. Reviewing and merging always stay with you.

| Gate | You see | You choose |
|---|---|---|
| `plan-approval` | the plan and the monitoring spec | loop implements · I'll drive · revise · drop |
| `publish` | diff stat, commit message, PR title + body, QA results | commit + push + draft PR · commit only · revise |
| `push` | the CI fix, or the `/simplify` fixes | push · revise |
| `qa-failed` | the failing check and a proposed fix | fix · accept with a reason · drop |
| `jira-write` | every queued comment and status change | post all · edit · drop |
| `close` | outcome summary after monitoring | close · keep monitoring |

## Set up

1. Run `./install.sh`. It links `ship-state`, `ship-up`, `ship-down`, `ship-work`, `ship-loop`, `ship-watch`, `ship-tick`, `ship-publish`, `ship-qa`, `ship-media` and `ship-jira` into `~/.local/bin`, and registers `ship-agent-model.sh` as a `PreToolUse` hook on `Agent`.
2. Jira: the loop's shell scripts can't call an MCP server, so set `JIRA_HOST` (e.g. `yourteam.atlassian.net`), `JIRA_EMAIL` and `JIRA_API_TOKEN` in `~/.zshenv` (or `~/.bashrc` above its interactive-only guard on Linux).
3. Optional for QA: `ship-qa setup` installs Playwright and headless Chromium in your home folder. Per repo, set `SHIP_QA_PREVIEW_<SHORTNAME>` (a URL with `{pr}` in it) and `SHIP_QA_BASE_<SHORTNAME>`, plus `SHIP_QA_ALLOWED_HOSTS` (a regex of the hosts checks may visit).
4. Optional for monitoring: `SENTRY_ORG` and a Sentry token, `POSTHOG_HOST` + `POSTHOG_PROJECT_ID` + `POSTHOG_PERSONAL_API_KEY`, and `SHIP_SQL` pointing at a script that runs one query against a **read-only** source.
5. `cp templates/tmux.conf ~/.tmux.conf` for the status bar and Option-1/Option-2 window switching.
6. Optional tuning: `SHIP_TICK_MODEL` (default `sonnet`) and `SHIP_TICK_EFFORT` (default `low`) for the tick's orchestrator; `SHIP_WATCH_INTERVAL` (300s) and `SHIP_WATCH_BACKOFF` (1800s, how long an unchanged set of work waits before it is retried); `SHIP_WORK_AUTOCOMPACT` (e.g. `300000`) to compact the long-lived work window early; `SHIP_COAUTHOR` and `SHIP_NO_COAUTHOR_REPOS` for `ship-publish`'s commit trailer.

It runs on macOS or Linux. On an always-on box it keeps working while your laptop sleeps; there, run `ship-media` on your laptop with `SHIP_REMOTE=user@box` to fetch QA videos.

## Run it

```bash
ship-up          # tmux session "ship": window 1 = the watcher, window 2 = you
```

| In the `work` window | To |
|---|---|
| `/ship-pipeline` | see what changed since you last looked, and clear what's waiting |
| `/ship-pipeline API-42` | start a ticket, or resume one that's parked |
| `/ship-pipeline API-42 abandon` | drop a ticket |
| `/monitor API-42` | run a merged ticket's production checks now |

Give the loop work by adding the `claude-ready` label to a ticket assigned to you in **To Do**; it picks up at most two per tick. `ship-down` stops the watcher and the work Claude (tickets stay on disk), `ship-loop status` tells you whether the watcher and a tick are really running, and `ship-loop kick` starts a tick now.

**Why a watcher, not `/loop`.** An idle `/loop` session still pays for a model turn every wake-up and its context grows for days. `ship-watch` runs `ship-state pending` every 5 minutes in plain shell, and only starts `ship-tick` when a line is actionable; PRs waiting on review or CI cost nothing. Each tick is a fresh `claude -p` session that ends when its report's last line is `TICK DONE`, so subagents it started in the background finish first.

| Log | What |
|---|---|
| `~/.claude/work/watch.log` | every watcher check: idle, backing off, or the work that started a tick |
| `~/.claude/work/ticks.log` | one line per tick: times, exit code, cost, tokens, turns and its summary |
| `~/.claude/work/ticks/` | the last 200 ticks' final result event (JSON) |
| `~/.claude/work/issues.log` | problems the pipeline hit with its own instructions |

`SHIP_WATCH_DRY=1 ship-watch --once` shows what the watcher would do without starting anything.

## How a ticket moves

- **pickup**: reads the ticket, routes it to repos with `/start`'s routing rules, and asks questions if there are no acceptance criteria.
- **plan**: writes the plan, a QA plan, and a **monitoring spec**: what "broken in production" would look like for this change.
- **implement**: in a git worktree, never your checkout. Code, tests, the repo's own checks, then QA on localhost.
- **pr**: after you approve publish, `ship-publish` turns a small JSON plan into commits and a draft PR (and links it into a GitHub stack when it sits on another PR). The loop then runs `/simplify` once on the diff, watches CI, re-runs QA on each new commit against the PR preview, records before/after videos, and has a fresh agent audit the change. When CI finishes green it runs the ready checklist; you mark the PR ready.
- **merge**: the ticket moves to Done in Jira (queued for your OK) and monitoring starts. A ticket with several PRs waits for the last one.
- **monitor**: runs the monitoring spec every 6 hours for 7 days, against a baseline from before the merge, and walks the change on production once after it deploys. A regression queues a Jira comment for you to approve.
- **close**: removes the worktree and archives the state file.

The skill files are in [`.claude/skills/ship-pipeline/`](../.claude/skills/ship-pipeline/) (`SKILL.md`, `stages.md`, `qa.md`) and [`.claude/skills/monitor/`](../.claude/skills/monitor/). Problems the pipeline hits with its own instructions are logged to `~/.claude/work/issues.log`, so you can fix the skills rather than the symptoms.

## Tests

```bash
python3 -m unittest tests/test_ship_guard.py tests/test_ship_tick.py
bash tests/ship-state.test.sh     # ship-state, ship-watch (dry run), ship-tick and ship-publish (dry run)
```
