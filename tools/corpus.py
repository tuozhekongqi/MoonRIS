"""Compare MoonRIS with rispy 0.10.0, keeping third-party text out of the repo."""
import argparse
import hashlib
import io
import json
import shutil
import subprocess
import tempfile
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import quote

import rispy

REVISIONS = {
    "MrTango/rispy": "b7aae3b2069ced3fb75287711300f2edf0bcac21",
    "JabRef/jabref": "6ddcfc749d8b54c2b6d069c713bdeb007554ead3",
    "asreview/asreview": "18ccb07f8e4e437345d5837eba80cefe21d7fed0",
}

# These differences preserve whitespace or isolate malformed input. With pinned
# fixtures and rispy, losing one is also a behavior change worth reviewing.
JABREF = "JabRef/jabref/jablib/src/test/resources/org/jabref/logic/importer/fileformat/"
EXPECTED_DIFFS = {
    JABREF + "RisImporterTest8_date.ris": "author-whitespace",
    JABREF + "RisImporterTestDate1.1.ris": "author-whitespace",
    JABREF + "RisImporterTestDate1.2.ris": "author-whitespace",
    JABREF + "RisImporterTestWithEmptyER.ris": "author-whitespace",
    JABREF + "RisImporterTest1.ris": "count",
    JABREF + "RisImporterTestDoiAndJournalTitle.ris": "count",
    "asreview/asreview/tests/demo_data/baseline_reference_types.ris": "count",
    "asreview/asreview/tests/demo_data/baseline_tag_and_field_definitions.ris": "count",
}


def get(url):
    # A file allows curl to truncate a partial response before retrying.
    with tempfile.TemporaryDirectory() as folder:
        output = Path(folder) / "data"
        subprocess.run(["curl", "-fsSL", "--retry", "3", "--retry-all-errors",
                        "--max-time", "90", "-o", output, url], check=True)
        return output.read_bytes()


def fetch():
    names, samples = [], []
    for repo, sha in REVISIONS.items():
        result = json.loads(get(f"https://api.github.com/repos/{repo}/git/trees/{sha}?recursive=1"))
        if result["truncated"]:
            raise ValueError(f"{repo}: incomplete tree")
        files = sorted((e["path"], e["sha"]) for e in result["tree"]
                       if e["type"] == "blob" and e["path"].lower().endswith(".ris"))
        urls = [f"https://raw.githubusercontent.com/{repo}/{sha}/{quote(p)}" for p, _ in files]
        with ThreadPoolExecutor(6) as pool:
            for (name, digest), data in zip(files, pool.map(get, urls)):
                if hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() != digest:
                    raise ValueError(f"{name}: Git blob mismatch")
                names.append(f"{repo}/{name}")
                samples.append(data.decode("utf-8"))
        print(repo, len(files), flush=True)
    if len(samples) != 51 or len(set(samples)) != 51:
        raise ValueError("Expected 51 distinct samples")
    return names, samples


def run(samples):
    # Keep generated inputs and dependency resolution outside the source modules.
    source = Path(__file__).resolve().parent / "probe"
    library = source.parents[1] / "lib"
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        (root / "probe").mkdir()
        for name in ("main.mbt", "moon.pkg", "moon.mod"):
            shutil.copyfile(source / name, root / "probe" / name)
        subprocess.run(["moon", "work", "init", library, "probe"],
                       cwd=root, check=True)
        # Stay below the compiler's line length limit. JSON escapes all real newlines.
        text = json.dumps(samples)
        chunks = "\n".join(text[i:i + 20000] for i in range(0, len(text), 20000))
        (root / "chunks").write_bytes(chunks.encode("ascii"))
        subprocess.run(["moon", "tool", "embed", "--text", "--name", "corpus",
                        "--input", "chunks", "--output", "probe/input.mbt"], cwd=root, check=True)
        data = subprocess.check_output(["moon", "run", "probe", "--target", "wasm-gc",
                                        "--deny-warn"], cwd=root)
        return json.loads(data)


def reference(raw):
    rows = rispy.load(io.StringIO(raw.removeprefix("\ufeff"), newline=None))
    return [{"kind": row["type_of_reference"], "authors": row.get("authors", []),
             "titles": [row["title"]] if "title" in row else []} for row in rows]


def compare(names, samples, results):
    if len(names) != 51 or len(samples) != 51 or len(results) != 51:
        raise ValueError("Expected 51 samples and 51 probe results")
    totals, codes = Counter(), Counter()
    print("file\trispy\tvalid\trejected\tdifferences\tcodes")
    for name, raw, output in zip(names, samples, results):
        ref, actual = reference(raw), output["records"]
        diff = []
        if len(ref) != len(actual):
            diff.append("count")
        else:
            for key in ("kind", "authors", "titles"):
                if any(x[key] != y[key] for x, y in zip(ref, actual)):
                    diff.append(key)
            if diff == ["authors"] and all(
                x["authors"] == [a.strip() for a in y["authors"]] for x, y in zip(ref, actual)
            ):
                diff = ["author-whitespace"]
        for flag in ("exact", "stable", "strict"):
            if output[flag] is not True:
                raise ValueError(f"{name}: {flag} check failed")
        if name.endswith("/ris_many_authors.ris"):
            if len(ref[0]["authors"]) != 7456 or actual[0]["authors"] != ref[0]["authors"]:
                raise ValueError("Author order changed")
        if name.endswith("/_baseline.ris") and (len(actual) != 100 or diff):
            raise ValueError(f"{name}: baseline import changed")
        totals.update(files=1, rispy=len(ref), valid=len(actual), rejected=output["rejected"],
                      matching=int(not diff), affected=int(output["rejected"] > 0))
        codes.update(output["codes"])
        print(name, len(ref), len(actual), output["rejected"], ",".join(diff) or "-",
              ",".join(sorted(set(output["codes"]))) or "-", sep="\t")
        expected = EXPECTED_DIFFS.get(name, "")
        if ",".join(diff) != expected:
            raise ValueError(f"{name}: expected {expected or 'a match'}, got {diff or 'a match'}")
        if expected == "count" and len(ref) - len(actual) != 1:
            raise ValueError(f"{name}: expected one fewer record than rispy, got {len(actual)} vs {len(ref)}")
    missing = EXPECTED_DIFFS.keys() - set(names)
    if missing:
        raise ValueError(f"Missing differential fixtures: {sorted(missing)}")
    print(dict(totals))
    print(dict(codes))


def compare_files(names, samples, results):
    """Cross-check the CLI against the independent in-memory MoonBit probe."""
    from commands import build, invoke
    from demo import fields, inspect, read, require

    cli = build("cli")
    counts = Counter()
    with tempfile.TemporaryDirectory(prefix="moonris-split-") as folder:
        source = Path(folder) / "input.ris"
        for index, (name, text, ref) in enumerate(zip(names, samples, results, strict=True)):
            data = text.encode("utf-8")
            source.write_bytes(data)
            out = Path(folder) / str(index)
            expected = int(ref["rejected"] > 0)
            invoke(cli, "split", source, out, expected=expected)
            report = read(out / "report.json")
            require(report["counts"]["valid"] == len(ref["records"]) and
                    report["counts"]["rejected"] == ref["rejected"], f"{name}: counts")
            require([d["code"] for d in report["diagnostics"]] == ref["codes"], f"{name}: codes")
            raw = (out / "rejected.raw").read_bytes()
            offset = bad = 0
            for span in report["spans"]:
                size = span["byte_length"]
                require(size > 0 and span["input_offset"] == offset, f"{name}: source offset")
                if span["status"] == "rejected":
                    require(span["rejected_offset"] == bad and
                            raw[bad:bad + size] == data[offset:offset + size], f"{name}: raw bytes")
                    bad += size
                offset += size
            require(offset == len(data) and bad == len(raw), f"{name}: incomplete byte coverage")
            valid = out / "valid.ris"
            invoke(cli, "check", "--strict", valid)
            saved = inspect(cli, valid)["records"]
            for row, wanted in zip(saved, ref["records"], strict=True):
                pairs = fields(row)
                require(row["kind"] == wanted["kind"] and
                        [v for t, v in pairs if t == "AU"] == wanted["authors"] and
                        [v for t, v in pairs if t == "TI"] == wanted["titles"],
                        f"{name}: saved metadata")
            invoke(cli, "split", valid, out / "again")
            require(valid.read_bytes() == (out / "again/valid.ris").read_bytes(),
                    f"{name}: normalization changed")
            require(source.read_bytes() == data, f"{name}: input changed")
            counts.update(files=1, bytes=len(data), quarantined_bytes=bad, with_rejections=expected)
    print("CLI", dict(counts))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", action="store_true", help="also verify file-level splits")
    args = parser.parse_args()
    names, samples = fetch()
    results = run(samples)
    compare(names, samples, results)
    if args.cli:
        compare_files(names, samples, results)
