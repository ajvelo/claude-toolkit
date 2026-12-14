#!/usr/bin/env python3
"""Estimate Claude Code spend from the local session logs in ~/.claude/projects.

Splits cost by role (an unattended `/ship-pipeline tick` loop vs interactive work) and by
kind (orchestrator vs subagents), and reports how much idle loop turns cost.

Usage: python3 -I scripts/claude-cost.py [since_iso] [until_iso] [--days]
Defaults to the last 30 days. Requests are deduplicated by message.id + requestId.
"""
import collections
import datetime as dt
import glob
import json
import os
import re
import sys

# $/MTok input, output, cache read, keyed by model id prefix (longest match wins). Check current pricing before trusting totals.
BASE = {
    "claude-fable-5-2": (8.0, 40.0, 0.20),
    "claude-fable-5": (10.0, 50.0, 1.00),
    "claude-opus-5-5": (4.0, 20.0, 0.20),
    "claude-opus": (5.0, 25.0, 0.50),
    "claude-sonnet-5-5": (2.0, 10.0, 0.10),
    "claude-sonnet-5": (2.0, 10.0, 0.20),
    "claude-sonnet": (3.0, 15.0, 0.30),
    "claude-haiku-5-5": (0.10, 0.50, 0.01),
    "claude-haiku": (1.0, 5.0, 0.10),
}
PRICE = {k: (i, o, r, i * 1.25, i * 2.0) for k, (i, o, r) in BASE.items()}
LOOP_PROMPT = re.compile(r"(^|\s)/ship-pipeline tick\b|<command-name>/ship-pipeline</command-name>\s*<command-args>tick</command-args>")


def tier(model):
    m = (model or "").lower()
    return next((k for k in sorted(PRICE, key=len, reverse=True) if m.startswith(k)), None)


def cost(usage, model):
    t = tier(model)
    if not t:
        return 0.0
    pi, po, pr, p5, p1 = PRICE[t]
    cc = usage.get("cache_creation") or {}
    w1, w5 = cc.get("ephemeral_1h_input_tokens"), cc.get("ephemeral_5m_input_tokens")
    if w1 is None and w5 is None:
        w1, w5 = usage.get("cache_creation_input_tokens") or 0, 0
    return ((usage.get("input_tokens") or 0) * pi + (usage.get("output_tokens") or 0) * po
            + (usage.get("cache_read_input_tokens") or 0) * pr + (w5 or 0) * p5 + (w1 or 0) * p1) / 1e6


def records(path):
    with open(path, errors="ignore") as fh:
        for line in fh:
            try:
                yield json.loads(line)
            except ValueError:
                continue


def prompt_text(d):
    c = d.get("message", {}).get("content")
    if isinstance(c, list):
        return " ".join(x.get("text", "") for x in c if isinstance(x, dict))
    return c or ""


def is_tool_result(d):
    c = d.get("message", {}).get("content")
    return isinstance(c, list) and any(isinstance(x, dict) and x.get("type") == "tool_result" for x in c)


def role_of(path):
    for d in records(path):
        if d.get("type") == "user" and not d.get("isMeta"):
            return "loop" if LOOP_PROMPT.search(prompt_text(d)[:400]) else "work"
    return "work"


def main(argv):
    flags = {a for a in argv if a.startswith("--")}
    args = [a for a in argv if not a.startswith("--")]
    default_since = (dt.datetime.now(dt.timezone.utc) - dt.timedelta(days=30)).strftime("%Y-%m-%d")
    since = args[0] if args else default_since
    until = args[1] if len(args) > 1 else "9999"
    root = os.path.expanduser("~/.claude/projects")

    seen = set()
    agg = collections.defaultdict(lambda: [0.0, 0])
    day = collections.defaultdict(lambda: collections.defaultdict(float))
    tok = collections.defaultdict(float)
    turns = []

    for top in glob.glob(f"{root}/*/*.jsonl"):
        sid = os.path.basename(top)[:-6]
        role = role_of(top)
        files = [(top, "orch")] + [(s, "sub") for s in glob.glob(f"{os.path.dirname(top)}/{sid}/subagents/*.jsonl")]
        for path, kind in files:
            cur = None
            track = kind == "orch" and role == "loop"
            for d in records(path):
                ts = d.get("timestamp", "")
                in_window = since <= ts < until
                if track and d.get("type") == "user" and not d.get("isMeta") and not is_tool_result(d) and in_window:
                    cur = [0.0, False]
                    turns.append(cur)
                if d.get("type") != "assistant":
                    continue
                m = d.get("message", {})
                u = m.get("usage")
                if not u or not in_window:
                    continue
                key = (m.get("id"), d.get("requestId"))
                if key not in seen:
                    seen.add(key)
                    c = cost(u, m.get("model"))
                    agg[(role, kind)][0] += c
                    agg[(role, kind)][1] += 1
                    day[ts[:10]][f"{role}-{kind}"] += c
                    tok["read"] += u.get("cache_read_input_tokens") or 0
                    tok["write"] += u.get("cache_creation_input_tokens") or 0
                    tok["out"] += u.get("output_tokens") or 0
                    if cur is not None and track:
                        cur[0] += c
                if cur is not None and track:
                    if any(isinstance(b, dict) and b.get("type") == "tool_use" and b.get("name") in ("Agent", "Task")
                           for b in m.get("content") or []):
                        cur[1] = True

    total = sum(v[0] for v in agg.values())
    print(f"window {since} .. {until}: total ${total:,.2f}, requests {sum(v[1] for v in agg.values()):,}")
    print(f"tokens: cache_read {tok['read'] / 1e9:.2f}B, cache_write {tok['write'] / 1e6:.0f}M, output {tok['out'] / 1e6:.1f}M")
    for (role, kind), (c, n) in sorted(agg.items(), key=lambda x: -x[1][0]):
        share = c / total * 100 if total else 0.0
        print(f"  {role:5s} {kind:5s} ${c:10,.2f}  {share:5.1f}%  req {n:,}")
    if turns:
        idle = [t for t in turns if not t[1]]
        busy = [t for t in turns if t[1]]
        print(f"loop orchestrator turns: {len(turns)} (idle {len(idle)}, spawned agents {len(busy)})")
        for label, group in (("idle", idle), ("busy", busy)):
            if group:
                spent = sum(t[0] for t in group)
                print(f"  {label}-turn cost: total ${spent:,.2f}, mean ${spent / len(group):.2f}")
    if "--days" in flags:
        for dd in sorted(day):
            print(dd, f"${sum(day[dd].values()):9.2f}", {k: round(v, 2) for k, v in sorted(day[dd].items())})


if __name__ == "__main__":
    main(sys.argv[1:])
