"""Test the review demonstration without writing a repaired file."""
import csv
import io
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from build_review import core_licenses
from commands import ROOT, build, invoke


class PageBuildTests(unittest.TestCase):
    def test_toolchain_below_home(self):
        # moon version --all --json abbreviates paths even in machine output.
        versions = {"items": [{"name": "moonc", "path": "~/.moon/bin/moonc"}]}
        with tempfile.TemporaryDirectory() as home:
            core = Path(home) / ".moon/lib/core"
            core.mkdir(parents=True)
            (core / "LICENSE").write_text("license", encoding="utf-8")
            (core / "NOTICE").write_text("notice", encoding="utf-8")
            with patch.dict(os.environ, {"HOME": home, "USERPROFILE": home}, clear=True), \
                    patch("subprocess.check_output", return_value=json.dumps(versions).encode()):
                self.assertEqual(core_licenses(), "license\nnotice")


class ReviewTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = build("examples/review/cmd")

    def run_demo(self, *args, expected=0):
        return invoke(self.app, *args, expected=expected, cwd=ROOT / "examples/review")

    def test_preview_and_confirmation(self):
        fixture = ROOT / "fixtures/missing-er.ris"
        original = fixture.read_bytes()
        preview = self.run_demo().stdout.decode()
        self.assertIn("有效文献 2 条，隔离 1 段", preview)
        self.assertIn("#2", preview)
        self.assertIn("10–12", preview)
        self.assertIn("第 13 行", preview)
        self.assertIn("MissingER", preview)
        self.assertIn("+ ER  -", preview)
        self.assertNotIn("复核通过", preview)
        confirmed = self.run_demo("--confirm").stdout
        self.assertIn("复核通过，3 条有效文献".encode(), confirmed)
        self.assertTrue(confirmed.endswith(original.replace(
            "陈舟\n".encode(), "陈舟\nER  -\n".encode())))
        self.assertEqual(original, fixture.read_bytes())
        self.assertEqual(self.run_demo().stdout.decode(), preview)

    def test_user_files_are_read_only(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "作者和备注 🚲.ris"
            raw = (ROOT / "fixtures/screening.ris").read_bytes()
            path.write_bytes(raw)
            self.assertNotIn(b"+ ER", self.run_demo("--inspect", path, expected=1).stdout)
            self.run_demo("--inspect", path, "--confirm", expected=2)
            self.run_demo("--confirm", path, expected=2)
            self.assertEqual(path.read_bytes(), raw)
            path.write_bytes(b"\xff")
            self.assertIn(b"UTF-8", self.run_demo("--inspect", path, expected=2).stderr)
            self.assertEqual(list(Path(folder).iterdir()), [path])

    def test_import_warning_locates_the_actual_continuation(self):
        path = ROOT / "fixtures/ambiguous.ris"
        text = self.run_demo("--inspect", path).stdout.decode()
        self.assertIn("记录 1，第 3 行", text)
        self.assertIn("AB", text)
        self.assertIn("layooo-lyers/ris", text)
        self.assertIn("有效文献 1 条，隔离 0 段", text)

    def export(self, raw, expected=0):
        with tempfile.TemporaryDirectory() as folder:
            src, out = Path(folder) / "稿件.ris", Path(folder) / "结果"
            src.write_bytes(raw)
            result = self.run_demo("--asreview", src, out, expected=expected)
            self.assertIn(b"ASReview", result.stdout)
            files = {p.name: p.read_bytes() for p in out.iterdir()}
            self.run_demo("--asreview", src, out, expected=2)
            self.assertEqual(src.read_bytes(), raw)
            self.assertEqual(files, {p.name: p.read_bytes() for p in out.iterdir()})
        return json.loads(files["asreview.json"]), files

    def test_target_columns_and_year(self):
        path = ROOT / "fixtures/asreview.ris"
        text = self.run_demo("--inspect", path).stdout.decode()
        self.assertIn("ASReview", text)
        self.assertIn("第 13 行", text)
        report, files = self.export(path.read_bytes())
        self.assertEqual(report["records"], [1, 2, 3])
        self.assertEqual(report["column_risks"], [2])
        self.assertEqual([(i["code"], i["line"]) for i in report["issues"]
                          if i["code"] in ("TitleColumn", "AbstractColumn", "YearFormat")],
                         [("TitleColumn", 9), ("AbstractColumn", 10), ("YearFormat", 13)])
        self.assertIn(b"PY  - 2014/09/12", files["valid.ris"])
        self.assertIn(b"TI  - Second\nAB  - Full abstract two\nAU  - Lin, Ming\nAU  - Chen, Yu\nPY  - 2014\n",
                      files["asreview.ris"])
        self.assertIn(b"PY  - 2021\n", files["asreview.ris"])
        rows = list(csv.DictReader(io.StringIO(files["asreview.csv"].decode())))
        self.assertEqual([r["included"] for r in rows], ["1", "", "0"])
        self.assertEqual(rows[0]["url"], "https://example.org/first")
        self.assertEqual(rows[1]["authors"], "Lin, Ming;Chen, Yu")
        self.assertEqual(rows[2]["year"], "2021")

    def test_ambiguous_dates_and_prose(self):
        raw = ('TY  - JOUR\nTI  - A, "B"\nPY  - 10 15\nY1  - 2018\nAB  - Text\n  more\n'
               'N1  - mention ASReview_relevant\nER  -\n'
               'TY  - JOUR\nT1  - T\nPY  - 2020\nPY  - 2021\nER  -\n').encode()
        report, files = self.export(raw)
        self.assertIn("UnknownYear", report["by_code"])
        self.assertIn("YearConflict", report["by_code"])
        self.assertIn("LabelInNote", report["by_code"])
        self.assertEqual(files["valid.ris"], raw)
        self.assertNotIn(b"PY  -", files["asreview.ris"])
        self.assertIn(b"N1  - mention ASReview_relevant", files["asreview.ris"])
        rows = list(csv.DictReader(io.StringIO(files["asreview.csv"].decode())))
        self.assertEqual(rows[0]["title"], 'A, "B"')
        self.assertEqual(rows[0]["abstract"], "Text\n  more")
        self.assertEqual(rows[0]["included"], "1")

    def test_projection_preserves_the_split_and_stops_on_conflicting_dois(self):
        raw = (ROOT / "fixtures/asreview-wrap.ris").read_bytes()
        report, files = self.export(raw)
        self.assertEqual(files["valid.ris"], raw.replace(b"DO  -\n", b"DO  - \n"))
        self.assertEqual(files["asreview.ris"].count(b"DO  - "), 1)
        self.assertEqual(report["by_code"]["RedundantField"], 2)
        self.assertIn(b"ZZ  - Internal note continued metadata\n", files["asreview.ris"])
        conflict = raw.replace(b"10.1000/example", b"10.1000/other", 1)
        report, files = self.export(conflict)
        self.assertEqual(report["formats"], [])
        self.assertFalse(report["available"])
        self.assertEqual([i["line"] for i in report["issues"] if i["code"] == "ConflictingValue"], [13])
        self.assertIn(b"10.1000/other\nDO  - 10.1000/example", files["valid.ris"])
        self.assertFalse({"asreview.ris", "asreview.csv"} & files.keys())

    def test_no_quarantined_labels_or_unresolved_conflicts_in_copies(self):
        report, files = self.export((ROOT / "fixtures/screening.ris").read_bytes(), expected=1)
        self.assertEqual(report["records"], [1, 3])
        self.assertIn("AllLabelled", report["by_code"])
        self.assertIn(b"audit B", files["rejected.raw"])
        self.assertNotIn(b"audit B", files["asreview.ris"])
        self.assertNotIn(b"review-B", files["asreview.csv"])
        for raw in (b"", b"TY  - JOUR\nN1  - ASReview_relevant\nN1  - ASReview_irrelevant\nER  -",
                    b"TY  - JOUR\nAB  - T\nER -prose\nAU  - Y\nER  -"):
            report, files = self.export(raw)
            self.assertFalse(report["available"])
            self.assertNotIn("asreview.ris", files)
            self.assertNotIn("asreview.csv", files)

    def test_csv_reader_limit_counts_unicode_characters_without_truncating_ris(self):
        for size in (131072, 131073):
            raw = ("TY  - JOUR\nTI  - Test\nAU  - " + "🚲" * size + "\nER  -\n").encode()
            report, files = self.export(raw)
            self.assertEqual(files["asreview.ris"], raw)
            self.assertEqual("asreview.csv" in files, size == 131072)
            self.assertEqual("CSVLimit" in report["by_code"], size > 131072)
            self.assertEqual("csv" in report["formats"], size == 131072)


if __name__ == "__main__":
    unittest.main()
