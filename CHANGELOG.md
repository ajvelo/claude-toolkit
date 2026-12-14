# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] — 2026-12-14

### Added
- `scripts/add-project.sh`: point it at any repo to detect the stack (Flutter/Dart, Node/TS, Gradle/Android, Swift/iOS, Python, Go, Rust, PHP, Ruby, Terraform), register it in `repos.conf` and the `AGENTS.md` table, and write a starter `projects/<name>.md`. `--remove-examples` drops the demo projects. `repos.conf` rows can name `owner/repo`.
- `/ship-pipeline` ticket pipeline: pickup → plan → implement → draft PR → QA → post-merge monitoring → close, with per-ticket state files and an unattended tmux loop (`ship-up`, `ship-down`, `ship-loop`)
- Token-free loop: `ship-watch` starts a fresh headless tick (`ship-tick`) only when `ship-state pending` has work; one cost line per tick in `ticks.log`
- `ship-publish` (JSON plan → commits + draft PR, optional stacked PRs), `ship-state prs` / `log`, `ship-loop kick`
- `ship-agent-model.sh` hook: unattended ticks must name a model for every subagent
- Audit passes (before ready and live after deploy), a ready checklist, `/simplify` on every draft PR, a ~400-line PR size limit and stacked PRs
- `/monitor` skill for post-merge checks against a pre-merge baseline
- `ship_guard.py`: blocks commits, pushes, PR/issue writes, Jira writes, `ship-publish` and database shells while `SHIP_UNATTENDED=1`
- Skills: `/demo` (Playwright screen recording with cursor and captions) and `/clickhouse` (read-only analytics)
- `AGENTS.md` as the root instruction file (`CLAUDE.md` imports it), with pull-request and working-practice rules
- Scripts: `memory-sync.sh` + `memory_index.py` (one auto-memory across machines), `claude-cost.py` (spend by role and model), `check-registry-sync.sh`, `md-to-adf.py`
- `knowledge/dev-tooling-reference.md` and more tool- and language-level gotchas across the knowledge base
- CI: Python tests, shell tests, registry sync; actions pinned to commit SHAs

### Changed
- The pipeline skill is `/ship-pipeline`, not `/ship`: Claude Code's built-in `/ship` shadows a skill of that name
- Skills prefer CLIs (`gh`, `acli`, `sentry`, `posthog-cli`) over MCP servers; all skills have `when_to_use`
- `verify` and `review-pr` use the `Agent` tool with worktree isolation
- `bash-safety.sh` checks protected-branch deletes per command segment; `pre-compact.sh` builds valid JSON with `jq`
- `ship-state pending` ignores code-owner gates and optional checks, and flags tickets whose PR already merged

## [0.1.0] — 2026-04-21

### Added
- 17 slash-command skills covering ticket-to-PR workflow, investigation, build/test, release, onboarding
- 12 specialist sub-agents (Kotlin, Flutter, TypeScript, Python, E2E, code/qa/ux review, database, Kafka)
- 7 safety hooks: bash-safety, write-guard, auto-format, bash-triage, notification, statusline, pre-compact
- Generic installer with auto-discovery of repo paths across `$HOME`, `~/code`, `~/projects`, custom search paths
- 5 example project instruction files (mobile, web, api, server, infra)
- Knowledge base with starter gotchas and a worked Python-async reference
- MCP server templates for Sentry, Atlassian, Figma, PostHog, Notion, context7, Chrome DevTools, Playwright
- GitHub Actions CI: shellcheck, JSON validation, SKILL/agent frontmatter validation, installer smoke test

[Unreleased]: https://github.com/ajvelo/claude-toolkit/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/ajvelo/claude-toolkit/releases/tag/v0.1.0
