"""File-level tests against the compiled CLI. Run with Python 3.10+."""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from commands import ROOT, build, invoke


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

    def test_text_counts_separate_notes_from_references(self):
        rows = ["opening note\n"]
        for n in range(6):
            rows.append(f"TY  - JOUR\nTI  - Title {n}\nER  -\nNote {n}\n")
        self.source.write_bytes("".join(rows).encode())
        text = invoke(self.cli, "check", self.source, expected=1).stdout.decode()
        self.assertEqual(text.splitlines()[0], "有效文献 6 条，隔离 7 段")
        self.assertEqual(text.count("隔离段 #"), 7)
        info = json.loads(invoke(self.cli, "inspect", self.source, expected=1).stdout)
        self.assertEqual(info["counts"], {"total": 13, "valid": 6, "rejected": 7, "warnings": 0})
        self.assertEqual([r["record"] for r in info["records"]], [2, 4, 6, 8, 10, 12])

    def test_screening_labels_follow_the_original_id(self):
        path = ROOT / "fixtures/screening.ris"
        out = self.root / "screening"
        invoke(self.cli, "split", path, out, expected=1)
        data = path.read_bytes()
        first, bad, last = (b"TY  - " + part for part in data.split(b"TY  - ")[1:])
        self.assertEqual((out / "valid.ris").read_bytes(), first + last)
        self.assertEqual((out / "rejected.raw").read_bytes(), bad)
        for source, expected, numbers in [(path, 1, [1, 3]), (out / "valid.ris", 0, [1, 2])]:
            records = json.loads(invoke(self.cli, "inspect", source, expected=expected).stdout)["records"]
            self.assertEqual([r["record"] for r in records], numbers)
            for record, name, label in zip(records, "AC", ["relevant", "irrelevant"], strict=True):
                self.assertEqual([(f["tag"], f["value"]) for f in record["fields"]], [
                    ("TI", name), ("ID", f"review-{name}"), ("N1", f"audit {name}"),
                    ("N1", f"ASReview_{label}"),
                ])
        self.assertEqual(bad, b"TY  - JOUR\nTI  - B\nID  - review-B\nN1  - audit B\nN1  - ASReview_not_seen\n")

    def test_large_multibyte_field_and_continuations_cross_the_file_boundary(self):
        title = "🚲" + "大" * 349526  # just over 1 MiB of UTF-8
        abstract = "line" + "\n  new" * 4096
        canonical = f"TY  - JOUR\nTI  - {title}\nAB  - {abstract}\nER  -\n"
        self.source.write_bytes(("\ufeff" + canonical.replace("\n", "\r\n")).encode())
        target = self.root / "long"
        invoke(self.cli, "split", self.source, target)
        self.assertEqual((target / "valid.ris").read_bytes(), canonical.encode())
        result = invoke(self.cli, "inspect", target / "valid.ris")
        record, = json.loads(result.stdout)["records"]
        self.assertEqual([f["value"] for f in record["fields"]], [title, abstract])

    def test_batched_writes_keep_order_across_mixed_and_oversized_records(self):
        raw, accepted, rejected = [b"\xef\xbb\xbf"], [], []
        for n in range(1025):
            if n % 41 == 0:
                bad = ("TY  - JOUR\r\nTI  - " + ("损坏" * 5000) + "\r\n").encode()
                raw.append(bad)
                rejected.append(bad)
            value = "🚲" * (200000 if n == 512 else 256)
            good = f"TY  - JOUR\nID  - {n}\nTI  - {value}\nER  -\n".encode()
            accepted.append(good)
            raw.append(good.replace(b"\n", b"\r\n"))
        self.source.write_bytes(b"".join(raw))
        out = self.root / "many"
        invoke(self.cli, "split", self.source, out, expected=1)
        self.assertEqual((out / "valid.ris").read_bytes(), b"".join(accepted))
        self.assertEqual((out / "rejected.raw").read_bytes(), b"".join(rejected))
        report = json.loads((out / "report.json").read_bytes())
        offsets = [span["rejected_offset"] for span in report["spans"] if span["status"] == "rejected"]
        self.assertEqual(offsets, [i * len(rejected[0]) for i in range(len(rejected))])

    def test_strict_stops_at_first_error_and_accepts_warnings(self):
        self.source.write_bytes(b"TY  - JOUR\nTI  -X\nER  -\n")
        info = invoke(self.cli, "check", "--strict", self.source)
        self.assertIn(b"MissingSpace", info.stdout)
        self.source.write_bytes(b"TY  - JOUR\nTI  - X\nTY  - JOUR\nER  -\nER  -")
        first = invoke(self.cli, "check", "--strict", self.source, expected=1).stdout
        self.assertIn(b"MissingER", first)
        self.assertNotIn(b"UnexpectedER", first)
        all_issues = invoke(self.cli, "check", self.source, expected=1).stdout
        self.assertIn(b"MissingER", all_issues)
        self.assertIn(b"UnexpectedER", all_issues)
        invoke(self.cli, "check", "--strict", expected=2)

    def test_split_indexes_original_bytes_and_quarantine(self):
        first = "TY  - JOUR\r\nTI  - 🚲坏\r".encode()
        second = "ER  -".encode()
        valid = "TY  - JOUR\nTI  - 好✅\r\nER  -\r\n".encode()
        data = b"\xef\xbb\xbf\r\n" + first + valid + b"\n" + second
        self.source.write_bytes(data)
        target = self.root / "分流 结果"
        invoke(self.cli, "split", self.source, target, expected=1)
        report = json.loads((target / "report.json").read_bytes())
        raw = (target / "rejected.raw").read_bytes()
        self.assertEqual(raw, first + second)
        self.assertEqual((target / "valid.ris").read_bytes(), valid.replace(b"\r\n", b"\n"))
        self.assertEqual(report["counts"]["rejected"], 2)
        self.assertEqual([d["code"] for d in report["diagnostics"]], ["MissingER", "UnexpectedER"])
        self.assertEqual([s["status"] for s in report["spans"]],
                         ["gap", "rejected", "valid", "gap", "rejected"])
        offset = bad_offset = 0
        for span in report["spans"]:
            self.assertEqual(span["input_offset"], offset)
            size = span["byte_length"]
            if span["status"] == "rejected":
                self.assertEqual(span["rejected_offset"], bad_offset)
                self.assertEqual(data[offset:offset + size], raw[bad_offset:bad_offset + size])
                bad_offset += size
            offset += size
        self.assertEqual((offset, bad_offset), (len(data), len(raw)))
        self.assertEqual(self.source.read_bytes(), data)
        invoke(self.cli, "check", target / "valid.ris")

    def test_no_overwrite_and_no_partial_destination(self):
        target = self.root / "output"
        self.source.write_bytes(b"\xff")
        invoke(self.cli, "split", self.source, target, expected=2)
        self.assertFalse(target.exists())
        valid = b"TY  - JOUR\nTI  - A\nER  -\n"
        self.source.write_bytes(valid)
        invoke(self.cli, "split", self.source, self.source, expected=2)
        invoke(self.cli, "split", self.source, target / "missing", expected=2)
        target.mkdir()
        invoke(self.cli, "split", self.source, target, expected=2)
        self.assertEqual(list(target.iterdir()), [])
        (target / "report.json").write_bytes(b"original")
        invoke(self.cli, "split", self.source, target, expected=2)
        self.assertEqual((target / "report.json").read_bytes(), b"original")
        self.assertEqual(self.source.read_bytes(), valid)
        self.assertEqual(set(self.root.iterdir()), {target, self.source})

    def test_concurrent_writers_publish_one_complete_directory(self):
        target = self.root / "exclusive"
        valid = b"TY  - JOUR\nTI  - X\nER  -\n"
        self.source.write_bytes(valid)
        command = ["moonrun", self.cli, "--", "split", self.source, target]
        children = [subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                    for _ in range(2)]
        for child in children:
            child.communicate(timeout=30)
        self.assertEqual(sorted(p.returncode for p in children), [0, 2])
        self.assertEqual((target / "valid.ris").read_bytes(), valid)
        self.assertEqual((target / "rejected.raw").read_bytes(), b"")
        self.assertEqual(json.loads((target / "report.json").read_bytes())["counts"]["valid"], 1)
        self.assertEqual(set(self.root.iterdir()), {target, self.source})


if __name__ == "__main__":
    unittest.main()
