"""Build local MoonBit executables and run them without a command shell."""
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def build(module, *, frozen=True):
    command = ["moon", "run", ".", "--target", "wasm", "--build-only", "--deny-warn"]
    if frozen:
        command.append("--frozen")
    result = subprocess.run(
        command,
        cwd=ROOT / module, stdout=subprocess.PIPE, check=True,
    )
    artifact, = json.loads(result.stdout)["artifacts_path"]
    return Path(artifact).resolve()


def invoke(artifact, *args, expected=0):
    result = subprocess.run(
        ["moonrun", artifact, "--", *args], capture_output=True, timeout=60,
    )
    if result.returncode != expected:
        raise RuntimeError(
            f"{args}: expected exit {expected}, got {result.returncode}\n"
            f"{result.stderr.decode('utf-8', 'replace')}\n"
            f"{result.stdout[:1000].decode('utf-8', 'replace')}"
        )
    return result
