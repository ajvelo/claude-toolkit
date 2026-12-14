import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "scripts"))

from memory_index import SYNCED_HEADING, finalize  # noqa: E402


def memory(description: str) -> str:
    return f'---\nname: x\ndescription: "{description}"\nmetadata:\n  type: feedback\n---\n\nbody\n'


class Finalize(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = pathlib.Path(self._tmp.name)

    def tearDown(self):
        self._tmp.cleanup()

    def write(self, name: str, text: str):
        path = self.dir / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def index(self) -> str:
        return (self.dir / "MEMORY.md").read_text()

    def test_links_unindexed_memory_under_synced_heading(self):
        self.write("MEMORY.md", "- [Kept](kept.md) — k\n")
        self.write("kept.md", memory("kept"))
        self.write("new_rule.md", memory("a new rule"))

        self.assertEqual(finalize(self.dir), (0, 1))
        self.assertIn(f"{SYNCED_HEADING}\n- [new_rule](new_rule.md) — a new rule\n", self.index())
        self.assertEqual(self.index().count("kept.md"), 1)

    def test_backtick_reference_counts_as_indexed(self):
        self.write("MEMORY.md", "- `old_style.md`\n")
        self.write("old_style.md", memory("old"))

        self.assertEqual(finalize(self.dir), (0, 0))

    def test_archived_copy_removes_top_level_file(self):
        self.write("MEMORY.md", "")
        self.write("done.md", memory("done"))
        self.write("archive/done.md", memory("done"))

        self.assertEqual(finalize(self.dir), (1, 0))
        self.assertFalse((self.dir / "done.md").exists())
        self.assertTrue((self.dir / "archive/done.md").exists())

    def test_is_idempotent(self):
        self.write("MEMORY.md", "")
        self.write("a.md", memory("a"))

        finalize(self.dir)
        first = self.index()
        self.assertEqual(finalize(self.dir), (0, 0))
        self.assertEqual(self.index(), first)
        self.assertEqual(first.count(SYNCED_HEADING), 1)

    def test_long_description_is_truncated(self):
        self.write("MEMORY.md", "")
        self.write("long.md", memory("x" * 200))

        finalize(self.dir)
        line = self.index().strip().splitlines()[-1]
        self.assertTrue(line.endswith("x" * 117 + "..."))

    def test_missing_index_is_created(self):
        self.write("a.md", memory("a"))

        self.assertEqual(finalize(self.dir), (0, 1))
        self.assertEqual(self.index(), f"{SYNCED_HEADING}\n- [a](a.md) — a\n")


if __name__ == "__main__":
    unittest.main()
