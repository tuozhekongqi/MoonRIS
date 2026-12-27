"""Exercise the actual MoonRIS and MoonCite executables on three small fixtures."""
import argparse
import hashlib
import json
import tempfile
from pathlib import Path

from commands import ROOT, build, invoke

FIXTURES = ROOT / "fixtures"


def require(condition, reason):
    # Keep acceptance checks enabled even under python -O.
    if not condition:
        raise ValueError(reason)


def read(path):
    return json.loads(path.read_bytes())


def verify_schema(items):
    from jsonschema import Draft7Validator

    source = (ROOT / "tools/schema/csl-data.json").read_bytes()
    require(hashlib.sha256(source).hexdigest() ==
            "23b2c062d7526060f4631bb04b4b3ba237e488484253e327bd00fa691861b811",
            "CSL schema checksum mismatch")
    schema = json.loads(source)
    Draft7Validator.check_schema(schema)
    Draft7Validator(schema).validate(items)


def fields(record):
    return [(f["tag"], f["value"]) for f in record["fields"]]


def inspect(cli, path, expected=0):
    return json.loads(invoke(cli, "inspect", path, expected=expected).stdout)


def batch_import(cli, out):
    source = FIXTURES / "import.ris"
    inspection = invoke(cli, "inspect", source).stdout
    info = json.loads(inspection)
    first, second = info["records"]
    require(fields(first) == [
        ("TI", "湿地鸟类观察（示例）"), ("AU", "林月"), ("AU", "Lee, Alex"),
        ("KW", "湿地"), ("KW", "wetland"),
        ("AB", "第一行包含 ER 字样。\n  Second line with Δ.\n\n  空行后的内容也应保留。"),
        ("U9", "local-α"),
    ], "first record changed")
    require(fields(second) == [
        ("TI", "River survey (example)"), ("AU", "Example Research Group"), ("AU", "陈舟"),
        ("KW", "河流"), ("KW", "water"), ("AB", "Observation notes 🐦"),
    ], "second record changed")
    invoke(cli, "split", source, out)
    require((out / "valid.ris").read_bytes() == source.read_bytes(), "canonical file changed")
    require((out / "rejected.raw").read_bytes() == b"", "unexpected rejected bytes")
    require(inspect(cli, out / "valid.ris") == info, "round trip changed fields or positions")
    (out / "inspect.json").write_bytes(inspection)
    print("1. 批量导入通过，2 条记录、4 名作者、4 个关键词、2 段摘要，含空行和未知标签。")


def recover(cli, out):
    source = FIXTURES / "missing-er.ris"
    first = invoke(cli, "check", "--strict", source, expected=1).stdout.decode()
    require(all(k in first for k in ("#2", "第 13 行", "MissingER")), "wrong strict error")
    result = invoke(cli, "split", source, out, expected=1)
    report = read(out / "report.json")
    require(report["counts"] == {"total": 3, "valid": 2, "rejected": 1, "warnings": 0},
            "wrong recovery counts")
    issue, = report["diagnostics"]
    require((issue["record"], issue["line"], issue["code"]) == (2, 13, "MissingER"),
            "wrong detection location")
    bad, = [s for s in report["spans"] if s["status"] == "rejected"]
    data = source.read_bytes()
    raw = b"".join(data.splitlines(keepends=True)[9:12])
    start = bad["input_offset"]
    require((bad["record"], bad["start_line"], bad["end_line"], bad["rejected_offset"]) ==
            (2, 10, 12, 0), "wrong quarantine range")
    require((out / "rejected.raw").read_bytes() == data[start:start + bad["byte_length"]] == raw,
            "quarantine differs from source bytes")
    original = inspect(cli, source, 1)["records"]
    require([r["record"] for r in original] == [1, 3], "recovery renumbered the originals")
    invoke(cli, "check", "--strict", out / "valid.ris")
    saved = inspect(cli, out / "valid.ris")["records"]
    require([fields(r) for r in saved] == [fields(r) for r in original], "valid fields changed")
    require([[v for t, v in fields(r) if t == "AU"] for r in saved] ==
            [["王明", "林月"], ["示例实验室"]], "author leaked across damaged record")
    require([v for r in saved for t, v in fields(r) if t == "TI"] ==
            ["城市鸟类观察", "湿地监测"], "wrong surviving titles")
    print("2. 分流通过，严格检查和原始字节索引一致。")
    print(result.stdout.decode().strip())


def citations(cite, out):
    source = FIXTURES / "journal.ris"
    result = invoke(cite, source, out, expected=1)
    summary = result.stdout.decode().splitlines()
    require(summary[0] == "有效文献 3 条，隔离 1 段" and
            "MoonCite 排版 2 条，跳过 1 条" in summary[2], "incorrect summary units")
    report = read(out / "report.json")
    require(report["counts"] == {"total": 4, "valid": 3, "rejected": 1, "warnings": 0},
            "RIS and conversion failures were conflated")
    require((out / "rejected.raw").read_bytes() ==
            b"".join(source.read_bytes().splitlines(keepends=True)[11:13]), "wrong damaged text")
    require(b"TY  - BOOK" in (out / "valid.ris").read_bytes(), "skipped book lost in valid RIS")
    require(read(out / "items.json") == [
        {"id": "ris-1", "type": "article-journal", "author": [{"literal": "Wickham, Hadley"}],
         "title": "Tidy Data", "container-title": "Journal of Statistical Software",
         "volume": "59", "issue": "10", "page": "1-23", "DOI": "10.18637/jss.v059.i10",
         "issued": {"date-parts": [[2014, 9, 12]]}},
        {"id": "ris-3", "type": "article-journal",
         "author": [{"literal": "示例实验室, 中文组"}, {"literal": "陈"}],
         "title": '观察 "ER" 与 Unicode 🚲', "container-title": "示例期刊",
         "issued": {"date-parts": [[2024, 5]]}},
    ], "unexpected CSL-JSON metadata")
    notices = read(out / "conversion.json")["notices"]
    require([(n["record"], n["line"], n["tag"], n["code"]) for n in notices] == [
        (3, 19, "Y1", "PartialDate"), (3, 20, "U9", "UnmappedField"),
        (4, 22, "TY", "UnsupportedType"),
    ], "conversion notices lost source locations")
    text = (out / "bibliography.txt").read_bytes().decode()
    require(text == (
        "Wickham, Hadley. Tidy Data. Journal of Statistical Software, 2014, 59(10): 1-23. "
        "https://doi.org/10.18637/jss.v059.i10\n"
        '示例实验室, 中文组; 陈. 观察 "ER" 与 Unicode 🚲. 示例期刊, 2024\n'
    ), "MoonCite output changed")
    print("3. JOUR 转换和 MoonCite 排版通过。")
    print(result.stdout.decode().strip())
    print(text.rstrip())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="new output directory (default: fresh temp folder)")
    parser.add_argument("--schema", action="store_true", help="also check Draft 7 with jsonschema")
    args = parser.parse_args()
    cli = build("cli")
    cite = build("examples/mooncite", frozen=False)
    if args.output:
        root = args.output.absolute()
        root.mkdir()
    else:
        root = Path(tempfile.mkdtemp(prefix="moonris-"))
    print(f"输出目录 {root}", flush=True)
    batch_import(cli, root / "01-import")
    recover(cli, root / "02-recovery")
    citations(cite, root / "03-citations")
    if args.schema:
        verify_schema(read(root / "03-citations/items.json"))
        print("CSL-JSON Schema 校验通过。")


if __name__ == "__main__":
    main()
