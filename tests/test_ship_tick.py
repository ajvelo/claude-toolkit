import importlib.util
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

SCRIPTS = pathlib.Path(__file__).resolve().parent.parent / "scripts"


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), SCRIPTS / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


run = load("ship-tick-run")
log = load("ship-tick-log")


class DoneMarker(unittest.TestCase):
    def test_last_line_only(self):
        self.assertTrue(run.says_done({"result": "API-1: planned\n\nTICK DONE\n"}, "TICK DONE"))
        self.assertTrue(run.says_done({"result": "ok\n**TICK DONE**"}, "TICK DONE"))
        self.assertFalse(run.says_done({"result": "I'll write TICK DONE once agents return"}, "TICK DONE"))
        self.assertFalse(run.says_done({"result": "TICK DONE\nwaiting on a subagent"}, "TICK DONE"))
        self.assertFalse(run.says_done({}, "TICK DONE"))


class LogLine(unittest.TestCase):
    def test_usage_cost_prefers_split_cache_writes(self):
        u = {"input_tokens": 1_000_000, "cache_creation": {"ephemeral_5m_input_tokens": 0,
                                                           "ephemeral_1h_input_tokens": 0}}
        self.assertAlmostEqual(log.usage_cost(u, "claude-sonnet"), log.PRICE["sonnet"][0])
        self.assertIsNone(log.usage_cost(u, "unknown-model"))

    def test_formats_one_line(self):
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as fh:
            json.dump({"total_cost_usd": 0.5, "result": "API-1: advanced\nTICK DONE",
                       "usage": {"input_tokens": 10, "output_tokens": 5},
                       "num_turns_total": 3, "done_marker_seen": True}, fh)
        out = subprocess.run([sys.executable, "-I", str(SCRIPTS / "ship-tick-log.py"), fh.name, "s", "e", "0"],
                             capture_output=True, text=True, check=True).stdout
        self.assertEqual(out.count("\n"), 1)
        self.assertIn("exit=0 cost=$0.50(json)", out)
        self.assertIn("turns=3 done=True", out)
        self.assertTrue(out.rstrip().endswith("| API-1: advanced · TICK DONE"))


if __name__ == "__main__":
    unittest.main()
