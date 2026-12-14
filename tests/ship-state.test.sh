#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SHIP_WORK_DIR="$(mktemp -d)"
export SHIP_WORK_DIR
trap 'rm -rf "$SHIP_WORK_DIR"' EXIT
S="$ROOT/scripts/ship-state.sh"
fails=0

expect() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$3', got '$2'"; fails=$((fails + 1)); fi
}

"$S" init API-1 >/dev/null
expect "init creates the file" "$(test -f "$SHIP_WORK_DIR/API-1.md" && echo yes)" yes
expect "init starts at pickup" "$("$S" get API-1 stage)" pickup
expect "init is a no-op for a known key" "$("$S" init API-1)" "$SHIP_WORK_DIR/API-1.md"

"$S" set API-1 stage plan
expect "set changes a field" "$("$S" get API-1 stage)" plan

"$S" claim API-1 loop 60
expect "claim records the owner" "$("$S" get API-1 lock | cut -d@ -f1)" loop
expect "a second claim is refused" "$("$S" claim API-1 interactive 60 2>/dev/null && echo taken || echo refused)" refused
"$S" release API-1 loop
expect "release clears the lock" "$("$S" get API-1 lock)" ""

"$S" set API-1 awaiting publish
expect "awaiting lists parked tickets" "$("$S" awaiting)" "API-1 publish"
expect "awaiting-count counts them" "$("$S" awaiting-count)" 1

"$S" init API-2 >/dev/null
"$S" set API-2 stage monitor
"$S" set API-2 next_check 2000-01-01T00:00:00Z
expect "due lists monitor tickets past next_check" "$("$S" due)" API-2
"$S" set API-2 next_check 2999-01-01T00:00:00Z
expect "due skips tickets not yet due" "$("$S" due)" ""

"$S" archive API-2 >/dev/null
expect "archive moves the file to done/" "$(test -f "$SHIP_WORK_DIR/done/API-2.md" && echo yes)" yes
expect "init finds archived keys" "$("$S" init API-2)" "$SHIP_WORK_DIR/done/API-2.md"

"$S" issue API-1 plan 'first problem'
expect "issue refuses a duplicate stage line" "$("$S" issue API-1 plan 'again' >/dev/null 2>&1; echo $?)" 2

"$S" log API-1 'ci-green abc1234 (ready)'
expect "log appends a stamped line to ## Log" "$(tail -1 "$SHIP_WORK_DIR/API-1.md" | sed -E 's/^- [0-9T:-]{16}Z //')" "ci-green abc1234 (ready)"

STUBS="$SHIP_WORK_DIR/.stubs"; mkdir -p "$STUBS"
printf '#!/bin/sh
exit 0
' >"$STUBS/ship-jira"
cat >"$STUBS/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "pr view") echo "${GH_STUB_STATE:-OPEN}" ;;
  "repo view") echo acme/demo-api ;;
esac
exit 0
EOF
chmod +x "$STUBS/ship-jira" "$STUBS/gh"
export PATH="$STUBS:$PATH" PROJECT_GITHUB_OWNER=acme

"$S" init API-3 >/dev/null
expect "pending advances an unparked pickup ticket" "$("$S" pending)" "advance API-3 pickup"
expect "pending skips parked tickets" "$("$S" pending | grep -c API-1)" 0
awk '{print} /^\|------\|/ {print "| api | feat/API-3-x | | #7 | | |"}' "$SHIP_WORK_DIR/API-3.md" >"$SHIP_WORK_DIR/x" && mv "$SHIP_WORK_DIR/x" "$SHIP_WORK_DIR/API-3.md"
expect "prs resolves #N from the repos.conf shortname" "$("$S" prs API-3)" "https://github.com/acme/demo-api/pull/7"
expect "pending flags a PR that already merged" "$(GH_STUB_STATE=MERGED "$S" pending | cut -c1-48)" "advance API-3 pickup (PR already merged, never e"

SHIP_WATCH_DRY=1 "$ROOT/scripts/ship-watch.sh" --once
expect "ship-watch dry run would tick on actionable work" "$(grep -c 'WOULD TICK: advance API-3 pickup' "$SHIP_WORK_DIR/watch.log")" 1
expect "ship-tick --running is false when no tick runs" "$("$ROOT/scripts/ship-tick.sh" --running && echo yes || echo no)" no

WT="$SHIP_WORK_DIR/wt"; mkdir -p "$WT"
git -C "$WT" init -q -b feat/API-3-x && git -C "$WT" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
echo a >"$WT/a.txt"; echo body >"$SHIP_WORK_DIR/pr.md"
plan() { printf '{"worktree":"%s","branch":"feat/API-3-x","base":"main","title":"feat: x (API-3)","body_file":"%s","commits":[{"message":"feat: x (API-3)","files":%s}]}' "$WT" "$SHIP_WORK_DIR/pr.md" "$1" >"$SHIP_WORK_DIR/publish.json"; }
plan '["a.txt"]'
expect "ship-publish --dry-run prints the commit" "$("$ROOT/scripts/ship-publish.sh" "$SHIP_WORK_DIR/publish.json" --dry-run | grep -c '^+ git commit')" 1
plan '[]'
expect "ship-publish refuses a changed file outside the plan" "$("$ROOT/scripts/ship-publish.sh" "$SHIP_WORK_DIR/publish.json" --dry-run >/dev/null 2>&1; echo $?)" 1

[ "$fails" = 0 ] || { echo "$fails failed"; exit 1; }
echo "all passed"
