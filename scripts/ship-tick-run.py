"""Drive one headless Claude session until it says it is done.

Usage: python3 -I ship-tick-run.py <done-marker> <timeout-seconds> -- <claude args...>

`claude -p` exits as soon as the main thread ends a turn, which kills background subagents
that are still working. This keeps the session open with --input-format stream-json: it sends
the prompt (read from stdin of this script), keeps the session's stdin open while background
work reports back, and closes it once a turn's result ends with a line that is exactly <done-marker> or the timeout
passes. Prints the last `result` event as JSON (with num_turns and cost summed over turns)
so ship-tick-log.py can read it.
"""
import json
import subprocess
import sys
import threading
import time


def says_done(event, marker):
    """True only when the result's last non-empty line is exactly the marker."""
    lines = [l.strip() for l in (event.get("result") or "").splitlines() if l.strip()]
    return bool(lines) and lines[-1].strip("`* ") == marker


def main():
    marker, timeout = sys.argv[1], float(sys.argv[2])
    cmd = sys.argv[sys.argv.index("--") + 1:]
    prompt = sys.stdin.read()
    proc = subprocess.Popen(cmd + ["--input-format", "stream-json", "--output-format", "stream-json", "--verbose"],
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
    proc.stdin.write(json.dumps({"type": "user", "message": {"role": "user", "content": prompt}}) + "\n")
    proc.stdin.flush()
    deadline = time.time() + timeout
    killer = threading.Timer(timeout, proc.kill)
    killer.start()
    last, turns, results = None, 0, 0
    for line in proc.stdout:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if event.get("type") != "result":
            continue
        results += 1
        last = event
        turns += event.get("num_turns", 0) or 0
        if says_done(event, marker) or time.time() > deadline:
            break
    try:
        proc.stdin.close()
    except OSError:
        pass
    try:
        proc.wait(timeout=60)
    except subprocess.TimeoutExpired:
        proc.kill()
    killer.cancel()
    out = dict(last or {"type": "result", "is_error": True, "result": "no result event"})
    out["num_turns_total"] = turns
    out["result_events"] = results
    out["done_marker_seen"] = bool(last and says_done(last, marker))
    print(json.dumps(out))
    sys.exit(0 if out["done_marker_seen"] else 3)


if __name__ == "__main__":
    main()
