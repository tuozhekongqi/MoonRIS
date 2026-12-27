"""Create real, disposable ASReview LAB 3.3 projects and check SQLite rows."""
import argparse
import contextlib
import io
import json
import logging
import os
import sqlite3
import subprocess
import sys
import tempfile
from collections import Counter
from importlib.metadata import version
from pathlib import Path

from commands import ROOT, build
from corpus import fetch
from demo import require


def values(record, *tags):
    return [f["value"].strip() for f in record["fields"] if f["tag"] in tags and f["value"].strip()]


def label(record):
    for note in values(record, "N1"):
        for marker, code in (("ASReview_relevant", 1), ("ASReview_irrelevant", 0), ("ASReview_not_seen", None)):
            if marker in note:
                return code
    return None


def verify(rows, records, csv=False):
    counts = Counter()
    for index, (row, record) in enumerate(zip(rows, records, strict=True)):
        require(row["dataset_row"] == index and row["included"] == label(record), f"Row/label {index}")
        fields = {"title": ("TI", "T1"), "abstract": ("AB", "N2"), "doi": ("DO",)}
        if csv:
            fields["url"] = ("UR",)
        for name, tags in fields.items():
            want = next(iter(values(record, *tags)), "")
            require((row[name] or "").split() == want.split(), f"{name} mismatch at {index}")
            counts[name] += bool(want)
        dates = values(record, "PY") or values(record, "Y1") or values(record, "DA")
        year = int(dates[0][:4]) if dates and dates[0][:4].isdigit() else None
        require(row["year"] == year, f"Year mismatch at {index}")
        counts["year"] += year is not None
        for key, tags in (("authors", ("AU", "A1")), ("keywords", ("KW",))):
            wanted = values(record, *tags)
            actual = json.loads(row[key])
            require([v.split() for v in actual if v.strip()] == [v.split() for v in wanted],
                    f"{key} order/content at {index}")
            counts[key] += len(wanted)
    return dict(counts)


def exercise(cache):
    logging.disable(logging.CRITICAL)
    os.environ["ASREVIEW_PATH"] = str(Path.cwd() / "lab")
    from asreview.webapp.app import create_app
    client = create_app(testing=True, authentication=False).test_client()
    review, cli = build("examples/review/cmd"), build("cli")
    versions = {p: version(p) for p in ("asreview", "rispy", "numpy", "sqlalchemy", "pandas")}
    print(versions, flush=True)
    require(versions["asreview"] == "3.3" and versions["rispy"] == "0.9.0", "Use the LAB test environment")

    def project(raw, ext="ris", error=None):
        response = client.post("/api/projects/create", data={
            "mode": "oracle", "file": (io.BytesIO(raw), f"records.{ext}")})
        if error:
            require(response.status_code != 201 and error in response.json["message"], f"Expected {error}")
            return
        require(response.status_code == 201, f"{ext} import: {response.get_json()}")
        db = Path(os.environ["ASREVIEW_PATH"]) / response.json["id"] / "results.db"
        with contextlib.closing(sqlite3.connect(db.resolve().as_uri() + "?mode=ro", uri=True)) as con:
            con.row_factory = sqlite3.Row
            return con.execute("SELECT * FROM record ORDER BY dataset_row").fetchall()

    def export(raw, dest):
        src = Path.cwd() / "input.ris"
        src.write_bytes(raw)
        folder = Path.cwd() / str(dest)
        result = subprocess.run(["moonrun", review, "--", "--asreview", src, folder],
                                capture_output=True, timeout=90)
        require(result.returncode in (0, 1), result.stderr.decode(errors="replace"))
        inspected = subprocess.run(["moonrun", cli, "--", "inspect", src], capture_output=True, timeout=90)
        require(inspected.returncode == result.returncode, "Inconsistent rejection status")
        records = json.loads(inspected.stdout)["records"]
        report = json.loads((folder / "asreview.json").read_bytes())
        require(report["records"] == [r["record"] for r in records], "Incorrect record map")
        require(report["available"] == bool(records), f"{dest}: {report['by_code']}")
        files = {p.name: p.read_bytes() for p in folder.iterdir()}
        return records, report, files

    # A skipped local tag must never append its continuation to the title,
    # abstract or year. Check SQLite, not just the text of the projected file.
    wrapped = (ROOT / "fixtures/asreview-wrap.ris").read_bytes()
    records, report, files = export(wrapped, "wrapped")
    require(report["formats"] == ["ris", "csv"], "Wrapped fields should be exportable")
    require(report["by_code"].get("UnknownContinuation") == 3 and
            report["by_code"].get("WrappedList") == 2, "Missing continuation warnings")
    for ext in report["formats"]:
        rows = project(files["asreview." + ext], ext)
        verify(rows, records, ext == "csv")
        require(json.loads(rows[0]["authors"]) == ["Open Data Research Group", "Li, Ming"]
                and json.loads(rows[0]["keywords"]) == ["open data", "archives"]
                and rows[0]["doi"] == "10.1000/example", f"Wrapped list or DOI mismatch in {ext}")
    print("Verified local continuations, DOI selection and wrapped lists in both LAB formats.")

    # Controls and exports are run through exactly the same upload route.
    accepted, all_files, for_csv, failed = [], [], [], 0
    names, samples = fetch(cache)
    for i, (name, text) in enumerate(zip(names, samples, strict=True)):
        records, report, files = export(text.encode(), i)
        if not records:
            continue
        valid = files["valid.ris"]
        all_files.append(valid)
        if set(report["by_code"]) & {"YearFormat", "UnknownYear"}:
            project(valid, error="an integer")
            failed += 1
        else:
            require(len(project(valid)) == len(records), name)
            accepted.append(valid)
        if "csv" in report["formats"]:
            for_csv.append(valid)
        else:
            require(report["by_code"].get("CSVLimit") == 1 and len(values(records[0], "AU")) == 7456
                    and "asreview.csv" not in files, f"{name} unexpected CSV exclusion")
        for ext in report["formats"]:
            try:
                verify(project(files["asreview." + ext], ext), records, ext == "csv")
            except Exception as exc:
                raise AssertionError(f"{name} ({ext}): {exc}") from exc
    require((len(accepted), failed, len(all_files)) == (36, 10, 46), "Unexpected control imports")
    records, report, files = export(b"".join(accepted), "combined")
    require(len(records) == 377, "Unexpected joined dataset")
    original = project(files["valid.ris"])
    missing = set()
    for key, tags, code, count in (("title", ("TI", "T1"), "TitleColumn", 34),
                                   ("abstract", ("AB", "N2"), "AbstractColumn", 26)):
        observed = {r["record"] for r, row in zip(records, original, strict=True)
                    if values(r, *tags) and not row[key]}
        predicted = {n["record"] for n in report["issues"] if n["code"] == code}
        require(observed == predicted and len(observed) == count, f"{key} risk predictions")
        missing.update(observed)
    require(sorted(missing) == report["column_risks"] and len(missing) == 39, "Overlapping column risks")
    restored = verify(project(files["asreview.ris"]), records)
    require((restored["title"], restored["abstract"]) == (297, 249), "Missing projected text")
    print("Controls: 10 year failures. Correctly located 34 titles and 26 abstracts across 39 records.")
    records, report, files = export(b"".join(all_files), "all")
    require(len(records) == 390 and report["by_code"]["UnknownYear"] == 1, "All sources")
    require(report["formats"] == ["ris"], "Long author CSV should be withheld")
    print("46 individual projects + combined 390 records, RIS:", verify(project(files["asreview.ris"]), records))
    records, report, files = export(b"".join(for_csv), "csv")
    require(len(for_csv) == 45 and len(records) == 389, "Unexpected CSV selection")
    print("45 individual projects + combined 389 records, CSV:", verify(project(files["asreview.csv"], "csv"), records, True))

    screen = (ROOT / "fixtures/screening.ris").read_bytes()
    for name, data in (("screen", screen), ("restored", screen.replace(
            b"ASReview_not_seen\n", b"ASReview_not_seen\nER  -\n"))):
        records, report, files = export(data, name)
        require([label(r) for r in records] == ([1, 0] if name == "screen" else [1, None, 0]), name)
        for ext in ("ris", "csv"):
            raw = files["asreview." + ext]
            if versions["pandas"] == "3.1.2" and name == "screen" and ext == "ris":
                project(raw, ext, error="included")
                require("AllLabelled" in report["by_code"], "Missing pandas 3 warning")
            else:
                verify(project(raw, ext), records, ext == "csv")
    print("Verified ASReview screening labels and quarantined source IDs.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, help="local cache of the 51 pinned fixtures")
    args = parser.parse_args()
    if os.environ.get("_MOONRIS_LAB_CHILD") == "1":
        exercise(args.cache)
    else:
        # The LAB import itself opens a process-local SQLite cache. Let the child
        # exit before cleaning the directory, including on Windows.
        with tempfile.TemporaryDirectory(prefix="moonris-lab-") as folder:
            command = [sys.executable, "-X", "utf8", Path(__file__).resolve()]
            if args.cache:
                command += ["--cache", args.cache.resolve()]
            subprocess.run(command, cwd=folder, env={**os.environ, "_MOONRIS_LAB_CHILD": "1"}, check=True)
