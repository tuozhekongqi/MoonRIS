"""Compare MoonRIS with rispy 0.10.0, keeping third-party text out of the repo."""
import argparse
import hashlib
import io
import json
import re
import shutil
import subprocess
import tempfile
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import quote, unquote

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


def get(url, *, accept=None):
    # A file allows curl to truncate a partial response before retrying.
    with tempfile.TemporaryDirectory() as folder:
        output = Path(folder) / "data"
        headers = ["-H", f"Accept: {accept}"] if accept else []
        subprocess.run(["curl", "-fsSL", "--retry", "3", "--retry-all-errors",
                        "--max-time", "90", *headers, "-o", output, url], check=True)
        return output.read_bytes()


def read_sample(name, digest, cache=None):
    """Keep the revision and digest fixed even when the raw endpoint is down."""
    if cache is not None:
        data = (cache / Path(name).name).read_bytes()
    else:
        owner, project, path = name.split("/", 2)
        repo = f"{owner}/{project}"
        revision = REVISIONS[repo]
        try:
            data = get(f"https://raw.githubusercontent.com/{repo}/{revision}/{quote(path)}")
        except subprocess.CalledProcessError:
            data = get(f"https://api.github.com/repos/{repo}/contents/{quote(path)}?ref={revision}",
                       accept="application/vnd.github.raw+json")
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"{name}: SHA-256 mismatch")
    return data


def fetch(cache=None):
    """Read the exact same exports online or from a flat, read-only cache."""
    entries = Path(__file__).with_suffix(".sha256").read_text(encoding="utf-8").splitlines()
    hashes, names = zip(*(entry.split("  ", 1) for entry in entries), strict=True)
    if len(set(Path(name).name for name in names)) != 51 or len(names) != 51:
        raise ValueError("Expected 51 distinct fixture filenames")

    def load(name, digest):
        return read_sample(name, digest, cache).decode("utf-8")

    with ThreadPoolExecutor(4) as pool:
        samples = list(pool.map(load, names, hashes))
    if len(set(samples)) != 51:
        raise ValueError("Expected 51 distinct samples")
    return names, samples


def run(samples, peer=None):
    # Keep generated inputs and dependency resolution outside the source modules.
    source = Path(__file__).resolve().parent / ("probe" if peer is None else "peer")
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        if peer is None:
            library = source.parents[1] / "lib"
        else:
            library = root / "peer"
            unpack_peer(peer, library)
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
                                        "--deny-warn", "--frozen"], cwd=root)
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
        ref = reference(raw)
        actual = [{"kind": r["kind"], "authors": [v for t, v in r["fields"] if t == "AU"],
                   "titles": [v for t, v in r["fields"] if t == "TI"]} for r in output["records"]]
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
    exports = []
    with tempfile.TemporaryDirectory(prefix="moonris-split-") as folder:
        source = Path(folder) / "input.ris"
        for index, (name, text, ref) in enumerate(zip(names, samples, results, strict=True)):
            data = text.encode("utf-8")
            source.write_bytes(data)
            out = Path(folder) / str(index)
            expected = int(ref["rejected"] > 0)
            split = invoke(cli, "split", source, out, expected=expected)
            if name.endswith("/ovid_psycinfo.ris"):
                require(split.stdout.decode().splitlines()[0] == "有效文献 6 条，隔离 7 段",
                        f"{name}: external notes counted as references")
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
            original = [s["record"] for s in report["spans"] if s["status"] == "valid"]
            for number, row, wanted in zip(original, saved, ref["records"], strict=True):
                require(number == wanted["record"] and row["kind"] == wanted["kind"] and
                        fields(row) == [tuple(pair) for pair in wanted["fields"]],
                        f"{name}: changed type, field order or content in source #{number}")
                counts.update(records=1, fields=len(row["fields"]))
            exports.append(valid.read_bytes().decode())
            require(len(reference(exports[-1])) == len(saved),
                    f"{name}: rispy reimport count")
            invoke(cli, "split", valid, out / "again")
            require(valid.read_bytes() == (out / "again/valid.ris").read_bytes(),
                    f"{name}: normalization changed")
            require(source.read_bytes() == data, f"{name}: input changed")
            counts.update(files=1, bytes=len(data), quarantined_bytes=bad, with_rejections=expected)
    require(counts["records"] == 390 and counts["fields"] == 15404 and
            counts["bytes"] == 1106678 and counts["quarantined_bytes"] == 23849,
            f"File totals changed: {counts}")
    print("CLI", dict(counts))
    return exports


def unpack_peer(data, library):
    """Build a fixed comparison parser in a temporary workspace, outside the project."""
    from zipfile import ZipFile

    if hashlib.sha256(data).hexdigest() != "369284ac4ec2b496ac43301e0f4c1961d5037049b66e557af4e9bb21198ed21c":
        raise ValueError("Unexpected layooo-lyers/ris 0.2.0 archive")
    library.mkdir()
    with ZipFile(io.BytesIO(data)) as archive:
        for name in ("moon.mod", "moon.pkg", "LICENSE", "advanced.mbt", "export.mbt", "parser.mbt",
                     "ris.mbt", "types.mbt", "validator.mbt"):
            (library / name).write_bytes(archive.read(name))


def compare_readers(names, samples, exports, results, archive):
    from commands import ROOT, build, invoke
    from demo import require

    def asreview_rows(raw):
        return rispy.load(io.StringIO(raw, newline=None), skip_unknown_tags=True)

    cli = build("cli")
    with tempfile.TemporaryDirectory(prefix="moonris-screen-") as folder:
        out = Path(folder)
        for name, status in [("screening", 1), ("ambiguous", 0)]:
            invoke(cli, "split", ROOT / f"fixtures/{name}.ris", out / name, expected=status)
        screening = (out / "screening/valid.ris").read_bytes().decode()
        ambiguous = (out / "ambiguous/valid.ris").read_bytes().decode()
        require(ambiguous.encode() == (ROOT / "fixtures/ambiguous.ris").read_bytes(),
                "unexpected change to ambiguous line")
    wanted = [("A", "review-A", ["audit A", "ASReview_relevant"]),
              ("C", "review-C", ["audit C", "ASReview_irrelevant"])]
    require([(r["title"], r["id"], r["notes"]) for r in asreview_rows(screening)] == wanted,
            "rispy: detached screening labels")
    require([r["authors"] for r in asreview_rows(ambiguous)] == [["Y"]],
            "rispy no longer treats ER - prose as a continuation")
    data = archive.read_bytes() if archive else get(
        "https://download.mooncakes.io/user/layooo-lyers/ris/0.2.0.zip")
    counts = run(samples + exports + [screening, ambiguous], peer=data)
    before, after = counts[:len(samples)], counts[len(samples):-2]
    require(sum(before) == 412, "peer: raw import total")
    for name, actual, result in zip(names, after, results, strict=True):
        require(actual == len(result["records"]), f"{name}: peer reimport count")
    require(counts[-2] == [[title, [], [key], notes] for title, key, notes in wanted],
            "peer: detached screening labels")
    require(counts[-1] == [["", [], [], []], ["", ["Y"], [], []]],
            "peer behavior changed for ER - prose")
    print(f"layooo-lyers/ris 0.2.0: {sum(before)} raw, {sum(after)} reimported.")
    print("Both readers retain A/C notes. ER - prose: rispy 1 record, peer 2 records.")


def expected_doi(value):
    """Independently decode a resolver path and quote each DOI segment."""
    prefix = re.match(r"^(?:https?://)?(?:dx\.)?doi\.org/", value, re.I)
    if prefix:
        path = re.split("[?#]", value[prefix.end():].strip(), maxsplit=1)[0]
        if re.search(r"%(?![0-9a-fA-F]{2})", path):
            return value
        try:
            bare = unquote(path, errors="strict")
        except UnicodeError:
            return value
    else:
        bare = re.sub(r"^doi:\s*", "", value, flags=re.I)
    if not re.fullmatch(r"10\.[0-9]{4,9}/[^\s\x00-\x1f\x7f]+", bare):
        return value
    parts = bare.split("/")
    return "https://doi.org/" + parts[0] + "".join(
        ("%2F" if part in (".", "..") else "/") + quote(part, safe="():;") for part in parts[1:])


def expected_line(item):
    """Assemble plain text from the serialized CSL fields, independently of MoonCite."""

    names = "; ".join(a["literal"].strip() for a in item.get("author", []))
    volume = item.get("volume", "")
    if "issue" in item:
        volume += f"({item['issue']})"
    issue = ": ".join(x for x in (volume, item.get("page")) if x)
    year = str(item["issued"]["date-parts"][0][0]) if "issued" in item else ""
    journal = ", ".join(x for x in (item.get("container-title"), year, issue) if x)
    doi = expected_doi(item.get("DOI", ""))
    parts = [part.strip() for part in (names, item["title"], journal, doi) if part]
    return "".join(p + (" " if p[-1] in ".?!。！？…" else ". ") for p in parts[:-1]) + parts[-1]


def compare_citations(names, samples, results, gb=False, archive=None):
    from commands import build, invoke
    from demo import read, require, verify_schema

    cite = build("examples/mooncite", frozen=False)
    items_all, codes = [], Counter()
    original, scoped = [], []
    with tempfile.TemporaryDirectory(prefix="moonris-cite-") as folder:
        source = Path(folder) / "journal.ris"
        for index, (name, text, ref) in enumerate(zip(names, samples, results, strict=True)):
            source.write_bytes(text.encode())
            out = Path(folder) / str(index)
            ids = [f"ris-{r['record']}" for r in ref["records"] if r["kind"] == "JOUR" and
                   any(tag in ("TI", "T1") and value.strip() for tag, value in r["fields"])]
            invoke(cite, source, out, expected=int(ref["rejected"] > 0 or
                                                   len(ids) != len(ref["records"])))
            items = read(out / "items.json")
            require([item["id"] for item in items] == ids, f"{name}: conversion order")
            if gb and items:
                prefix = f"source-{index}"
                dest = Path(folder) / prefix
                invoke(cite, "--id-prefix", prefix, source, dest,
                       expected=int(ref["rejected"] > 0 or len(ids) != len(ref["records"])))
                require(read(dest / "items.json") == [dict(i, id=f"{prefix}-{i['id']}") for i in items],
                        f"{name}: batch prefix changed the metadata")
                original.append(out / "items.json")
                scoped.append(dest / "items.json")
            rendered = (out / "bibliography.txt").read_bytes().decode()
            require(rendered == "".join(expected_line(item) + "\n" for item in items),
                    f"{name}: reference text or separators")
            require(len(rendered.splitlines()) == len(items), f"{name}: embedded line break")
            codes.update(read(out / "conversion.json")["by_code"])
            items_all.extend(items)
        if gb:
            import gb7714

            gb7714.check(archive.read_bytes() if archive else get(gb7714.URL),
                         Path(folder), original, scoped)
    require(len(items_all) == 267 and codes["MissingTitle"] == 6 and
            codes["UnsupportedType"] == 117, "unexpected citation totals")
    verify_schema(items_all)
    full = [item for item in items_all if len(item.get("issued", {}).get("date-parts", [[]])[0]) == 3]
    require(len(full) == 193 and len({item["DOI"] for item in full}) == 98, "Unexpected date precision")
    print("Citations: 267 full lines, 6 missing titles, 117 unsupported types.",
          codes["UnrecognizedDOI"], "unrecognized DOI values.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", action="store_true", help="also verify file-level splits")
    parser.add_argument("--cite", action="store_true", help="check all rendered lines and CSL metadata")
    parser.add_argument("--gb", action="store_true", help="also test prefixed batches in gb7714-mbt 0.5.0")
    parser.add_argument("--gb-archive", type=Path, help="local pinned gb7714-mbt source zip for --gb")
    parser.add_argument("--peer", action="store_true", help="also run layooo-lyers/ris 0.2.0 and rispy")
    parser.add_argument("--peer-archive", type=Path, help="use a local Mooncakes 0.2.0 zip with --peer")
    parser.add_argument("--cache", type=Path, help="read all 51 named RIS files from this directory")
    parser.add_argument("--save-cache", type=Path, help="copy verified fixtures into a new directory")
    args = parser.parse_args()
    names, samples = fetch(args.cache)
    if args.save_cache:
        args.save_cache.mkdir()
        for name, text in zip(names, samples, strict=True):
            (args.save_cache / Path(name).name).write_bytes(text.encode())
    results = run(samples)
    compare(names, samples, results)
    if args.cli or args.peer:
        exports = compare_files(names, samples, results)
        if args.peer:
            compare_readers(names, samples, exports, results, args.peer_archive)
    if args.cite or args.gb:
        compare_citations(names, samples, results, args.gb, args.gb_archive)
