#!/bin/bash
# Shell-side scheduler for the unattended /ship-pipeline loop. Uses no model tokens.
#   ship-watch            run forever: check every SHIP_WATCH_INTERVAL seconds (default 300)
#   ship-watch --once     one check, then exit
# Each check runs `ship-state pending` and looks for a due epic sweep. It starts a tick
# (ship-tick: a fresh headless session) only for actionable work: an advance, monitor,
# intake, reassigned or intake-error line, or a sweep that is due. `wait` lines (review,
# ci-running) are not actionable: `pending` turns a finished CI run into an advance line.
# An unchanged set of actionable lines is re-run at most every SHIP_WATCH_BACKOFF seconds.
# Once a day (SHIP_WORK_REFRESH_HOUR, default 04 UTC) it also restarts the work window as a
# plain `claude` if that window has had no output for 2+ hours, so its context starts small
# again; the old conversation stays resumable with `claude --resume`.
# SHIP_WATCH_DRY=1 logs what it would do and never starts a tick or restarts the window.
# Log: ~/.claude/work/watch.log
set -uo pipefail

SELF="$(readlink -f "$0")"
TOOLKIT="$(cd "$(dirname "$SELF")/.." && pwd)"
WORK_DIR="${SHIP_WORK_DIR:-$HOME/.claude/work}"
LOG="$WORK_DIR/watch.log"
INTERVAL="${SHIP_WATCH_INTERVAL:-300}"
BACKOFF="${SHIP_WATCH_BACKOFF:-1800}"
DRY="${SHIP_WATCH_DRY:-0}"
STATE="$WORK_DIR/.watch-state"
SHIP_STATE="$TOOLKIT/scripts/ship-state.sh"
SHIP_TICK="$TOOLKIT/scripts/ship-tick.sh"

log() { echo "$(date -u +%FT%TZ) $*" >>"$LOG"; }

# Epics whose newest `## Sweeps` line is more than 7 days old (stages.md → Audit).
sweeps_due() {
  local f newest cutoff
  cutoff="$(date -u -d '7 days ago' +%FT%H:%MZ 2>/dev/null || date -u -v-7d +%FT%H:%MZ)"
  for f in "$WORK_DIR"/audits/*.md; do
    [ -f "$f" ] || continue
    newest="$(awk '/^## Sweeps/{s=1;next} /^## /{s=0} s && /^- [0-9]{4}-/{print $2}' "$f" | sort | tail -1)"
    [ -n "$newest" ] || continue
    [[ "$newest" < "$cutoff" ]] && echo "sweep $(basename "$f" .md)"
  done
  return 0
}

work_cmd() {
  local compact="${SHIP_WORK_AUTOCOMPACT:-}"
  echo "${SHIP_CLAUDE:-claude}${compact:+ --autocompact $compact}; exec \$SHELL"
}

# Restart an idle work window once a day so its context doesn't grow for days.
refresh_work() {
  local session="${SHIP_TMUX_SESSION:-ship}" hour stamp activity idle
  hour="${SHIP_WORK_REFRESH_HOUR:-04}"
  [ "$(date -u +%H)" = "$hour" ] || return 0
  stamp="$WORK_DIR/.work-refreshed-$(date -u +%F)"
  [ -f "$stamp" ] && return 0
  tmux list-windows -t "$session" -F '#W' 2>/dev/null | grep -qx work || return 0
  activity="$(tmux display -p -t "$session:work" '#{window_activity}' 2>/dev/null)"
  [ -n "$activity" ] || return 0
  idle=$(( $(date +%s) - activity ))
  if [ "$idle" -lt "${SHIP_WORK_IDLE_SECS:-7200}" ]; then log "work window active $((idle / 60))m ago; not refreshing"; return 0; fi
  if [ "$DRY" = 1 ]; then log "WOULD refresh the work window (idle $((idle / 3600))h)"; else
    tmux respawn-pane -k -t "$session:work" -c "$TOOLKIT" "$(work_cmd)"
    log "refreshed the work window (idle $((idle / 3600))h; resume the old one with claude --resume)"
  fi
  touch "$stamp"
}

check() {
  local pending actionable waits sig last_sig="" last_kick=0 now
  pending="$(nice -n 10 "$SHIP_STATE" pending 2>&1)"
  actionable="$( { grep -E '^(advance|monitor|intake|intake-error|reassigned) ' <<<"$pending"; sweeps_due; } | sort)"
  waits="$(grep -c '^wait ' <<<"$pending")"
  if [ -z "$actionable" ]; then
    log "idle ($waits waiting)"
    return 0
  fi
  sig="$(cksum <<<"$actionable" | cut -d' ' -f1)"
  [ -f "$STATE" ] && read -r last_sig last_kick <"$STATE"
  now="$(date +%s)"
  if [ "$sig" = "$last_sig" ] && [ $((now - last_kick)) -lt "$BACKOFF" ]; then
    log "unchanged work, backing off ($(paste -sd';' - <<<"$actionable"))"
    return 0
  fi
  if "$SHIP_TICK" --running; then
    log "tick already running; skip"
    return 0
  fi
  if [ "$DRY" = 1 ]; then
    log "WOULD TICK: $(paste -sd';' - <<<"$actionable")"
  else
    log "tick: $(paste -sd';' - <<<"$actionable")"
    "$SHIP_TICK"
    log "tick done (exit $?)"
  fi
  echo "$sig $now" >"$STATE"
}

mkdir -p "$WORK_DIR"
if [ "${1:-}" = "--once" ]; then check; refresh_work; exit 0; fi
log "watcher start (interval ${INTERVAL}s, backoff ${BACKOFF}s, dry=$DRY)"
while true; do
  check
  refresh_work
  sleep "$INTERVAL"
done
