"""Build local MoonBit executables and run them without a command shell."""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def build(module, *, frozen=True):
    command = ["moon", "run", ".", "--target", "wasm", "--build-only", "--deny-warn"]
    if frozen:
        command.append("--frozen")
    result = subprocess.run(command, cwd=ROOT / module, capture_output=True)
    if (not frozen and result.returncode and
            b"module was not found in the registry" in result.stderr):
        # A clean MoonBit installation may have no registry index yet.
        print("Refreshing the Mooncakes index for MoonCite...", file=sys.stderr)
        subprocess.run(["moon", "update"], cwd=ROOT / module, check=True)
        result = subprocess.run(command, cwd=ROOT / module, capture_output=True)
    if result.stderr:
        sys.stderr.write(result.stderr.decode("utf-8", "replace"))
    result.check_returncode()
    artifact, = json.loads(result.stdout)["artifacts_path"]
    return Path(artifact).resolve()


def invoke(artifact, *args, expected=0, cwd=None):
    result = subprocess.run(
        ["moonrun", artifact, "--", *args], capture_output=True, timeout=60, cwd=cwd,
    )
    if result.returncode != expected:
        raise RuntimeError(
            f"{args}: expected exit {expected}, got {result.returncode}\n"
            f"{result.stderr.decode('utf-8', 'replace')}\n"
            f"{result.stdout[:1000].decode('utf-8', 'replace')}"
        )
    return result
