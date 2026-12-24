"""Build the library ZIP, compare it with Git and run its tests outside moon.work."""
import hashlib
import os
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path

from commands import ROOT

LIB = ROOT / "lib"
REQUIRED = {"moon.mod", "moon.pkg", "pkg.generated.mbti", "README.md", "LICENSE"}


def tracked_files():
    # Capture the index before moon package runs moon check and regenerates .mbti.
    listing = subprocess.check_output(["git", "ls-files", "-z"], cwd=LIB)
    paths = set(listing.decode().split("\0")) - {".moonignore", ""}
    if not REQUIRED <= paths or not any(p.endswith("_test.mbt") for p in paths):
        raise ValueError("missing required library files or tests")
    files = {}
    for name in sorted(paths):
        if "/" in name or (name not in REQUIRED and not name.endswith(".mbt")):
            raise ValueError(f"review the new library file before packaging: {name}")
        data = subprocess.check_output(["git", "show", f":lib/{name}"], cwd=ROOT)
        if (LIB / name).is_symlink() or (LIB / name).read_bytes() != data:
            raise ValueError(f"lib/{name} does not match the Git index")
        files[name] = data
    if files["LICENSE"] != (ROOT / "LICENSE").read_bytes():
        raise ValueError("library and repository licenses differ")
    return files


def verify_files(expected, actual):
    if expected.keys() != actual.keys():
        raise ValueError(f"unexpected or missing files: {sorted(expected.keys() ^ actual.keys())}")
    for name, data in expected.items():
        if actual[name] != data:
            raise ValueError(f"content mismatch: {name}")


def package(scratch, env):
    expected = tracked_files()
    manifest = expected["moon.mod"].decode()
    name, = re.findall(r'^name\s*=\s*"([^"]+)"', manifest, re.M)
    version, = re.findall(r'^version\s*=\s*"([^"]+)"', manifest, re.M)
    target = scratch / "target"
    subprocess.run(
        ["moon", "package", "--list", "--frozen", "--target-dir", target],
        cwd=LIB, env=env, check=True,
    )
    archive, = (target / "publish").glob("*.zip")
    if archive.name != f"{name.replace('/', '-')}-{version}.zip":
        raise ValueError(f"unexpected archive name: {archive.name}")
    with zipfile.ZipFile(archive) as z:
        if len(z.namelist()) != len(set(z.namelist())):
            raise ValueError("duplicate ZIP entries")
        contents = {item.filename: z.read(item) for item in z.infolist()}
        verify_files(expected, contents)
    checksum = hashlib.sha256(archive.read_bytes()).hexdigest()
    print(f"{name}@{version} | {len(contents)} files | SHA256 {checksum}", flush=True)
    unpacked = scratch / "unpacked"
    unpacked.mkdir()
    for path, data in contents.items():
        (unpacked / path).write_bytes(data)
    subprocess.run(["moon", "test", "--deny-warn", "--frozen"], cwd=unpacked, env=env, check=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="moonris-package-") as tmp:
        package(Path(tmp), dict(os.environ, MOON_WORK="off"))
