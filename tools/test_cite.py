"""Verify real MoonCite outputs and distinguish conversion skips from RIS errors."""
import json
import tempfile
import unittest
from pathlib import Path
from urllib.parse import unquote, urlsplit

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

    def test_sentence_boundaries_keep_punctuation_inside_fields(self):
        self.source.write_bytes((
            "TY  - JOUR\nAU  - Lee, A.\nTI  - T.\nJO  - J\nPY  - 2024\nER  -\n"
            "TY  - JOUR\nAU  - A..B\nTI  - Really?\nJO  - Journal…\nER  -\n"
            "TY  - JOUR\nAU  - 研究组。\nTI  - 数据…\nJO  - 期刊\nER  -\n"
            "TY  - JOUR\nTI  - First\n  continued\u2028here\nJO  - J\nER  -\n"
        ).encode())
        invoke(self.cite, self.source, self.output)
        self.assertEqual((self.output / "bibliography.txt").read_bytes(), (
            "Lee, A. T. J, 2024\nA..B. Really? Journal…\n"
            "研究组。 数据… 期刊\nFirst continued here. J\n"
        ).encode())
        self.assertEqual(self.read("items.json")[-1]["title"], "First\n  continued\u2028here")
        self.assertEqual((self.output / "valid.ris").read_bytes(), self.source.read_bytes())

    def test_doi_links_are_only_normalized_for_display(self):
        identifiers = [
            "10.1000/a(BC).", "doi:10.1000/182", "DOI: 10.1000/Ab_C",
            "HTTP://dx.doi.org/10.1000/1", "https://doi.org/10.1000/Z",
            "https://example.org/10.1000/x", "doi:10.1234/", "10.1234/a b",
        ]
        self.source.write_bytes("".join(
            f"TY  - JOUR\nAU  - Lee, A.\nTI  - T.\nJO  - J\nPY  - 2024\nDO  - {value}\nER  -\n"
            for value in identifiers
        ).encode())
        invoke(self.cite, self.source, self.output)
        expected = [
            "https://doi.org/10.1000/a(BC).", "https://doi.org/10.1000/182",
            "https://doi.org/10.1000/Ab_C", "https://doi.org/10.1000/1",
            "https://doi.org/10.1000/Z", *identifiers[5:],
        ]
        self.assertEqual((self.output / "bibliography.txt").read_bytes(),
                         "".join(f"Lee, A. T. J, 2024. {doi}\n" for doi in expected).encode())
        self.assertEqual([item["DOI"] for item in self.read("items.json")], identifiers)
        self.assertEqual((self.output / "valid.ris").read_bytes(), self.source.read_bytes())
        self.assertEqual([(n["code"], n["record"], n["line"], n["severity"])
                          for n in self.read("conversion.json")["notices"] if n["tag"] == "DO"],
                         [("UnrecognizedDOI", r, r * 7 - 1, "warning") for r in (6, 7, 8)])

    def test_blank_fields_and_rejected_primary_date(self):
        self.source.write_bytes((
            "TY  - JOUR\nTI  - 　\nT1  - Real title\nAU  - \xa0\nA1  -  Lee, A.  \n"
            "PY  - 2023/02/29\nY1  - 2024/02/29/\nJO  - J\nER  -\n"
            "TY  - JOUR\nTI  - \xa0\nT1  - \t　\nER  -\n"
        ).encode())
        invoke(self.cite, self.source, self.output, expected=1)
        item, = self.read("items.json")
        self.assertEqual(item["title"], "Real title")
        self.assertEqual(item["author"], [{"literal": " Lee, A.  "}])
        self.assertNotIn("issued", item)
        self.assertEqual((self.output / "bibliography.txt").read_bytes(), b"Lee, A. Real title. J\n")
        notices = self.read("conversion.json")["notices"]
        self.assertEqual([n["line"] for n in notices if n["code"] == "EmptyField"], [2, 4, 11, 12])
        self.assertEqual([n["code"] for n in notices if n["tag"] in ("PY", "Y1")],
                         ["InvalidDate", "ConflictingField"])
        for notice in notices:
            if notice["tag"] in ("PY", "Y1"):
                self.assertIn("Omitted issued", notice["message"])
                self.assertNotIn("Used PY", notice["message"])
        self.assertEqual(notices[-1]["code"], "MissingTitle")

    def test_doi_path_decodes_to_the_identifier_exactly_once(self):
        legacy = "10.1002/(sici)1521-3951(199911)216:1<135::aid-pssb135>3.0.co;2-#"
        urls = [
            (legacy, legacy), ("doi:10.1000/a?b", "10.1000/a?b"),
            ("10.1000/测试+%23", "10.1000/测试+%23"),
            ("https://doi.org/10.1000/key%23x?from=test#fragment", "10.1000/key#x"),
            ("DX.DOI.ORG/10.1000/%2523", "10.1000/%23"),
            ("10.1000/abc/def#?", "10.1000/abc/def#?"),
        ]
        self.source.write_bytes("".join(
            f"TY  - JOUR\nTI  - A\nDO  - {source}\nER  -\n" for source, _ in urls).encode())
        invoke(self.cite, self.source, self.output)
        self.assertEqual([i["DOI"] for i in self.read("items.json")], [src for src, _ in urls])
        lines = (self.output / "bibliography.txt").read_text(encoding="utf-8").splitlines()
        for line, (_, identifier) in zip(lines, urls, strict=True):
            rendered = line.removeprefix("A. ")
            parsed = urlsplit(rendered)
            self.assertTrue(rendered.isascii())
            self.assertFalse(set('<>#+?"\\') & set(rendered))
            self.assertEqual((parsed.scheme, parsed.netloc, parsed.query, parsed.fragment),
                             ("https", "doi.org", "", ""))
            self.assertEqual(unquote(parsed.path[1:], errors="strict"), identifier)
        self.assertTrue(lines[0].endswith("%23"))

    def test_page_decisions_cover_all_end_page_occurrences(self):
        pages = ["EP  - 6\nEP  - 7", "SP  - 1-5\nEP  - 6\nEP  - 7",
                 "SP  - S-1\nEP  - S-9", "SP  - 4\nEP  - 4\nEP  - 9",
                 "SP  - 1\nEP  - 5\nEP  - 7", "SP  - e11-e15\nEP  - e15"]
        self.source.write_bytes("".join(
            f"TY  - JOUR\nTI  - A\n{p}\nER  -\n" for p in pages).encode())
        invoke(self.cite, self.source, self.output)
        self.assertEqual([i.get("page") for i in self.read("items.json")],
                         [None, "1-5", "S-1-S-9", "4", "1-5", "e11-e15"])
        notes = [n for n in self.read("conversion.json")["notices"] if n["tag"] == "EP"]
        self.assertEqual([n["code"] for n in notes if n["record"] < 3],
                         ["EndWithoutStart"] * 2 + ["PageRange"] * 2)
        for n in notes:
            if n["record"] != 5:
                self.assertNotIn("Used EP", n["message"])
        self.assertEqual([n["record"] for n in notes if "Used EP" in n["message"]], [5])

    def test_refine_compatible_dates_keep_conflicts_and_name_the_batch(self):
        dates = ["PY  - 2024\nY1  - 2024/02/\nDA  - 2024/02/29",
                 "PY  - 2013\nY1  - 2013/07/22\nDA  - 2013/07/28",
                 "DA  - 2018-09-12", "PY  - 2020\nDA  - 2021/01/01",
                 "PY  - 2019/13\nY1  - 2019/01/01", "PY  - 2020/09//\nDA  - 2020/09/12"]
        self.source.write_bytes("".join(
            f"TY  - JOUR\nTI  - A\nJO  - J. Test\nJF  - Journal of Tests\n"
            f"T2  - Journal of Tests\n{d}\nER  -\n" for d in dates).encode())
        for bad in ("", "two words", "a/b", ".", "-b", "b" * 65):
            invoke(self.cite, "--id-prefix", bad, self.source, self.output, expected=2)
            self.assertFalse(self.output.exists())
        invoke(self.cite, "--id-prefix", "batch_7", self.source, self.output)
        items = self.read("items.json")
        self.assertEqual([i.get("issued", {}).get("date-parts") for i in items],
                         [[[2024, 2, 29]], [[2013]], [[2018, 9, 12]], [[2020]], None, [[2020, 9, 12]]])
        self.assertEqual([i["id"] for i in items], [f"batch_7-ris-{i}" for i in range(1, 7)])
        self.assertEqual(items[0]["container-title"], "Journal of Tests")
        self.assertEqual(items[0]["container-title-short"], "J. Test")
        notices = self.read("conversion.json")["notices"]
        self.assertEqual([n["tag"] for n in notices if n["record"] == 2 and
                          n["code"] == "ConflictingField"], ["Y1", "DA"])
        self.assertFalse(any(n["code"] == "ConflictingField" and n["record"] == 1 for n in notices))

    def test_resolver_domains_and_one_physical_line_per_item(self):
        self.source.write_bytes((
            "TY  - JOUR\nTI  - Data!  \nAU  - Research\n  Team\nDO  - doi.org/10.1234/T-1\nER  -\n"
            "TY  - JOUR\nTI  - A\u001eB\nDO  - DX.DOI.ORG/10.5555/a.b\nER  -\n"
            "TY  - JOUR\nTI  - Finished！\nDO  - 10.1016/S1234-5678(01)00001-X\nER  -\n"
        ).encode())
        invoke(self.cite, self.source, self.output)
        self.assertEqual((self.output / "bibliography.txt").read_bytes(), (
            "Research Team. Data! https://doi.org/10.1234/T-1\n"
            "A B. https://doi.org/10.5555/a.b\n"
            "Finished！ https://doi.org/10.1016/S1234-5678(01)00001-X\n"
        ).encode())
        items = self.read("items.json")
        self.assertEqual(items[0]["author"][0]["literal"], "Research\n  Team")
        self.assertEqual(items[1]["title"], "A\u001eB")
        self.assertNotIn("UnrecognizedDOI", self.read("conversion.json")["by_code"])

    def test_unicode_and_ascii_blank_titles_are_equivalent(self):
        self.source.write_bytes("".join(
            f"TY  - JOUR\nTI  - {blank}\nPY  - 2024/02/29/\nJO  - J\nER  -\n"
            for blank in [" \t ", "\u3000", "\xa0"]
        ).encode())
        invoke(self.cite, self.source, self.output, expected=1)
        self.assertEqual(self.read("conversion.json")["by_code"], {"MissingTitle": 3, "EmptyField": 3})
        self.assertEqual(self.read("items.json"), [])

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
                         b"A. Source, 2024, 7: 15. https://doi.org/10.0000/a\nB. Journal\n")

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
