"""Format one ticks.log line from a `claude -p --output-format json` result.

Usage: python3 -I ship-tick-log.py <result.json> <start> <end> <exit code>
Fields: start, end, exit, cost from the JSON (`total_cost_usd`, or computed from its usage
when absent, marked `computed`), cost recomputed from the session's own logs including
subagents (`logs`), tokens, turns, session id, and the tick's summary.
"""
import glob
import json
import os
import sys

PRICE = {  # $/MTok (input, output, cache read, cache write 5m, 1h); only a fallback, keep current
    "opus": (4.0, 20.0, 0.20, 5.0, 8.0),
    "sonnet": (2.0, 10.0, 0.10, 2.5, 4.0),
    "haiku": (0.10, 0.50, 0.01, 0.125, 0.20),
}


def price(model):
    m = (model or "").lower()
    return next((v for k, v in PRICE.items() if k in m), None)


def usage_cost(u, model):
    p = price(model)
    if not p or not u:
        return None
    cc = u.get("cache_creation") or {}
    w5 = cc.get("ephemeral_5m_input_tokens")
    w1 = cc.get("ephemeral_1h_input_tokens")
    if w5 is None and w1 is None:
        w5, w1 = 0, u.get("cache_creation_input_tokens", 0) or 0
    return ((u.get("input_tokens", 0) or 0) * p[0] + (u.get("output_tokens", 0) or 0) * p[1]
            + (u.get("cache_read_input_tokens", 0) or 0) * p[2] + (w5 or 0) * p[3] + (w1 or 0) * p[4]) / 1e6


def session_cost(sid):
    """Cost of the session and its subagents from ~/.claude/projects, deduped by message id + request id."""
    tops = glob.glob(os.path.expanduser(f"~/.claude/projects/*/{sid}.jsonl"))
    if not tops:
        return None, {}
    files = tops + glob.glob(os.path.join(os.path.dirname(tops[0]), sid, "subagents", "*.jsonl"))
    seen, total, models = set(), 0.0, {}
    for path in files:
        with open(path, errors="ignore") as fh:
            for line in fh:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                m = d.get("message") or {}
                if d.get("type") != "assistant" or not m.get("usage"):
                    continue
                key = (m.get("id"), d.get("requestId"))
                if key in seen:
                    continue
                seen.add(key)
                c = usage_cost(m["usage"], m.get("model")) or 0.0
                total += c
                models[m.get("model")] = models.get(m.get("model"), 0.0) + c
    return total, models


def main():
    path, start, end, rc = sys.argv[1:5]
    try:
        with open(path) as fh:
            r = json.load(fh)
    except (OSError, ValueError):
        print(f"{start} {end} exit={rc} no JSON result ({path})")
        return
    u = r.get("usage") or {}
    cost = r.get("total_cost_usd")
    how = "json"
    if cost is None:
        model = next(iter(r.get("modelUsage") or {}), os.environ.get("SHIP_TICK_MODEL", "sonnet"))
        cost, how = usage_cost(u, model), "computed"
    sid = r.get("session_id", "")
    logs, models = session_cost(sid) if sid else (None, {})
    summary = " · ".join(l.strip() for l in (r.get("result") or "").splitlines() if l.strip())[:300]
    mix = ",".join(f"{(k or '?').replace('claude-', '')}:{v:.2f}" for k, v in sorted(models.items(), key=lambda x: -x[1]))
    print(f"{start} {end} exit={rc} cost=${cost if cost is not None else float('nan'):.2f}({how})"
          f" logs=${logs if logs is not None else float('nan'):.2f}[{mix}]"
          f" in={u.get('input_tokens', 0)} out={u.get('output_tokens', 0)}"
          f" read={u.get('cache_read_input_tokens', 0)} write={u.get('cache_creation_input_tokens', 0)}"
          f" turns={r.get('num_turns_total', r.get('num_turns', '?'))} done={r.get('done_marker_seen', '?')}"
          f" session={sid[:8]} | {summary}")


if __name__ == "__main__":
    main()
