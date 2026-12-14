#!/bin/bash
# Run one unattended /ship-pipeline tick as a fresh headless Claude session.
#   ship-tick             run a tick now (exit 75 if one is already running)
#   ship-tick --running   exit 0 when a tick is running
# Started by ship-watch when `ship-state pending` lists work; `ship-loop kick` runs one by hand.
# One line per tick goes to ~/.claude/work/ticks.log; the final result event (JSON) to ~/.claude/work/ticks/.
# Exit 3 = the session ended without saying TICK DONE (cut off or timed out).
set -uo pipefail

SELF="$(readlink -f "$0")"
TOOLKIT="$(cd "$(dirname "$SELF")/.." && pwd)"
WORK_DIR="${SHIP_WORK_DIR:-$HOME/.claude/work}"
LOCKDIR="$WORK_DIR/tick.lock.d"
LOG="$WORK_DIR/ticks.log"
OUT_DIR="$WORK_DIR/ticks"
MODEL="${SHIP_TICK_MODEL:-sonnet}"
EFFORT="${SHIP_TICK_EFFORT:-low}"
TIMEOUT_SECS="${SHIP_TICK_TIMEOUT:-5400}"
CLAUDE_BIN="${SHIP_CLAUDE:-claude}"

# A mkdir lock holding the tick's pid: portable (macOS has no flock) and self-healing after a crash.
running() {
  local pid
  pid="$(cat "$LOCKDIR/pid" 2>/dev/null)"
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}
acquire() {
  if mkdir "$LOCKDIR" 2>/dev/null; then echo $$ >"$LOCKDIR/pid"; return 0; fi
  running && return 1
  rm -rf "$LOCKDIR"
  mkdir "$LOCKDIR" 2>/dev/null && echo $$ >"$LOCKDIR/pid"
}

mkdir -p "$OUT_DIR"
if [ "${1:-}" = --running ]; then running; exit; fi

start="$(date -u +%FT%TZ)"
if ! acquire; then
  echo "$start skip: a tick is already running" >>"$LOG"
  exit 75
fi
trap 'rm -rf "$LOCKDIR"' EXIT
trap 'exit 143' TERM INT

out="$OUT_DIR/${start//:/}.json"
cd "$TOOLKIT" || exit 1
# ship-tick-run.py keeps the session open (stream-json) until the tick's report ends with
# TICK DONE, so background subagents can finish; plain `claude -p` exits at the first turn end.
echo "/ship-pipeline tick" | SHIP_UNATTENDED=1 python3 -I "$TOOLKIT/scripts/ship-tick-run.py" "TICK DONE" "$TIMEOUT_SECS" -- \
  "$CLAUDE_BIN" -p --model "$MODEL" --effort "$EFFORT" \
  --permission-mode auto --permission-prompts none >"$out" 2>"$out.err"
rc=$?
end="$(date -u +%FT%TZ)"

[ -s "$out.err" ] || rm -f "$out.err"
python3 -I "$TOOLKIT/scripts/ship-tick-log.py" "$out" "$start" "$end" "$rc" >>"$LOG"
find "$OUT_DIR" -name '*.json' -type f | sort -r | tail -n +201 | while read -r old; do rm -f "$old"; done
exit "$rc"
