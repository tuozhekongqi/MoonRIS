"""Compare real ASReview exports with rispy and validate the actual rendered metadata."""
import argparse
import hashlib
import io
import tempfile
from collections import Counter
from pathlib import Path

import rispy

from commands import build, invoke
from corpus import REVISIONS, expected_doi, get
from demo import fields, inspect, read, require, verify_schema

BASE = "tests/demo_data/_baseline.ris"
MANY = "asreview/webapp/tests/data/ris_many_authors.ris"
SHA256 = {
    BASE: "89725b5e5d629a0f92e514031fbd3dbec7e11cfed9fa477ace7a6f7069d7cd63",
    MANY: "ef70b081a0e33c0a1d1582493962edb76f16239f54b7a3875680a5b47d03b10b",
}


def sample(name, root, cache):
    path = root / Path(name).name
    commit = REVISIONS["asreview/asreview"]
    url = f"https://raw.githubusercontent.com/asreview/asreview/{commit}/{name}"
    data = (cache / path.name).read_bytes() if cache else get(url)
    require(hashlib.sha256(data).hexdigest() == SHA256[name], f"unexpected bytes for {name}")
    path.write_bytes(data)
    return path


def reference(path):
    text = path.read_bytes().decode("utf-8-sig")
    return rispy.load(io.StringIO(text, newline=None))


def baseline(cli, cite, path, out):
    rows = reference(path)
    records = inspect(cli, path)["records"]
    invoke(cite, path, out)
    items = read(out / "items.json")
    verify_schema(items)
    lines = (out / "bibliography.txt").read_bytes().decode().splitlines()
    source = path.read_bytes().decode("utf-8-sig").replace("\r\n", "\n").split("\n")
    saved = inspect(cli, out / "valid.ris")["records"]
    require(len(records) == len(rows) == len(items) == len(lines) == len(saved) == 100,
            "expected 100 imported, normalized, converted and rendered records")
    require(read(out / "conversion.json")["by_code"] ==
            {"PartialDate": 7, "DatePrecision": 93, "UnmappedField": 1710, "SamePage": 12},
            "unexpected conversion notices")
    total, differences = Counter(), []
    for index, (record, ref, item, line, restored) in enumerate(zip(records, rows, items, lines, saved), 1):
        where = f"ASReview record {index}"
        pairs = fields(record)
        require(pairs == fields(restored), f"{where}: field round trip")
        total.update(tag for tag, _ in pairs)
        require(record["kind"] == ref["type_of_reference"] == restored["kind"] == "JOUR", where)
        for tag, key in (("TI", "title"), ("AU", "authors"), ("KW", "keywords"),
                         ("PY", "year"), ("DO", "doi"), ("JF", "alternate_title3")):
            expected = ref.get(key, [])
            if not isinstance(expected, list):
                expected = [expected]
            require([value for name, value in pairs if name == tag] == expected, f"{where}: {tag}")
        abstracts = [f for f in record["fields"] if f["tag"] == "AB"]
        require(len(abstracts) == int("abstract" in ref), f"{where}: abstract count")
        for abstract in abstracts:
            raw = "\n".join(source[abstract["start_line"] - 1:abstract["end_line"]])
            require(raw == "AB  - " + abstract["value"], f"{where}: original abstract")
            if abstract["value"] != ref["abstract"]:
                require(" ".join(abstract["value"].split()) == " ".join(ref["abstract"].split()),
                        f"{where}: abstract text differs")
                differences.append(index)
        require(item["id"] == f"ris-{index}" and item["type"] == "article-journal", where)
        require(item["author"] == [{"literal": a} for a in ref["authors"]], f"{where}: names")
        date = [int(part) for part in ref.get("date", ref["year"]).split("/")]
        require(date[0] == int(ref["year"]) and item["issued"]["date-parts"] == [date],
                f"{where}: calendar precision")
        require(item["title"] == ref["title"] and item["DOI"] == ref["doi"] and
                item["container-title"] == ref["alternate_title3"], f"{where}: CSL fields")
        # Reconstruct the complete reference independently from rispy fields.
        authors = "; ".join(name.strip() for name in ref["authors"])
        title = ref["title"].strip()
        journal = f"{ref['alternate_title3']}, {ref['year']}"
        volume = ref.get("volume", "")
        if "number" in ref:
            volume += f"({ref['number']})"
        pages = ref.get("start_page", "")
        if ref.get("end_page", pages) != pages:
            pages += "-" + ref["end_page"]
        issue = ": ".join(x for x in (volume, pages) if x)
        if issue:
            journal += ", " + issue
        expected = "".join(p + (" " if p.endswith((".", "?", "!")) else ". ")
                           for p in (authors, title, journal))
        require(line == expected + expected_doi(ref["doi"]),
                f"{where}: rendered line differs from rispy metadata")
    require((total["AU"], total["KW"], total["AB"]) == (648, 390, 98), "unexpected field counts")
    require(differences == [11, 18, 59, 64, 81, 91, 95, 96], "abstract differences changed")
    print("ASReview: 100 JOUR, 648 AU, 390 KW, 98 AB. CSL schema and 100 references OK.")
    print("Abstract whitespace differs from rispy in records", differences)


def many(cli, cite, path, out):
    ref, = reference(path)
    record, = inspect(cli, path)["records"]
    authors = [name for tag, name in fields(record) if tag == "AU"]
    require(len(authors) == 7456 and authors == ref["authors"], "long author list changed")
    invoke(cite, path, out)
    items = read(out / "items.json")
    verify_schema(items)
    item, = items
    require([n["literal"] for n in item["author"]] == authors, "CSL author list changed")
    text = (out / "bibliography.txt").read_bytes().decode()
    require(text == "; ".join(a.strip() for a in authors) + ". " + ref["title"] + "\n",
            "long reference or its separators changed")
    print("ASReview: 7456 ordered AU values match rispy, CSL-JSON and the rendered list.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, help="read the two named .ris files locally")
    args = parser.parse_args()
    cli, cite = build("cli"), build("examples/mooncite", frozen=False)
    with tempfile.TemporaryDirectory(prefix="moonris-public-") as folder:
        root = Path(folder)
        baseline(cli, cite, sample(BASE, root, args.cache), root / "rendered")
        many(cli, cite, sample(MANY, root, args.cache), root / "long-list")


if __name__ == "__main__":
    main()
