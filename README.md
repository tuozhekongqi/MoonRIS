# MoonRIS

[简体中文](README.zh-CN.md) · [API and format rules](lib/README.md) · [Differential tests](tools/README.md)

MoonRIS reads and writes RIS bibliography data in pure MoonBit. When a missing `ER` exposes two adjacent records, it keeps the damaged text separate and resumes at the next `TY`. Repeated authors, keywords, unknown tags and their order survive a structured round trip.

## Run the example

Install [MoonBit](https://www.moonbitlang.com/download/) and run these commands at the repository root. The workspace uses the local library. No registry account or third-party package is needed.

```sh
moon check --deny-warn
moon build --deny-warn
moon test --deny-warn
moon run examples/recovery
```

The [synthetic three-record batch](examples/recovery/main.mbt) has a missing terminator. The example prints a Chinese summary, normalized valid records and the quarantined original. Records 1 and 3 survive. The error for record 2 is detected at line 13 and its raw span covers lines 10–12.

## Use the library locally

The module in `lib/` is versioned `0.1.0` for local use. It has not been published. For a separate application, make both modules members of a local [MoonBit workspace](https://docs.moonbitlang.com/en/stable/toolchain/moon/) as in [moon.work](moon.work). From a new directory containing an application module `app/`, run `moon work init /path/to/MoonRIS/lib app`. Add `"tuozhekongqi/moonris@0.1.0"` to the imports of the application's `moon.mod` and `"tuozhekongqi/moonris"` to the imports of `moon.pkg`. See [the example manifest](examples/recovery/moon.mod) and [package](examples/recovery/moon.pkg).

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

The library works on an in-memory string. It recognizes column-one RIS headers and keeps source views for auditing. Boundary-like prose, vendor dialects and multiple missing markers can be ambiguous. See the [compatibility notes](lib/README.md) for the exact rules. File I/O, citation formatting and native Web of Science input are outside this library.

`moon fmt --check` checks formatting. `moon info` regenerates [the public interface](lib/pkg.generated.mbti). The [workflow](.github/workflows/core.yml) checks, builds and tests the workspace. The optional [51-file comparison](tools/README.md) runs independently of offline tests.

## License and references

[MIT](LICENSE). MoonRIS uses only the [MoonBit standard library](https://github.com/moonbitlang/core) (Apache-2.0). The implementation was written for this project. [Zotero's RIS translator](https://github.com/zotero/translators/blob/3ed79c547b036191edc0ae79a05c5d38f1a43c93/RIS.js) (AGPL-3.0-or-later) was consulted for tag and boundary behavior. Its code is not included. [rispy](https://github.com/MrTango/rispy) (MIT) supplies the external comparison parser. The [fixture report](tools/README.md) identifies the sources, revisions and licensing of test inputs.
