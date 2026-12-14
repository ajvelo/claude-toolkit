---
name: jira
description: Look up or work with Jira issues across all projects
when_to_use: User mentions a ticket key (MOB-123, API-42) or asks to look up, search, transition or edit an issue.
argument-hint: "[issue-key or search query]"
---

## Jira Integration

**Query:** $ARGUMENTS

## Tooling

Prefer Atlassian's **`acli`** CLI when it is installed and authenticated
(`acli jira auth status`); fall back to the Atlassian MCP otherwise.

```bash
acli jira workitem view KEY-123 --json
acli jira workitem search --jql '<JQL>' --fields key,summary,status
acli jira workitem transition --key KEY-123 --status "<exact status name>" --yes
acli jira workitem comment create --key KEY-123 --body "…"
```

**Descriptions:** acli stores a Markdown file verbatim, so raw `##`/`**`
show up in Jira. Convert to ADF first:

```bash
python3 scripts/md-to-adf.py body.md > out.json
acli jira workitem edit --key KEY-123 --description-file out.json --yes
```

Reads are fine; confirm before any write (edit, transition, comment, link).

### acli / REST quirks

- **Transitions need the exact status name** of the workflow (e.g. `In Review`
  vs `Review`). A near miss fails with the misleading "No allowed
  transitions found". List real ones with `GET /rest/api/3/issue/KEY/transitions`;
  `POST` the same URL with `{"transition":{"id":"<id>"}}` as a fallback.
- **`workitem create` never sets a sprint**, and `--parent <epic>` doesn't
  inherit one, so the ticket is missing from the board. Add it with
  `POST /rest/agile/1.0/sprint/<id>/issue` `{"issues":["KEY-1"]}` (204). Read
  the active sprint from `GET /rest/agile/1.0/board/<id>/sprint?state=active`,
  never a recorded id. JQL `sprint = <id>` can lag right after; verify on the
  issue's sprint custom field, which `acli --json` does not return.
- **Link direction is easy to invert.** Verify any `link create` by viewing
  the target's `issuelinks`. Over REST, `POST /rest/api/3/issueLink` with
  `{"type":{"name":"Blocks"},"inwardIssue":{"key":A},"outwardIssue":{"key":B}}`
  means "A blocks B".
- **Sub-task → Story can't be done with an issue edit** (`parent: null` is
  refused). Use `POST /rest/api/3/bulk/issues/move` and poll the returned
  task; it re-notifies watchers and drops the sprint, so warn first and
  re-add the sprint after.

## Ticket prefix → project mapping

Resolve repo paths from `~/.claude/project-repos.json`. The `JIRA_HOST`
env var controls the Atlassian host (see `docs/MCP-SETUP.md`).

| Prefix  | Jira project | Codebase (shortname)          |
|---------|--------------|-------------------------------|
| `MOB-`  | MOB          | mobile (Flutter)              |
| `WEB-`  | WEB          | web (Next.js)                 |
| `API-`  | API          | api (Kotlin/Ktor)             |
| `SRV-`  | SRV          | server (Python/FastAPI)       |
| `INF-`  | INF          | infra (Terraform/Helm)        |

Customise this table to match your projects.

## Actions

### Issue key (e.g. `MOB-1234`, `API-42`)
Show:
- Summary + description
- Status + assignee
- Priority + labels
- Linked issues + comments
- Which codebase it maps to (from the table above)

### Search query
Natural language or JQL:
- "my open issues"
- "bugs in api"
- `project = MOB AND status = "In Progress"`
- `assignee = currentUser() AND sprint in openSprints()`

## Output format

For each issue:
- **Key:** TICKET-123
- **Summary:** brief title
- **Status:** current status
- **Assignee:** who's working on it
- **Priority:** priority level
- **Project:** which codebase (from mapping)
- **Link:** `https://$JIRA_HOST/browse/TICKET-123`

If the issue relates to code, suggest searching the relevant codebase paths.
