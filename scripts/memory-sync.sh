#!/usr/bin/env bash
# Two-way sync of personal Claude memory between this machine and another one over SSH.
#
#   scripts/memory-sync.sh <ssh-host> [--dry-run] [--quiet]
#
# Memory dirs are keyed to the toolkit checkout path, which can differ per machine, so both ends
# are located automatically: ~/.claude/projects/<encoded toolkit path>/memory. Override with
# MEMORY_SYNC_LOCAL_DIR / MEMORY_SYNC_REMOTE_DIR.
#
# Rules:
#   - Memory files: newer mtime wins (rsync -u). MEMORY.md is never copied — each side keeps its own
#     curated index, and any memory file it does not link yet is appended under "## Synced".
#   - Deletions do not propagate. Retire a memory by moving it to memory/archive/; a file present in
#     archive/ is removed from the top level on both sides.

set -euo pipefail

host="${1:-}"
case "$host" in
    ""|-*) echo "usage: $0 <ssh-host> [--dry-run] [--quiet]" >&2; exit 2 ;;
esac
shift
dry=""; quiet=""
for a in "$@"; do
    case "$a" in
        --dry-run) dry="-n" ;;
        --quiet) quiet=1 ;;
        *) echo "unknown option: $a" >&2; exit 2 ;;
    esac
done
say() { [ -n "$quiet" ] || echo "$@"; }

ssh_opts=(-o BatchMode=yes -o ConnectTimeout=8)
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

toolkit_root() {
    local common
    common="$(git -C "$script_dir" rev-parse --git-common-dir)"
    (cd "$script_dir" && cd "$common/.." && pwd)
}

local_dir="${MEMORY_SYNC_LOCAL_DIR:-$HOME/.claude/projects/$(toolkit_root | sed 's|[/.]|-|g')/memory}"
[ -d "$local_dir" ] || { echo "local memory dir not found: $local_dir" >&2; exit 1; }

remote_dir="${MEMORY_SYNC_REMOTE_DIR:-$(ssh "${ssh_opts[@]}" "$host" \
    'for d in ~/.claude/projects/*claude-toolkit/memory; do [ -d "$d" ] && echo "$d" && break; done')}"
[ -n "$remote_dir" ] || { echo "no *claude-toolkit/memory dir on $host; set MEMORY_SYNC_REMOTE_DIR" >&2; exit 1; }

say "local:  $local_dir"
say "remote: $host:$remote_dir"

rsync -au $dry --exclude MEMORY.md "$host:$remote_dir/" "$local_dir/"
rsync -au $dry --exclude MEMORY.md "$local_dir/" "$host:$remote_dir/"

[ -z "$dry" ] || { say "dry run: no archive cleanup or index update"; exit 0; }

index_py="$script_dir/memory_index.py"
out_local="$(python3 -I "$index_py" "$local_dir")"
out_remote="$(ssh "${ssh_opts[@]}" "$host" python3 -I - "\"$remote_dir\"" < "$index_py")"
say "$out_local"
say "$out_remote"
