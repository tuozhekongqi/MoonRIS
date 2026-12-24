"""Compare MoonRIS with rispy 0.10.0, keeping third-party text out of the repo."""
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
    print(dict(totals))
    print(dict(codes))


if __name__ == "__main__":
    names, samples = fetch()
    compare(names, samples, run(samples))
