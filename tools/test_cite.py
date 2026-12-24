"""Verify real MoonCite outputs and distinguish conversion skips from RIS errors."""
import json
import tempfile
import unittest
from pathlib import Path

from commands import build, invoke


class CiteTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cite = build("examples/mooncite", frozen=False)

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.source = Path(folder.name) / "期刊 输入.ris"
        self.output = Path(folder.name) / "输出"

    def read(self, name):
        return json.loads((self.output / name).read_bytes())

    def test_informational_precision_and_invalid_date_stay_distinct(self):
        self.source.write_bytes((
            "TY  - JOUR\nTI  - A\nPY  - 2024///\nT2  - Source\nVL  - 7\n"
            "SP  - 15\nDO  - 10.0000/a\nER  -\n"
            "TY  - JOUR\nTI  - B\nPY  - abcd\nJO  - Journal\nER  -\n"
        ).encode())
        invoke(self.cite, self.source, self.output)
        first, second = self.read("items.json")
        self.assertEqual(first["issued"], {"date-parts": [[2024]]})
        self.assertNotIn("issued", second)
        self.assertEqual(first["container-title"], "Source")
        self.assertEqual(first["volume"], "7")
        self.assertEqual(first["page"], "15")
        self.assertEqual(first["DOI"], "10.0000/a")
        report = self.read("conversion.json")
        self.assertEqual(report["counts"], {"converted": 2, "skipped": 0, "warnings": 1, "info": 1})
        self.assertEqual(report["by_code"], {"PartialDate": 1, "InvalidDate": 1})
        self.assertEqual([(n["severity"], n["tag"], n["line"]) for n in report["notices"]],
                         [("info", "PY", 3), ("warning", "PY", 11)])
        self.assertEqual((self.output / "bibliography.txt").read_bytes(),
                         b"A. Source, 2024, 7: 15. doi:10.0000/a\nB. Journal\n")

    def test_all_skipped_is_not_an_empty_or_broken_file(self):
        self.source.write_bytes(b"TY  - JOUR\nAU  - X\nER  -\nTY  - BOOK\nTI  - T\nER  -\n")
        invoke(self.cite, self.source, self.output, expected=1)
        self.assertEqual(self.read("items.json"), [])
        self.assertEqual(self.read("report.json")["counts"]["valid"], 2)
        self.assertEqual(self.read("conversion.json")["by_code"],
                         {"MissingTitle": 1, "UnsupportedType": 1})
        self.assertEqual((self.output / "valid.ris").read_bytes(), self.source.read_bytes())
        self.assertEqual((self.output / "bibliography.txt").read_bytes(), b"")

    def test_empty_then_existing_directory(self):
        self.source.write_bytes(b"")
        invoke(self.cite, self.source, self.output)
        self.assertEqual(self.read("items.json"), [])
        self.assertEqual(self.read("conversion.json")["notices"], [])
        self.source.write_bytes(b"TY  - JOUR\nTI  - B\nER  -\n")
        invoke(self.cite, self.source, self.output, expected=2)
        self.assertEqual(self.read("items.json"), [])
        self.assertEqual((self.output / "valid.ris").read_bytes(), b"")

    def test_invalid_utf8_and_usage_create_no_files(self):
        invoke(self.cite, self.source, expected=2)
        self.source.write_bytes(b"\xff")
        result = invoke(self.cite, self.source, self.output, expected=2)
        self.assertIn(b"UTF-8", result.stderr)
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
