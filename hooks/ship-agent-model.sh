#!/bin/bash
# PreToolUse[Agent] hook: in the unattended /ship-pipeline tick (SHIP_UNATTENDED=1), deny a subagent
# spawn that doesn't name its model. Subagents inherit the tick's cheaper model, so a missing
# `model` would silently run plan or implement on it.
trap 'exit 0' ERR
[ "${SHIP_UNATTENDED:-}" = 1 ] || exit 0
INPUT=$(cat)
MODEL=$(jq -r '.tool_input.model // empty' <<<"$INPUT" 2>/dev/null)
SUBTYPE=$(jq -r '.tool_input.subagent_type // empty' <<<"$INPUT" 2>/dev/null)
# A fork always runs on the parent's model and ignores `model`.
[ -n "$MODEL" ] && [ "$SUBTYPE" != fork ] && exit 0
jq -n '{
  hookSpecificOutput: {
    hookEventName: "PreToolUse",
    permissionDecision: "deny",
    permissionDecisionReason: "BLOCKED (unattended tick): use a general-purpose subagent (not a fork) and pass `model` (and `effort`) on every Agent call, from the model table in .claude/skills/ship-pipeline/SKILL.md → Unattended mode. Without it the subagent inherits the tick'"'"'s model."
  }
}'
exit 0
