"""Optional second CSL consumer, built in a temporary directory."""
import hashlib
import io
import json
import subprocess
import sys
import zipfile
from collections import Counter
from pathlib import Path

from demo import require

REVISION = "5d2129d066142d27a78c5f1eb226391caa4debb1"
URL = f"https://codeload.github.com/tforgit/gb7714-mbt/zip/{REVISION}"
SHA256 = "b46d896d490facf734fd9d855755380619b744342f646f8a23b8ddd7ee8d8c0a"


def check(archive, folder, original, scoped):
    require(hashlib.sha256(archive).hexdigest() == SHA256, "Wrong gb7714-mbt 0.5.0 archive")
    root = folder / "gb7714"
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        for name in z.namelist():
            entry = Path(name)
            if not name.startswith(f"gb7714-mbt-{REVISION}/") or name.endswith("/"):
                continue
            if entry.suffix not in (".mbt", ".mbti") and entry.name not in ("moon.mod", "moon.pkg"):
                continue
            dest = root.joinpath(*entry.parts[1:]).resolve()
            require(dest.is_relative_to(root.resolve()), "Invalid gb7714-mbt path")
            dest.parent.mkdir(exist_ok=True, parents=True)
            dest.write_bytes(z.read(name))
    binary, = json.loads(subprocess.check_output(
        ["moon", "run", "cmd/gb7714", "--target", "js", "--build-only", "--frozen"],
        cwd=root))["artifacts_path"]
    if sys.platform == "win32" and binary.startswith("\\\\?\\") and binary[5:7] == ":\\":
        binary = binary[4:]

    def render(files, standard, count):
        p = subprocess.run(["node", binary, *files, "--standard", standard, "--report-json"],
                           capture_output=True, timeout=90, check=True)
        lines = p.stdout.decode().splitlines()
        require(len(lines) == count and all(line.strip() for line in lines), f"gb7714 {standard}")
        return Counter(d["code"] for d in json.loads(p.stderr or "[]"))

    require(len(scoped) == len(original) == 32, "Skip only the 19 empty CSL arrays")
    summary = {}
    for edition in ("2015", "2025"):
        for path in scoped:
            render([path], edition, len(json.loads(path.read_bytes())))
        combined = render(scoped, edition, 267)
        summary[edition] = combined
        require(not combined["duplicate-key"], "Non-unique scoped IDs")
        print(f"GB/T 7714-{edition}: 32 files, 267 references, no duplicate keys.")
    before, after = render(original, "2015", 267), summary["2015"]
    require(before["duplicate-key"] == 167 and before["duplicate-doi"] == after["duplicate-doi"] == 108,
            "Batch names must disambiguate keys without deduplicating records")
    print("2015 control: duplicate keys 167 -> 0. Duplicate DOI notices unchanged at 108.")
