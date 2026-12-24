"""File-level tests against the compiled CLI. Run with Python 3.10+."""
import json
import tempfile
import unittest
from pathlib import Path

from commands import build, invoke


class FileTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cli = build("cli")

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.source = self.root / "输入 文献.ris"

    def test_usage_and_missing_input(self):
        self.assertIn(b"inspect", invoke(self.cli, "--help").stdout)
        self.assertIn(b"Usage", invoke(self.cli, "unknown", expected=2).stderr)
        self.assertIn(b"moonris", invoke(self.cli, "check", self.source, expected=2).stderr)

    def test_invalid_utf8_is_never_replaced(self):
        data = b"TY  - JOUR\nTI  - \xed\xa0\x80\nER  -"
        self.source.write_bytes(data)
        result = invoke(self.cli, "inspect", self.source, expected=2)
        self.assertIn(b"UTF-8", result.stderr)
        self.assertEqual(result.stdout, b"")
        self.assertEqual(self.source.read_bytes(), data)

    def test_check_and_inspect_recover_the_same_input(self):
        data = ("\ufeffTY  - JOUR\r\nTI  - 损坏\n"
                "TY  - JOUR\nAU  - 学会, 甲\nAU  - 🚲\nZZ  - ER in text\nER  -").encode()
        self.source.write_bytes(data)
        text = invoke(self.cli, "check", self.source, expected=1).stdout.decode()
        self.assertIn("第 3 行", text)
        result = invoke(self.cli, "inspect", self.source, expected=1)
        self.assertEqual(result.stderr, b"")
        info = json.loads(result.stdout)
        self.assertEqual(info["input_bytes"], len(data))
        self.assertEqual(info["diagnostics"][0]["code"], "MissingER")
        self.assertEqual(info["records"][0]["record"], 2)
        self.assertEqual([f["value"] for f in info["records"][0]["fields"]],
                         ["学会, 甲", "🚲", "ER in text"])

    def test_empty_file(self):
        self.source.write_bytes(b"")
        info = json.loads(invoke(self.cli, "inspect", self.source).stdout)
        self.assertEqual(info["counts"]["total"], 0)
        self.assertEqual(info["records"], [])


if __name__ == "__main__":
    unittest.main()
