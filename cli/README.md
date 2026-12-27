# MoonRIS file commands

[中文入口](../README.zh-CN.md) · [Library rules](../lib/README.md) · [File tests](../tools/test_cli.py)

The executable uses MoonBit's `core/async/fs` and `core/encoding/utf8` on the **wasm** target. Run it with the MoonBit toolchain, which includes `moonrun`. The local [workspace](moon.work) contains the CLI and library. It does not resolve MoonCite. Inputs are read into memory.

From this directory, run each command separately.

```sh
moon run . --target wasm -- inspect ../fixtures/import.ris
moon run . --target wasm -- check ../fixtures/missing-er.ris
moon run . --target wasm -- check --strict ../fixtures/missing-er.ris
moon run . --target wasm -- split ../fixtures/missing-er.ris recovered
```

Use an existing parent and a **new** output directory for each run. Quote paths that contain spaces. Relative arguments are resolved from this directory, including when started via `moon -C cli` from the repository root. The last three examples intentionally return 1. For the mixed file, the first summary line is `有效文献 2 条，隔离 1 段`. A strict check stops at the first structural error and allows warnings.

For a large batch, use `moon run . --target wasm --release -- split input.ris output`. The parser retains the source and document in memory. Normalized output is written in groups of complete records and rejected bytes are buffered directly into the staging file. A single oversized record stays intact. For downstream column checks, use the separate [ASReview preflight](../examples/review/README.md).

| Command | Standard output | Effect |
|---|---|---|
| `inspect FILE` | JSON containing input byte count, counts, ordered accepted records, fields, line ranges and diagnostics | No file writes |
| `check FILE` | Recovery summary and all warnings and errors | No file writes |
| `check --strict FILE` | First structural error, or summary with warnings on success | Uses `parse`, stops at the first error |
| `split FILE DIR` | Recovery summary and destination | Saves the files below together |

Exit 0 means no span was quarantined. Warnings can still be present. Exit 1 indicates a structural error. For `split` the requested output has been written. Exit 2 reports usage, invalid UTF-8, normalization or I/O errors on stderr. Invalid bytes are never replaced with U+FFFD. The input is never rewritten. Use `--help` to display the command syntax.

For an optional export compatibility check, use the [review example](../examples/review/README.md). It flags an unindented `ER - prose` continuation with its original record number, field and line. This advisory lives in the example, so `check`, `inspect` and `split` retain the parser's own diagnostics.

## Inspect a split

- `valid.ris` contains normalized accepted records in input order. It uses LF, no BOM and a final newline for nonempty output. All field occurrences, including unknown tags, remain in order. Re-parsing this new file assigns new, consecutive record numbers.
- `rejected.raw` concatenates exact input byte slices in source order without adding separators. It can be empty. Treat it as binary and use the report to find individual spans.
- `report.json` contains `input_bytes`, `counts`, `spans` and `diagnostics`. A non-record preamble or footer can be one rejected span. The total counts accepted records plus rejected spans. Warnings do not increase that total.

`spans` partition the entire input. All entries have `status` (`valid`, `rejected` or `gap`), `input_offset` and `byte_length`. Non-gap entries add `record`, `start_line` and `end_line`. Rejections also have `rejected_offset` into `rejected.raw`. Offsets are **zero-based UTF-8 bytes**. Records and physical lines are **one-based** with inclusive endpoints. A gap includes text such as the initial BOM or whitespace outside records. Preserve the input file when original spacing, gaps or valid-record byte fidelity matter.

Diagnostics identify `record`, detection `line`, `severity`, `code` and `message`. For the supplied example, record 2 occupies lines 10–12. The next `TY` reveals the missing `ER` at line 13. Read its exact bytes from a Python session in this directory.

```python
import json
from pathlib import Path

folder = Path("recovered")
report = json.loads((folder / "report.json").read_bytes())
span, = [s for s in report["spans"] if s["status"] == "rejected"]
start = span["rejected_offset"]
raw = (folder / "rejected.raw").read_bytes()
print(raw[start:start + span["byte_length"]].decode("utf-8"))
```

MoonRIS creates a private sibling staging directory, creates each file exclusively, then renames the directory with replacement disabled. A handled failure cleans up the files created in that attempt. A forced process termination or a filesystem error during cleanup can leave a sibling ending in `.tmp`. Protect the original input and inspect any leftover directory before removing it.
