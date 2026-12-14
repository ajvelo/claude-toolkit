# /ship-pipeline stage reference

## Stages

*Auto* says whether an unattended tick runs the stage. The model and effort each tick subagent runs on are in the table in `SKILL.md` → *Unattended mode*.

| Stage | Auto | Does | Exits to |
|---|---|---|---|
| `pickup` | yes | `ship-jira view KEY` and `ship-jira comments KEY` (comments often correct or widen the description: fold them into `## Ticket` and quote any that change scope), fill `## Ticket`, `summary`, `type`. Route repos with `/start`'s `ticket-routing.md` + Step 2b. Bug tickets → run the `/investigate` flow and record the root cause. Sparse ticket with no ACs → write the questions into `## Open questions` | `plan`, or park `clarification` |
| `plan` | yes | `/start`'s analysis step. Write `## Plan`, `## Decisions`, the `## QA plan` (see `qa.md`), and the `## Monitoring spec`: this is the only stage that understands the change well enough to say what "broken" looks like. Before writing the spec, read `.claude/skills/monitor/SKILL.md` and use only the query shapes in its source table. For error-tracker counts, check first that your token can see the project; if it can't, leave the count check out and say why in the spec. Size each PR and design any split now (see *PR size and stacks*) | park `plan-approval`, with the → In Progress transition queued (see *Jira status*) |
| `implement` | if `mode: loop` | If `ship-state prs KEY` lists a PR, check `gh pr view <url> --json state` first. A merged PR is never extended: if the worktree holds nothing beyond it, follow *On merge* instead; otherwise branch again from a fresh `origin/<base>` in a new worktree, carry the uncommitted changes over, and add a new `## Repos` row (the next `publish` opens a second PR on the same ticket). Then `/start`'s implementation steps: code + tests, the project's own check command (`/start/validation-commands.md`), self-review, verification agents. Then **QA before publish**: write the web QA scripts from the `## QA plan`, run the `web-local` checks, and record them in `## QA results` (`qa.md`). **Run the change for real** (see *PR size and stacks*) and check `git diff --numstat origin/<base>...` against the size limit. Record everything in `## Verification` | park `publish`, or `qa-failed` |
| `pr` | partly | After `publish`: draft PR via `/pr` rules (`ship-publish` does the commits, push and draft PR from a JSON plan). **Then run `/simplify`** on the PR diff in its worktree (`git diff origin/<base>...HEAD`, after `git fetch`), once per draft PR: skip this step if `## Log` already has a `simplify:` line, and always write one when it runs (`simplify: <head sha> <n> fixed, <m> skipped` or `simplify: <head sha> clean`). Apply only fixes that keep behaviour and stay inside the diff, and note the skipped findings in `## Verification`. Re-run the scoped tests and the repo's check (auto-correcting linters may change files, so check `git status` afterwards). Leave the fixes uncommitted and park `push` with the fix list; the gate covers the commit and the push. If the stage runs in a subagent that can't launch agents, review the four angles (reuse, simplification, efficiency, altitude) yourself, one after another, and say so in the `simplify:` line. Then **auto**: watch `gh pr checks`; on a red check, fix it in the worktree and park `push`. When `pending` reports `CI finished green on <sha>`, run the *Ready checklist* and record in `## Next step` which items pass and which don't. Marking ready is a PR write the tick can't do: leave it for the work window's queue run, without setting `awaiting`. **QA after publish**, for every new head SHA: once the preview is live, run the `web-preview` checks (`qa.md`). A failing check parks `qa-failed`. **Audit before ready** (see *Audit*), once per head SHA that changes behaviour. Detect merge with `gh pr view --json state,mergedAt`. A PR closed without merging → `awaiting: clarification` ("PR closed unmerged: reopen, replace or abandon?") | `monitor` once every PR is merged |
| `monitor` | yes | `/monitor KEY` whenever `ship-state due` lists it. At the first check after the production deploy, also run the **live audit** (see *Audit*) | `close`, or park `jira-write` on regression |
| `close` | no | Post the final mirror line, remove worktrees, add any gotchas to `knowledge/`, `ship-state archive KEY` | `done` |

On merge: set `merged_at`, `monitor_until = merged_at + watch_days`, `next_check = now`, `stage: monitor`, and queue → `Done` (see *Jira status*). When `## Repos` holds more than one PR (multi-repo, a stack, or a follow-up PR on the same repo), all of this waits for the **last** one: fill each row's `Merged` column as it merges, and set `merged_at` to the **first** merge so baselines predate the change. Keep `/start`'s deploy order in `## Repos`.

## Audit

Two passes, so what reaches production is correct and clear to the people who use it. Each runs in a **fresh subagent** that did not write the code, and is given the diff and the ticket, not the implementer's conclusions.

**Before ready** (`pr` stage, every head SHA that changes behaviour). Record one `audit` row in `## QA results`.
- *Correctness:* `/code-review` on `git diff origin/<base>...HEAD`. Look for scoping and permission leaks, arithmetic and rounding, null, empty and error paths, and races.
- *End user:* walk the change on the preview or a local run as each role that sees it. Cover the empty, loading, error and long-content states, and every locale the product ships. Read every string: would someone outside the team understand it without asking? Is a term used the same way as on the neighbouring screens? Is anything shown that the viewer cannot act on (a button that then 403s, a disabled control with no reason)?
- A real bug or a confusing string is fixed in the same PR (back through `implement` and the `push` gate). Anything left becomes a line under the PR's known gaps, and a `## Open questions` entry if a human must decide. A PR does not go ready with an audit finding unaddressed.

**Live** (`monitor`, at the first check after the production deploy, read-only). Repeat the end-user walk on production with real data for the roles the ticket names, using the `## Ticket` acceptance criteria. A discrepancy parks `jira-write` with a drafted follow-up ticket (summary, repro, expected, actual) in `## Pending Jira writes`. Never write to production data.

**Fact-checked, no guesses.** Every finding cites its evidence: a file:line on a named SHA, a query and its result, a screenshot path, or a PR, commit or Jira link. Anything not reproduced is marked *unverified* and never acted on. Before a finding becomes a fix or a follow-up ticket, a second fresh agent re-checks it against the evidence and drops what doesn't hold up. The same rule applies to PR bodies and Jira comments.

**Epic sweep.** For an epic you asked the pipeline to keep moving, audit the shipped surface as a whole once a week: the features together, end to end, as each role. Look for contradictions between screens, copy that drifted, and regressions from later PRs. Log each sweep as a dated line under `## Sweeps` in `~/.claude/work/audits/<EPIC>.md` (create the file to opt an epic in), and draft follow-up tickets the same way.

## Gates

Unattended mode writes the gate into `awaiting` and the exact proposed action into `## Next step`, then stops. Interactive mode asks with `AskUserQuestion`.

| `awaiting` | Ask | Options → effect |
|---|---|---|
| `clarification` | the `## Open questions` | answers into `## Ticket` → `stage: plan` |
| `reassigned` | who it's assigned to now, from `## Open questions` | **Continue anyway** → `assignee_override: yes`, `awaiting` back to the gate named in the question (`none` if it was `none`) · **Abandon** → `KEY abandon` |
| `plan-approval` | show `## Plan` + `## Monitoring spec`, plus the queued → In Progress transition | **Approve, loop implements** → `mode: loop`, `stage: implement` (this also approves creating the branch in a worktree) · **Approve, I'll drive** → `mode: interactive` · **Revise** → feedback into `## Decisions`, back to `plan` · **Drop** → abandon |
| `publish` | diff stat, commit message, branch, PR title + body. Write the body from the target repo's `.github/pull_request_template.md` when it has one (re-read it every time), otherwise `/pr`'s format. Include the QA checks and results. Add the `## QA evidence` section and tell the user how to copy the before/after videos and post them as one PR comment (`qa.md`). On approval, write the plan to `~/.claude/work/<KEY>/publish.json` and run `ship-publish <plan> --dry-run`, then without it | **Commit + push + draft PR** · **Commit only** · **Revise** |
| `push` | first re-check `gh pr view <url> --json state`: if the PR merged or closed meanwhile, don't park `push` on it (see `implement`). Then the CI fix diff, or the `/simplify` fixes with the skipped findings and why | push / revise |
| `qa-failed` | the failing check, its screenshot path and the proposed fix | fix (back to `implement`, loop mode) · accept with a reason in `## Decisions` · drop |
| `jira-write` | every item in `## Pending Jira writes`, together | post all / edit / drop |
| `close` | outcome summary + proposed knowledge/ edits | close / keep monitoring N more days |

Gate approval only covers the action that was asked about. Nothing carries over to the next gate.

## Label queue (intake)

```bash
ship-jira search 'assignee = currentUser() AND labels = claude-ready AND statusCategory = "To Do" ORDER BY priority DESC'
```
At most **2 new tickets per tick**. Never remove the label: that's a Jira write. Whether a state file exists is the dedupe check (look in `done/` too). Tickets already In Progress are skipped, because the pipeline assumes you're working on them yourself.

## Worktrees

Loop-mode implementation never touches your checkout:
```bash
git -C {repo} fetch origin {base}
git -C {repo} worktree add ~/.claude/work/trees/{KEY}-{shortname} -b {branch} origin/{base}
```
- Branch shape follows `/start`'s branch step.
- Install dependencies in the worktree before checking (`pnpm install`, `fvm flutter pub get`, `uv sync`).
- Project instructions don't auto-load for the worktree path. Read `projects/<file>` (column 3 of `repos.conf`) explicitly.
- A repo whose checks run inside a container that mounts your main checkout can't be checked from the worktree with the repo's own compose file. Either run them in an **isolated compose project**: write `~/.claude/work/{KEY}/compose.isolated.yml` (the app and its databases, a private network, no published ports, the worktree bind-mounted), bring it up as `-p $USER-{key}`, run the scoped checks under `nice -n 10`, and always finish with `down -v`, even on failure. Or mark the repo `mode: interactive` in its `projects/*.md`, and park when the plan touches it. Steps that write to shared staging or production data stay interactive.
- At close: `git -C {repo} worktree remove <path>`. Only delete the branch once its PR is merged.

## PR size and stacks

- **Every PR is at most 400 diff lines (additions + deletions)**, or your team's limit. At `plan`, size each PR and design the split then. At `implement`, check `git diff --numstat origin/<base>...` before parking `publish`. If a PR is slightly over, trim tests first: keep the one test that proves the change and drop near-duplicates. Otherwise split it.
- **Split into a stack.** Each PR branches from the PR below it (`git worktree add … -b <branch> origin/<lower branch>`) and is opened with `gh pr create --base <lower branch>`. Then link them as a native GitHub stack with `gh stack link <bottom PR> … <top PR>` (the `github/gh-stack` extension), run inside a clone of that repo; `ship-publish` does this when the plan has `stack_below`. When a lower PR merges, GitHub retargets the next PR to the base branch and rewrites its branch as one new commit: don't push your now-stale local branch. Fetch, check `git diff <old-head> origin/<branch>` is empty, then `git reset --soft origin/<branch>`.
- **Stack same-repo dependencies; don't hold them.** A ticket that needs another ticket's unmerged code in the same repo starts as soon as that PR exists, stacked on its branch. Dependencies across repos stay deploy-ordered.
- **Keep PR descriptions to a few lines**, plus the template's required sections.
- **Every review thread must be resolved before ready.** Once its fix is pushed, resolve it with `gh api graphql -f query='mutation($t:ID!){resolveReviewThread(input:{threadId:$t}){thread{isResolved}}}' -f t=<thread id>`. List the open ones with `reviewThreads(first:50){nodes{id isResolved}}`. Resolving is not a comment. A thread whose finding you decide not to fix stays open, and the user decides.
- **Fix rounds for review findings are small and scoped.** Each round is a fresh `general-purpose` subagent (never a fork, never the work window's own context) given only: the PR URL, its head SHA, the open findings quoted from the latest review, the worktree path and the scoped test/check command. It reads only the files the findings name and their tests. Lint, style, tests, docs or PR description → `model: sonnet`, `effort: medium`; security, correctness, data or architecture → `model: opus`, `effort: high`. It leaves fixes uncommitted and reports the diff; the push follows the usual gate. After 3 rounds on one PR, stop and park `clarification` with the remaining findings and what each round tried.
- **Run the change for real before `publish`**, locally or on staging, not only unit tests: start the service or dev server from the worktree and exercise the changed path. Record the command, its output, the data and the SHA in `## Verification`, and stop what you started. If a surface can't run, say why under the PR's known gaps.

## Ready checklist

Run when `pending` reports CI finished green. A draft is proposed as ready only when all of these hold for the head SHA:
- Required checks green (a code-owner approval gate excepted: it waits on people).
- 0 unresolved review threads.
- Within the size limit, or split into a stack.
- Verified for real (`## Verification`), QA checks pass or are `n/a` (`qa.md`), and the audit row exists with no unaddressed finding.
- If the repo runs an automated reviewer, its review of the head commit has no open warning or critical finding.

Record which items pass in `## Next step`. Marking ready is a PR write: the work window does it, interactive or in the queue run.

## Jira mirror

**One line per comment.** Comment at exactly two moments, queued in `## Pending Jira writes` and posted only through the `jira-write` gate:

| Moment | Text |
|---|---|
| Draft PR opened | `[claude] Draft PR: <url>` (one URL per repo, space-separated) |
| Monitoring ended | `[claude] Monitored <N>d after merge: clean.` or `[claude] Regression after merge: <check id> <value> vs <baseline>.` |

No plans, no summaries, no lists. Before posting, check `ship-jira comments KEY` for an existing comment with the same `[claude]` prefix and moment. Post with `ship-jira comment KEY "<line>"`, then record the returned id in `## Jira mirror`.

## Jira status

Queue a transition in `## Pending Jira writes` at each of these moments. Post it through the same gate as the mirror line, or ask in the same confirmation when interactive:

| Moment | Move to |
|---|---|
| Plan approved | `In Progress` |
| Draft PR opened | `In Review` |
| Last PR in `## Repos` merged | `Done` |

```bash
ship-jira view KEY | jq -r .status        # check first
ship-jira transition KEY "<status name>"
```
- Skip the transition if the ticket is already in that status or further along (someone may have moved it by hand).
- The merge-time → `Done` is queued without parking: the ticket goes on to `monitor` with `awaiting: none` (a parked ticket isn't monitored), and `/ship-pipeline` in queue mode posts it with the other pending Jira writes. The `Monitoring ended` mirror line still comes at the end.
- Projects name statuses differently. Use that project's equivalent, and if the transition fails, log it and drop it rather than guessing.
