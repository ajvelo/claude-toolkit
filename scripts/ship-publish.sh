#!/bin/bash
# Publish a ticket's worktree as commits + a draft PR from a small JSON plan, so the
# mechanical part of /ship-pipeline `publish` needs no model context.
#   ship-publish <plan.json> [--dry-run]
# Plan (written by the session that has the user's publish OK), e.g. ~/.claude/work/<KEY>/publish.json:
#   {
#     "worktree": "/home/me/.claude/work/trees/API-42-api",
#     "branch": "feat/API-42-thing", "base": "main",
#     "commits": [{"message": "feat: thing (API-42)", "files": ["src/a.kt", "test/aTest.kt"]}],
#     "title": "feat: thing (API-42)", "body_file": "/home/me/.claude/work/API-42/pr.md",
#     "stack_below": "123"          (optional: the PR this one sits on, for `gh stack link`)
#   }
# Checks first that the commit groups cover exactly the worktree's changed files. Adds the
# SHIP_COAUTHOR trailer except in repos listed in SHIP_NO_COAUTHOR_REPOS (space-separated
# owner/repo). Commits are signed if your git config signs them. With --dry-run it prints
# every command and changes nothing. In the unattended loop the guard blocks it without --dry-run.
set -euo pipefail

PLAN="${1:?usage: ship-publish <plan.json> [--dry-run]}"
DRY=0; [ "${2:-}" = "--dry-run" ] && DRY=1
COAUTHOR="${SHIP_COAUTHOR:-Co-Authored-By: Claude <noreply@anthropic.com>}"
NO_COAUTHOR_REPOS="${SHIP_NO_COAUTHOR_REPOS:-}"

j() { jq -er "$1" "$PLAN"; }
run() {
  printf '+'; printf ' %q' "$@"; printf '\n'
  [ "$DRY" = 1 ] || "$@"
}

WT="$(j .worktree)"; BRANCH="$(j .branch)"; BASE="$(j .base)"
TITLE="$(j .title)"; BODY="$(j .body_file)"
BELOW="$(jq -r '.stack_below // empty' "$PLAN")"
[ -f "$BODY" ] || { echo "body_file not found: $BODY" >&2; exit 1; }
cd "$WT"

current="$(git branch --show-current)"
[ "$current" = "$BRANCH" ] || { echo "worktree is on '$current', plan says '$BRANCH'" >&2; exit 1; }
REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
existing="$(gh pr list --head "$BRANCH" --state open --json url --jq '.[0].url // empty')"
[ -z "$existing" ] || { echo "an open PR already exists for $BRANCH: $existing" >&2; exit 1; }

# Every changed path (renames count both sides) must be in exactly one commit group.
changed="$(git status --porcelain=v1 --untracked-files=all | sed -E 's/^.. //; s/^"(.*)"$/\1/' \
  | awk '{n = split($0, p, / -> /); for (i = 1; i <= n; i++) print p[i]}' | sort -u)"
planned="$(jq -r '.commits[].files[]' "$PLAN" | sort)"
dupes="$(uniq -d <<<"$planned")"
[ -z "$dupes" ] || { echo "files in more than one commit group:"$'\n'"$dupes" >&2; exit 1; }
missing="$(comm -23 <(echo "$changed") <(sort -u <<<"$planned") | sed '/^$/d')"
extra="$(comm -13 <(echo "$changed") <(sort -u <<<"$planned") | sed '/^$/d')"
[ -z "$missing" ] || { echo "changed but in no commit group:"$'\n'"$missing" >&2; exit 1; }
[ -z "$extra" ] || { echo "in the plan but not changed:"$'\n'"$extra" >&2; exit 1; }

trailer=(-m "$COAUTHOR")
for r in $NO_COAUTHOR_REPOS; do [ "$r" = "$REPO" ] && trailer=(); done

n="$(jq '.commits | length' "$PLAN")"
for ((i = 0; i < n; i++)); do
  msg="$(jq -r ".commits[$i].message" "$PLAN")"
  files=()
  while IFS= read -r file; do files+=("$file"); done < <(jq -r ".commits[$i].files[]" "$PLAN")
  run git add -A -- "${files[@]}"
  run git commit -q -m "$msg" ${trailer[@]+"${trailer[@]}"}
done
[ "$DRY" = 1 ] || git log --format='%h %G? %s' "origin/$BASE..HEAD"

run git push -q -u origin "$BRANCH"
if [ "$DRY" = 1 ]; then
  run gh pr create --draft --base "$BASE" --head "$BRANCH" --title "$TITLE" --body-file "$BODY"
  url="<new PR>"
else
  url="$(gh pr create --draft --base "$BASE" --head "$BRANCH" --title "$TITLE" --body-file "$BODY" | grep -E '^https://' | tail -1)"
fi
if [ -n "$BELOW" ]; then run gh stack link "$BELOW" "${url##*/}"; fi
echo "PR: $url"
