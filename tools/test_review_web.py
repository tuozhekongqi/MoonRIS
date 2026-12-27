"""Compare the released JavaScript adapter and the wasm CLI on identical bytes."""
import argparse
import base64
import json
import subprocess
import tempfile
from pathlib import Path

from build_review import build_engine
from commands import ROOT, build
from demo import read, require


def encoded(data):
    return base64.b64encode(data).decode("ascii")


def cases():
    expectations = {
        "ambiguous.ris": {"codes": ["EarlyEnd"]},
        "screening.ris": {"demo": True},
        "missing-er.ris": {"demo": True},
    }
    for fixture in sorted((ROOT / "fixtures").glob("*.ris")):
        yield fixture.name, fixture.read_bytes(), expectations.get(fixture.name, {})
    # An external name must have no effect on the reader or the test oracle.
    for name, source in (("review-copy.ris", "ambiguous"), ("ambiguous.ris", "journal"),
                         ("screening.ris", "journal"), ("missing-er.ris", "journal")):
        yield name, (ROOT / f"fixtures/{source}.ris").read_bytes(), {}
    for raw in ("", "\ufeff", "before\r\nTY  - JOUR\nAU  - 🚲\rER  -\r\nER  -",
                "TY  - JOUR\nAB  - First\n  ER - prose\nAU  - Y\nER  -\n",
                "TY  - JOUR\nTI  - A\nTI  - B\nAU  - X\nU9  - C\nAU  - Y\nER  -",
                "TY  - JOUR\nAB  - Alpha\n\n  Beta\nAU  - Z\nER  -",
                "TY  - JOUR\nTI  - title\nER  - unexpected\n"):
        yield "edge", raw.encode(), {}
    yield "no-lf", (ROOT / "fixtures/ambiguous.ris").read_bytes().rstrip(b"\n"), {"codes": ["EarlyEnd"]}
    text = (ROOT / "fixtures/screening.ris").read_bytes().decode()
    text = text.replace("audit B", "骑行 🚲")
    for bom in ("", "\ufeff"):
        for end in ("\n", "\r", "\r\n"):
            for final in ("", end):
                yield "variant", (bom + text.rstrip("\n").replace("\n", end) + final).encode(), {"demo": True}
    yield "large", ("TY  - JOUR\nTI  - 🚲" + "大" * 349526 + "\nER  -").encode(), {}


def compare(web, cli, inputs):
    review = build("examples/review/cmd")
    with tempfile.TemporaryDirectory(prefix="ris-review-") as folder:
        root = Path(folder)
        src = root / "input.ris"
        jobs = []
        for index, (name, data, expect) in enumerate(inputs):
            src.write_bytes(data)
            out = root / str(index)
            result = subprocess.run(["moonrun", cli, "--", "split", src, out], capture_output=True,
                                    timeout=60)
            require(result.returncode in (0, 1), result.stderr.decode(errors="replace"))
            report = read(out / "report.json")
            target = root / f"review-{index}"
            projected = subprocess.run(["moonrun", review, "--", "--asreview", src, target],
                                       capture_output=True, timeout=60)
            require(projected.returncode == result.returncode, projected.stderr.decode(errors="replace"))
            for file in ("report.json", "valid.ris", "rejected.raw"):
                require((target / file).read_bytes() == (out / file).read_bytes(), f"{name}: {file}")
            copies = {p.suffix[1:]: encoded(p.read_bytes()) for p in target.glob("asreview.*")
                      if p.suffix != ".json"}
            jobs.append({"name": name, "input": encoded(data), "report": report, "expect": expect,
                         "asreview": read(target / "asreview.json"), "copies": copies,
                         "valid": encoded((out / "valid.ris").read_bytes()),
                         "bad": encoded((out / "rejected.raw").read_bytes())})
        subprocess.run(["node", ROOT / "tools/check_review.mjs", web],
                       input=json.dumps(jobs).encode("ascii"), check=True, timeout=120)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--corpus", action="store_true", help="include the 51 pinned exports")
    parser.add_argument("--cache", type=Path, help="local directory of public fixtures")
    parser.add_argument("--extra", type=Path, help="compare additional .ris files in this directory")
    parser.add_argument("--expect", type=Path, help="optional JSON expectations for --extra, by filename")
    args = parser.parse_args()
    inputs = list(cases())
    if args.corpus:
        from corpus import fetch

        names, samples = fetch(args.cache)
        for name, text in zip(names, samples, strict=True):
            expect = {"codes": [], "corpus": True}
            if Path(name).name == "RisImporterTest1.ris":
                expect["unsafe"] = 10
            inputs.append((name, text.encode(), expect))
    if args.extra:
        expected = read(args.expect) if args.expect else {}
        paths = sorted(args.extra.glob("*.ris"))
        require(paths and set(expected) <= {f.name for f in paths}, "Missing --extra inputs")
        inputs.extend((f.name, f.read_bytes(), expected.get(f.name, {})) for f in paths)
    elif args.expect:
        parser.error("--expect requires --extra")
    compare(build_engine(), build("cli"), inputs)


if __name__ == "__main__":
    main()
