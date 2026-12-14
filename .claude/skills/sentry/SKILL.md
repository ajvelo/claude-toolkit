---
name: sentry
description: Check Sentry for production errors across all projects
when_to_use: User says "check sentry", "production errors", "what is failing", or names a Sentry issue id.
argument-hint: "[issue-id, search-query, or project-shortname]"
---

## Sentry Production Monitoring

**Organization:** set via `SENTRY_ORG` env var (or configured in your
Sentry MCP server connection — see `docs/MCP-SETUP.md`).

**Argument:** $ARGUMENTS

## Tooling

Prefer the `sentry` CLI (npm package `sentry`) over the MCP when it is
installed. Log in once with `sentry auth login --read-only`; add `--json`
to everything.

```bash
sentry issue list $SENTRY_ORG/<project> -q "is:unresolved <terms>" --period 14d --json
sentry issue view <SHORT-ID> --json
sentry issue events <SHORT-ID> --json
sentry issue explain <SHORT-ID>                     # Seer analysis
sentry explore $SENTRY_ORG/<project> -F title -F "count()" -F "count_unique(user)" -s "-count()" --period 7d --json
```

`--period` also takes absolute ranges (`2026-01-01..2026-01-07`). Resolve,
archive and merge are writes: confirm first.

**`explore` silently drops projects whose team you are not on.** Per
project it returns a 400; org-wide it just omits them, which reads like zero
errors. `issue list`/`view` work everywhere. Check membership with the
CLI's `project list` subcommand (`--json --fields slug,isMember`), and treat
a missing row as "unavailable", never as 0.

## Project Mapping

Resolve repo paths from `~/.claude/project-repos.json`. The Sentry slug may
differ from the repo shortname — maintain the mapping below as
projects are added.

| Shortname | Sentry slug |
|-----------|---------------------|
| mobile    | `demo-mobile`       |
| web       | `demo-web`          |
| api       | `demo-api`          |
| server    | `demo-server`       |

(Infra / Terraform has no Sentry slug; add/remove rows to match yours.)

## Actions

### No argument — recent issues across projects
Search for recent unresolved issues across all monitored projects.

### Project shortname (e.g. `api`, `web`)
Show recent issues for that specific project.

### Issue ID
Get detailed information:
- Full stack trace
- Affected users count
- First/last seen dates
- Seer AI analysis (if available)

### Search query (e.g. `checkout failed`, `null pointer`)
Search across projects for matching issues.

## Analysis Steps

1. **Identify** — get issue details and stack trace
2. **Assess impact** — users affected, frequency, trend
3. **Root cause** — use Seer AI analysis if available
4. **Locate in code** — find the relevant code using the resolved repo path
5. **Suggest fix** — provide an actionable next step

## Reading the numbers

- **Zero events after a fix proves nothing until the fixed release carries
  traffic.** Mobile releases roll out over weeks. Count per release
  (`issue:<ID>` by `release`) against the project's per-release totals, and
  find the fixing release with `git tag --contains <commit>`, not the merge date.
- **One issue can merge unrelated failures** when the title is an obfuscated
  type name (minified JS, obfuscated Flutter builds rename classes per build).
  Break it down by `error.value` and `os.name` before trusting the title or Seer.
- **A shared DSN with no `environment` set** tags staging and preview errors
  as `production`. Corroborate with release and URL before calling a prod incident.
- **A known error can come back under a new issue id after each deploy.** A
  "new issue since merge" check then flags a regression on every release —
  match on known titles, not ids.
- **No Sentry user set means `userCount` is always 0**, so a `userCount >= N`
  threshold never fires. Judge on event counts instead.
- **Missing performance spans on backends** mean slow-endpoint analysis has to
  start from the frontend's spans. Latency that scales with rows per page is an N+1.

## Output Format

For each issue:
- **ID & Title**
- **Project:** [shortname] ([sentry slug])
- **Impact:** X users, Y events
- **Stack trace summary**
- **Relevant code location** (absolute path from the project registry)
- **Suggested fix**
