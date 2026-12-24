# MoonRIS

[简体中文](README.zh-CN.md) · [API](lib/README.md) · [CLI](cli/README.md) · [MoonCite](examples/mooncite/README.md) · [Tests](tools/README.md) · [Sources and licenses](THIRD_PARTY.md)

MoonRIS reads and writes RIS bibliography data in pure MoonBit. When a missing `ER` exposes two adjacent records, it keeps the damaged text separate and resumes at the next `TY`. Repeated authors, keywords, unknown tags and their order survive a structured round trip.

## Install from Mooncakes

In a MoonBit application outside this repository, install [MoonRIS 0.1.0](https://mooncakes.io/docs/tuozhekongqi/moonris@0.1.0). The package contains the standalone library. The CLI and MoonCite example live in this repository.

```sh
moon update
moon add tuozhekongqi/moonris@0.1.0
```

Import `"tuozhekongqi/moonris"` in [`moon.pkg`](examples/recovery/moon.pkg). See [the executable example](lib/README.md#install-and-run) for a complete program, or save the [recovery example](#recover-a-damaged-batch) as `main.mbt` and run `moon run .`.

## Run three file scenarios

Install Git, [MoonBit](https://www.moonbitlang.com/download/) and Python 3.10+. Python drives the checks. All parsing, file handling, conversion and rendering run in MoonBit.

```sh
git clone https://github.com/tuozhekongqi/MoonRIS.git
cd MoonRIS
python -X utf8 tools/demo.py
```

The script prints a fresh output directory. To choose its location, pass `--output <new-directory>`. Only the citation example needs MoonCite from Mooncakes. On a first run with a missing registry index, the script runs `moon update` and retries. See [fixture sources](fixtures/README.md) and [independent checks](tools/README.md).

| Scenario | What the script verifies |
|---|---|
| Batch import | Two bilingual records retain four authors, four keywords, two abstracts, an embedded blank line and a local tag. |
| Missing `ER` | Record 2 is isolated at lines 10–12 when the next `TY` appears on line 13. Records 1 and 3 pass strict re-import. |
| Journal bibliography | The example keeps the original source IDs, converts two articles to CSL-JSON and checks both rendered references, including [Tidy Data](https://www.jstatsoft.org/article/view/v059i10). A damaged entry and a valid book have different reports. |

## Run the commands directly

These commands run from the repository root. Relative file arguments are interpreted from the directory selected by `-C`. The file commands use the MoonBit `wasm` target. No Python is needed.

```sh
moon -C cli run . --target wasm -- inspect ../fixtures/import.ris
moon -C cli run . --target wasm -- check --strict ../fixtures/import.ris
moon -C cli run . --target wasm -- split ../fixtures/missing-er.ris recovered
```

The last command intentionally returns 1. It creates `cli/recovered/` containing normalized `valid.ris`, byte-exact `rejected.raw` and the indexed `report.json`. Supply a new directory each time. Use `check` without `--strict` for all diagnostics. Exit 0 means no rejection, 1 indicates a rejected span or skipped citation, and 2 indicates a command failure. See the [command reference](cli/README.md) for byte offsets, line numbers and warnings.

For the independent [MoonCite example](examples/mooncite/README.md), initialize the registry on a new installation, then run the example.

```sh
moon -C examples/mooncite update
moon -C examples/mooncite run . --target wasm -- ../../fixtures/journal.ris references
```

This mixed fixture also returns 1 and adds `items.json`, `bibliography.txt` and `conversion.json` under `examples/mooncite/references/`. Only JOUR records with a nonblank title are mapped. Author literals stay intact in JSON. Dates keep their supplied precision and every unsupported field has a location. A skipped publication can still be valid RIS.

## Test the core offline

The root workspace uses the local library. No registry account or third-party package is needed.

```sh
moon check --deny-warn
moon build --deny-warn
moon test --deny-warn
moon run examples/recovery
```

The [synthetic three-record batch](examples/recovery/main.mbt) has a missing terminator. The example prints a Chinese summary, normalized valid records and the quarantined original. Records 1 and 3 survive. The error for record 2 is detected at line 13 and its raw span covers lines 10–12.

## Recover a damaged batch

```moonbit
fn main {
  let input = "TY  - JOUR\nTI  - A\nTY  - BOOK\nTI  - B\nER  -"
  let doc = @moonris.recover(input)
  for rejected in doc.rejected {
    println(rejected.error.message())
    println(rejected.source.raw)
  }
  for record in doc.records {
    for title in record.values("TI") {
      println(title)
    }
  }
}
```

Use `parse` for strict first-error handling. Keep `doc.original()` to replay the entire input. Use `doc.normalize()` for complete, structurally valid documents. After inspecting any rejections, `write(doc.records)` explicitly exports only accepted records.

## Scope and verification

To check the published package against this checkout, run `python -X utf8 tools/verify_package.py --published`. It installs the exact version into an empty application, compares the installed files with the local archive, runs the [API test](tools/consumer_wbtest.mbt) and executes the [package example](lib/README.md#install-and-run). Omit `--published` to [test a local archive](tools/README.md#package-preflight).

To develop against a local checkout, add both modules to a [workspace](moon.work). From a directory containing your application module `app/`, run `moon work init /path/to/MoonRIS/lib app` with the actual path to the library. Keep the same [module import](examples/recovery/moon.mod).

The library works on an in-memory string. It recognizes column-one RIS headers and keeps source views for auditing. Boundary-like prose, vendor dialects and multiple missing markers can be ambiguous. See the [compatibility notes](lib/README.md) for the exact rules. File I/O, citation formatting and native Web of Science input are outside this library.

`moon fmt --check` checks formatting. `moon info` regenerates [the public interface](lib/pkg.generated.mbti). The [workflow](.github/workflows/core.yml) checks the core, CLI and citation workspaces. The optional [51-file comparison](tools/README.md) checks the real CLI alongside an independent library consumer. The public ASReview check compares 100 records and a separate list of 7,456 authors with rispy.

## License and references

[MIT](LICENSE). MoonRIS uses only the [MoonBit standard library](https://github.com/moonbitlang/core) (Apache-2.0). The implementation was written for this project. [Zotero's RIS translator](https://github.com/zotero/translators/blob/3ed79c547b036191edc0ae79a05c5d38f1a43c93/RIS.js) (AGPL-3.0-or-later) was consulted for tag and boundary behavior. Its code is not included. [rispy](https://github.com/MrTango/rispy) (MIT) supplies the external comparison parser. The [fixture report](tools/README.md) identifies the sources, revisions and licensing of test inputs.

[MoonCite 0.1.2](https://github.com/yujieMamba/mooncite/tree/83716d9c61e399eaea1f81c1402d8fc51eb7fed6) (Apache-2.0) is used only by the independent example. The [vendored schema and its MIT license](tools/schema/README.md) are used only for verification.
