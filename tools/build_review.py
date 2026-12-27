"""Build the self-contained MoonRIS review page using only MoonBit and Python."""
import base64
import html
import json
import os
import re
import subprocess
import sys
from pathlib import Path

from commands import ROOT

WORKSPACE = ROOT / "examples/review"
UI = WORKSPACE / "ui"
OUTPUT = WORKSPACE / "_build/MoonRIS.html"


def revision():
    """Include a checkout identifier without requiring Git in a source ZIP."""
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT, stderr=subprocess.DEVNULL)

    try:
        if git("rev-parse", "--show-prefix").strip():
            return ""
        head = git("rev-parse", "--verify", "HEAD").strip().decode("ascii")
        dirty = git("status", "--porcelain", "--", "examples/review", "lib", "cli", "fixtures",
                    "tools/build_review.py", "LICENSE")
        return head + (" (modified)" if dirty else "")
    except (OSError, subprocess.CalledProcessError):
        return ""


def build_engine():
    result = subprocess.run(
        ["moon", "build", "web", "--target", "js", "--release", "--frozen", "--deny-warn",
         "--output-json"], cwd=WORKSPACE, capture_output=True,
    )
    if result.returncode:
        sys.stderr.write((result.stderr + result.stdout).decode("utf-8", "replace"))
        result.check_returncode()
    messages = (json.loads(line) for line in result.stdout.splitlines() if line)
    engine, = (Path(msg["path"]) for msg in messages if msg.get("$message_type") == "artifact"
               and msg["package"] == "examples/moonris_review/web")
    return engine


def core_licenses():
    """Ship the notices belonging to the toolchain that produced this page."""
    versions = json.loads(subprocess.check_output(["moon", "version", "--all", "--json"], cwd=WORKSPACE))
    binary, = (Path(item["path"]) for item in versions["items"] if item["name"] == "moonc")
    # The JSON path can start with "~" for the default user installation.
    roots = [binary.expanduser().resolve().parents[1]]
    roots.extend(Path(os.environ[key]) for key in ("MOON_TOOLCHAIN_ROOT", "MOON_HOME") if os.getenv(key))
    for home in roots:
        core = home / "lib/core"
        if (core / "LICENSE").is_file() and (core / "NOTICE").is_file():
            return "\n".join((core / name).read_text(encoding="utf-8") for name in ("LICENSE", "NOTICE"))
    raise FileNotFoundError("Can't find the MoonBit toolchain's lib/core/LICENSE and NOTICE")


def build():
    def text(path):
        return (UI / path).read_text(encoding="utf-8")

    def encoded(path):
        return base64.b64encode(path.read_bytes()).decode("ascii")

    def icon(match):
        name = match[1]
        if f'id="icon-{name}"' not in sprite:
            raise ValueError("Unknown icon " + name)
        return ('<span class="icon" aria-hidden="true"><svg viewBox="0 0 24 24">'
                f'<use href="#icon-{name}"></use></svg></span>')

    page = text("index.html")
    sprite = text("assets/Reicon.svg")
    page = re.sub(r"\{\{([A-Z][a-z][A-Za-z]+)\}\}", icon, page)
    names = re.findall(r'<option value="([a-z-]+\.ris)">', page)
    samples = {name: encoded(ROOT / "fixtures" / name) for name in names}
    # Let the optional module worker import the very same local data URL.
    engine = build_engine().read_bytes() + b"\nexport const sourceURL = import.meta.url;\n"
    commit = revision()
    origin = f"MoonRIS\nSource commit {commit}\n\n" if commit else "MoonRIS\n"
    licenses = "\n\n".join([origin + (ROOT / "LICENSE").read_text(encoding="utf-8"),
                            "Geist\n" + text("assets/Geist-LICENSE.txt"),
                            "Reicon\n" + text("assets/Reicon-LICENSE.txt"),
                            "MoonBit Core\n" + core_licenses()])
    for key, value in {
        "ICONS": sprite, "STYLE": text("review.css"),
        "FONT": encoded(UI / "assets/Geist-Variable.woff2"), "ENGINE": base64.b64encode(engine).decode("ascii"),
        "SAMPLES": json.dumps(samples), "READER": text("reader.mjs"),
        "APP": "\n".join(text(f) for f in ("background.js", "target.js", "app.js")),
        "LICENSES": html.escape(licenses),
    }.items():
        placeholder = "{{" + key + "}}"
        if page.count(placeholder) != 1:
            raise ValueError("Missing or duplicate placeholder " + key)
        page = page.replace(placeholder, value)
    if "{{" in page or page.count("</script>") != 1 or not samples:
        raise ValueError("Incomplete review page")
    OUTPUT.write_bytes(page.encode("utf-8"))
    return OUTPUT


if __name__ == "__main__":
    print(build())
