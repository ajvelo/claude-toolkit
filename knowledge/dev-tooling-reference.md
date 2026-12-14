# Dev tooling reference

Tool and workflow gotchas that aren't specific to one repo: git, GitHub,
commit hooks, CI, Jira and Claude Code itself. Language and framework
gotchas live in [architecture-gotchas.md](architecture-gotchas.md).

---

## Git

- **`git checkout <stash|commit> -- <paths>` stages what it restores**, so the
  next `git add <one> && git commit` sweeps those files in too. Run a bare
  `git reset` afterwards and stage deliberately. Already committed:
  `git reset --soft HEAD~1 && git reset`.
- **`git mv` after an unstaged edit commits the OLD content under the new
  name** (`RM` in `git status --porcelain`). The local build passes and CI
  compiles the stale blob. Stage edits before `git mv`; case-only renames on
  macOS make this easy to hit. Check with `git show HEAD:<new path>`.
- **Local checkouts drift hundreds of commits behind.** Before concluding
  "X doesn't exist", `git fetch origin main` and search
  `git grep … origin/main` / `git show origin/main:<file>`.
- **Is a squash-merged branch really in main?** `git branch --merged`,
  `git cherry` and `git diff main...branch` all say "unmerged" after a
  squash. Compare contents per file
  (`git diff --numstat main:"$f" branch:"$f"`), or ask GitHub
  (`gh pr view <n> --json state,mergedAt`). Queued in a merge queue ≠ merged.
- **A rejected commit-msg hook means no commit happened**, and the still-staged
  files land in your next commit. Check `git log --oneline -1` after committing.

## Commit hooks (lefthook, commitlint, husky)

- **Piping or backgrounding `git commit` can hang a hook that needs a TTY.**
  Keep it in the foreground and redirect output to a file:
  `git commit -q -F /dev/stdin > "$TMPDIR/c.log" 2>&1 <<'MSG' … MSG`.
  Recover a hang with `pkill -f "git commit"; pkill -f lefthook; rm -f .git/index.lock`
  — the staged index survives.
- **Conventional-commit hooks reject git's default merge subject**
  (`Merge remote-tracking branch …`), and the merge silently doesn't
  complete (`MERGE_HEAD` still set). Pass `-m "chore: merge main into <branch>"`.
- **commitlint `body-max-line-length`** (often 100) fails a long one-line
  `-m` body. Wrap at ~80 and pass it with `-F <file>`.
- **A `branch-name` pre-push hook checks the LOCAL branch name**, not the
  ref you push to. Rename the local branch (safe only if it has no PR).
- **Hooks can mutate your commit** — e.g. a hook that regenerates and
  `git add`s a generated file, including on merge commits. After a merge, check `git diff origin/main --name-only` for files
  you didn't mean to touch.
- **A pre-push hook can run more than the `check` script** (e.g. an
  unused-export check that catches an export whose last caller you deleted). Run it yourself before pushing.
- **Pinned tool versions matter in hooks** — a formatter run through a
  pinned runtime (`.nvmrc`, `.tool-versions`) fails with a misleading
  "script not found" on the wrong version.
- **A hook's own `git fetch` can fail for lack of credentials while the push
  succeeds.** Check `gh pr view --json headRefOid` before retrying.
- **Cache-cold pre-commit hooks** (typecheck + lint + format under turbo) can
  take minutes. Give them a long timeout rather than assuming a hang.

## GitHub

- **Branch rename API (`POST /branches/{name}/rename`) deletes the old
  branch**, which closes any PR on it. Create a new branch instead.
- **Repository rules can reject a multi-branch force-push** that each branch
  passes alone. Push branches one per `git push`.
- **`issues: write` can't update a PR created by another token** — the PR
  also needs `pull-requests: write`.
- **Declare workflow permissions per job**, not at workflow level (scanners
  flag the latter).
- **`base64` on Linux wraps at 76 chars** — use `base64 -w 0` for auth headers.
- **A bot account can't `APPROVE`** — post reviews with `event="COMMENT"`.
- **External images in PR bodies**: GitHub proxies them through camo, so the
  host must actually serve the bytes. Some "permanent" free hosts serve
  0-byte files; check `curl -sI <url>` for a non-zero `content-length`.
  Prefer dragging files into the GitHub UI.

### `gh pr checks` and CI runs

- **`gh pr checks` shows only the latest run per job name.** A run cancelled
  by a newer push or a PR-body edit shows `fail`; a second run started by
  marking a draft ready can show `skipping` for jobs that passed on the draft
  run. Read the run itself: `gh run view <id> --json headSha,status,conclusion,jobs`.
- **`gh run watch`'s exit code isn't the run's conclusion** — read
  `conclusion` from `gh run view --json`.
- **Read linter findings from check-run annotations**:
  `gh api repos/{owner}/{repo}/check-runs/<id>/annotations --paginate`.
- **Review bots that trigger only on `opened`/`ready_for_review`** keep a
  stale verdict after every fix push. Re-trigger the documented way (ready
  for review, or a comment), and compare the review's `submittedAt` with
  your HEAD commit time.
- **A flaky shared-container test on someone else's code** (two migrations
  racing to create one table in a shared database container) fails
  depending on test sharding. Re-run before debugging.

### Stacked PRs

- **Native GitHub Stacks** (extension `github/gh-stack`): branch from the
  lower PR's branch, `gh pr create --base <lower branch>`, then
  `gh stack link <bottom> … <top>` inside a clone (no `-R` flag). Given PR
  numbers it only links; it pushes nothing.
- **When the bottom PR merges, GitHub rewrites the next PR itself** —
  retargets it to `main` and rewrites its branch as one new commit that
  GitHub signs. Your local branch is now behind a rewritten remote: don't
  push it. Fetch, confirm `git diff <old head> origin/<branch>` is empty,
  then `git reset --soft origin/<branch>`.
- **If that rebase hits a conflict, GitHub stops**: that PR goes DIRTY with
  no CI and the ones above show `mergeable=null`. Resolve without a
  force-push: `git merge-tree --write-tree --merge-base <old lower head> HEAD <new base>`,
  then `git merge --no-commit --no-ff <new base>`, `git read-tree --reset -u <tree>`,
  and commit.
- **A plain (non-native) stacked PR shows CONFLICTING after its base
  squash-merges** — usually a false conflict. Replay only your commits:
  `git rebase --onto origin/main <old base tip>`, then a lease-guarded push.
  Identical `^{tree}` hashes before and after need no re-test. Approvals
  survive where "dismiss stale reviews" is off; check `reviewDecision`.

## Jira

See the `/jira` skill for `acli` usage and its quirks (exact status names,
sprints not set on create, link direction, sub-task promotion). Two more:

- **Jira Automation's `pullRequest` smart values** expose only `title`, `url`,
  `state`, dates and branch names — no labels or milestones. Call the Jira
  API from the GitHub workflow instead.
- **Scoped Atlassian API tokens** may need Bearer instead of Basic auth; try
  both before concluding a 401 is a permissions problem.

## Grafana

- **Push dashboards into a folder.** An Editor can create a top-level
  dashboard via the API, then get 403 on every later read, update or delete.

## Claude Code

- **Skill frontmatter**: `name` and `description` are required. Quote
  `argument-hint` values containing `[` or `|`. `when_to_use` puts trigger
  phrases next to the skill.
- **Built-in commands shadow skills with the same name.** If a custom skill
  silently stops loading after an update, check whether a built-in now uses
  that name, and rename yours.
- **PreToolUse hooks must emit `hookSpecificOutput`**, not the legacy
  top-level `{"decision": …}`. Deny =
  `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"…"}}`;
  allow = exit 0 with no stdout; exit 2 blocks with stderr. Precedence
  `deny > defer > ask > allow`. PostToolUse uses a different schema.
- **Sub-agents use the `Agent` tool** (formerly `Task`). A session has one
  implicit team — `TeamCreate`/`TeamDelete` no longer exist. Name agents to
  reach them with `SendMessage`; agents that reported need no shutdown;
  `TaskStop` ends one still running. Use `isolation: "worktree"` for any
  agent that might write.
- **Parallel agents share one Playwright MCP browser** and navigate each
  other's tabs. When several need a browser, give each its own headless
  Chromium through a script and keep the MCP browser for one interactive
  session.

## Playwright

- **Strict mode throws on multiple matches** — narrow by role + name, a
  `data-*` attribute or a scope.
- **Canvas renderers (Flutter web CanvasKit)** have no DOM to inspect; only
  screenshots verify layout, and accessibility snapshots don't map to pixels.
- **Init scripts run before `<body>` exists.** An overlay injected with
  `addInitScript` must poll until it can mount, and re-mount after hydration.
