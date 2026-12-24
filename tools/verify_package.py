"""Check a fresh library ZIP and install it in a new, independent project."""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import threading
import zipfile
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from commands import ROOT

LIB = ROOT / "lib"
REQUIRED = {"moon.mod", "moon.pkg", "pkg.generated.mbti", "README.md", "LICENSE"}


def tracked_files():
    # Capture the index before moon package runs moon check and regenerates .mbti.
    listing = subprocess.check_output(["git", "ls-files", "-z"], cwd=LIB)
    paths = set(listing.decode().split("\0")) - {""}
    if ".moonignore" not in paths:
        raise ValueError("missing package filter")
    if not REQUIRED <= paths or not any(p.endswith("_test.mbt") for p in paths):
        raise ValueError("missing required library files or tests")
    files = {}
    for name in sorted(paths):
        if "/" in name or (name not in REQUIRED | {".moonignore"} and not name.endswith(".mbt")):
            raise ValueError(f"review the new library file before packaging: {name}")
        data = subprocess.check_output(["git", "show", f":lib/{name}"], cwd=ROOT)
        if (LIB / name).is_symlink() or (LIB / name).read_bytes() != data:
            raise ValueError(f"lib/{name} does not match the Git index")
        if name != ".moonignore":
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
    name, = re.findall(r'^name\s*=\s*"([\w-]+/moonris)"', manifest, re.M)
    version, = re.findall(r'^version\s*=\s*"(\d+\.\d+\.\d+)"', manifest, re.M)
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
    payload = archive.read_bytes()
    checksum = hashlib.sha256(payload).hexdigest()
    print(f"{name}@{version} | {len(contents)} files | SHA256 {checksum}", flush=True)
    unpacked = scratch / "unpacked"
    unpacked.mkdir()
    for path, data in contents.items():
        (unpacked / path).write_bytes(data)
    subprocess.run(["moon", "test", "--deny-warn", "--frozen"], cwd=unpacked, env=env, check=True)
    return name, version, payload, contents


@contextmanager
def local_registry(home, name, version, payload):
    # Only the two GET routes used by the Moon CLI for an exact, dependency-free release.
    paths = {
        f"/api/v0/registry/modules/{name}?version={version}": json.dumps({
            "module": name, "version": version, "visibility": "PUBLIC",
            "deps": {}, "checksum": hashlib.sha256(payload).hexdigest(),
        }).encode(),
        f"/user/{name}/{version}.zip": payload,
    }
    served = set()

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path not in paths or "Authorization" in self.headers:
                self.send_error(404)
                return
            data = paths[self.path]
            self.send_response(200)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            served.add(self.path)

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        url = f"http://127.0.0.1:{server.server_port}"
        config = {"api": url, "download": url, "index": url + "/git/index"}
        (home / "config.json").write_text(json.dumps(config), encoding="utf-8")
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield
        finally:
            server.shutdown()
            thread.join()
    if served != paths.keys():
        raise ValueError("the CLI did not download both the release metadata and the ZIP")


def verify_install(app, moon, name, version, contents):
    tree = json.loads(moon("tree", "--json", stdout=subprocess.PIPE).stdout)
    deps = [m for i, m in enumerate(tree["modules"]) if i != tree["root"]]
    if (len(deps) != 1 or deps[0]["source"]["kind"] != "registry"
            or deps[0]["workspace_member"] or deps[0]["name"] != name
            or deps[0]["version"] != version):
        raise ValueError(f"unexpected dependency graph: {deps}")
    dependency = app / ".mooncakes" / name
    paths = list(dependency.iterdir())
    if dependency.resolve() != dependency or any(p.is_symlink() or not p.is_file() for p in paths):
        raise ValueError("expected regular files inside the consumer")
    verify_files(contents, {p.name: p.read_bytes() for p in paths})
    print(f"{name}@{version} | registry dependency | installed files match the ZIP", flush=True)

    readme = contents["README.md"]
    if f"moon add {name}@{version}\n".encode() not in readme:
        raise ValueError("install command in library README does not match the release")
    blocks = re.findall(rb"```moonbit\n(.*?)```", readme, re.S)
    (app / "moon.pkg").write_bytes(blocks[0])
    (app / "main.mbt").write_bytes(blocks[1])
    shutil.copyfile(ROOT / "tools/consumer_wbtest.mbt", app / "consumer_wbtest.mbt")
    moon("fmt", "--check")
    for step in ["check", "build", "test"]:
        moon(step, "--frozen", "--deny-warn")
    run = moon("run", ".", "--frozen", "--deny-warn", stdout=subprocess.PIPE)
    if run.stdout.decode().splitlines() != [
        "TY  - JOUR", "AU  - Lee, May", "AU  - 王明", "TI  - Migration", "ER  -", "",
    ]:
        raise ValueError(f"README example returned {run.stdout!r}")
    print("README example and installed API passed")


def consumer(scratch, name, version, payload, contents, published):
    home, app = scratch / "home", scratch / "app"
    home.mkdir()
    app.mkdir()
    (app / "moon.mod").write_bytes(b'name = "check/consumer"\n')
    # Do not inherit a registry mirror, credentials, workspace or external cache.
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith("MOON")}
    toolchain = os.environ.get("MOON_TOOLCHAIN_ROOT") or Path(shutil.which("moon")).resolve().parents[1]
    env.update(
        MOON_TOOLCHAIN_ROOT=str(toolchain), MOON_HOME=str(home), MOON_WORK="off",
        MOON_DEP_CACHE="off", MOON_BUILD_CACHE="off", MOON_REGISTRY_CACHE=str(home / "metadata"),
    )
    coordinate = f"{name}@{version}"

    def moon(*args, **options):
        return subprocess.run(["moon", *args], cwd=app, env=env, check=True, timeout=180, **options)

    try:
        if published:
            print("Source: official Mooncakes registry", flush=True)
            moon("update")
            moon("add", "--no-update", coordinate)
        else:
            print("Source: temporary loopback registry (unpublished archive)", flush=True)
            env.update(MOON_REGISTRY_API="1", NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
            with local_registry(home, name, version, payload):
                moon("add", coordinate)

        verify_install(app, moon, name, version, contents)
    finally:
        # Registry cache keys can exceed MAX_PATH during Python cleanup on Windows.
        if (home / "metadata").exists():
            moon("clean", "--registry-cache")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--published", action="store_true",
                        help="download the exact release from Mooncakes instead of the loopback registry")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="moonris-package-") as tmp:
        scratch = Path(tmp).resolve()
        if scratch.is_relative_to(ROOT):
            raise ValueError("choose a temporary directory outside the checkout")
        artifact = package(scratch, dict(os.environ, MOON_WORK="off"))
        consumer(scratch, *artifact, published=args.published)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.SubprocessError, ValueError) as err:
        raise SystemExit(f"Package verification failed: {err}") from err
