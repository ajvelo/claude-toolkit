#!/usr/bin/env bash
# Fails when the AGENTS.md registry table and repos.conf disagree.
#
# repos.conf is the source of truth: scripts/discover-repos.sh reads it to generate
# ~/.claude/project-repos.json. A row added to the AGENTS.md table but not to repos.conf is
# invisible to every script and hook.
#
# Checks:
#   1. Every AGENTS.md table row has a repos.conf row with the same shortname.
#   2. For shared shortnames, repo / tech / base-branch / jira-prefix / build-tool match.
#   3. Every project-file named in repos.conf exists in projects/.
#   4. Every repos.conf row with a project-file appears in the AGENTS.md table.
#
# Written for bash 3.2 (macOS system bash): no associative arrays.
#
# Usage: scripts/check-registry-sync.sh    (exit 0 = in sync, 1 = drift)

set -uo pipefail

TOOLKIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF="${REGISTRY_CONF:-$TOOLKIT_DIR/repos.conf}"
TABLE_MD="${REGISTRY_TABLE_MD:-$TOOLKIT_DIR/AGENTS.md}"
PROJECTS_DIR="${REGISTRY_PROJECTS_DIR:-$TOOLKIT_DIR/projects}"
failures=0

fail() {
    printf '  x %s\n' "$1"
    failures=$((failures + 1))
}

[ -f "$CONF" ]     || { echo "missing $CONF"; exit 1; }
[ -f "$TABLE_MD" ] || { echo "missing $TABLE_MD"; exit 1; }

conf_rows() { grep -vE '^[[:space:]]*(#|$)' "$CONF"; }

# field <shortname> <1-based index into the pipe-delimited repos.conf row>
field() {
    conf_rows | awk -F'|' -v want="$1" -v idx="$2" \
        '$1 == want { gsub(/^ +| +$/, "", $idx); print $idx; found=1; exit } END { if (!found) exit 1 }'
}

# cell <markdown row> <1-based column>; strips padding and backticks
cell() {
    printf '%s' "$1" | awk -F'|' -v idx="$(($2 + 1))" '{ v=$idx; gsub(/`/, "", v); gsub(/^ +| +$/, "", v); print v }'
}

table_rows() { grep -E '^\| *[a-z][a-z0-9-]* *\| *[^ |-]' "$TABLE_MD"; }

echo "Registry sync check"
echo "  repos.conf rows:      $(conf_rows | grep -c .)"

while IFS='|' read -r short _repo pfile _rest; do
    if [ -n "${pfile:-}" ] && [ ! -f "$PROJECTS_DIR/$pfile" ]; then
        fail "repos.conf '$short' names projects/$pfile, which does not exist"
    fi
    if [ -n "${pfile:-}" ] && ! table_rows | grep -qE "^\| *$short *\|"; then
        fail "repos.conf '$short' has no row in the AGENTS.md registry table"
    fi
done < <(conf_rows)

count=0
while IFS= read -r line; do
    short=$(cell "$line" 1)
    count=$((count + 1))
    if ! field "$short" 2 >/dev/null; then
        fail "AGENTS.md table lists '$short' but repos.conf has no such row (invisible to scripts/hooks)"
        continue
    fi
    for pair in "2:2:repo" "3:5:tech" "4:6:base branch" "5:7:jira prefix" "6:8:build tool"; do
        col=${pair%%:*}; rest=${pair#*:}; idx=${rest%%:*}; label=${rest#*:}
        want=$(field "$short" "$idx")
        got=$(cell "$line" "$col")
        [ "$got" = "$want" ] || fail "'$short' $label: table '$got' vs repos.conf '$want'"
    done
done < <(table_rows)

echo "  AGENTS.md table rows: $count"

if [ "$failures" -eq 0 ]; then
    echo "  ok - registry table and repos.conf agree"
    exit 0
fi
echo "  $failures problem(s). repos.conf is the source of truth: fix it there, update the table, then re-run ./install.sh."
exit 1
