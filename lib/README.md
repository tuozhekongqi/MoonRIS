# MoonRIS

Pure MoonBit RIS import, source-preserving recovery and normalized export. No external dependencies. Run `moon test` to check the library.

## Install and run

In a local checkout, run `moon run examples/recovery` from the repository root. To use a released version from Mooncakes, run the following in your application module, outside the checkout, once that version is available.

```sh
moon update
moon add tuozhekongqi/moonris@0.1.0
```

Use this `moon.pkg` for an executable and save the example below as `main.mbt`. Run `moon run .` to print one record with two authors.

```moonbit
import {
  "tuozhekongqi/moonris",
}

pkgtype(kind: "executable")
```

```moonbit
///|
fn main {
  let record = @moonris.Record("JOUR", [
    @moonris.Field("AU", "Lee, May"),
    @moonris.Field("AU", "王明"),
    @moonris.Field("TI", "Migration"),
  ])
  match @moonris.write([record]) {
    Ok(text) => println(text)
    Err(_) => println("Invalid record")
  }
}
```

## Reading

- `parse(String) -> Result[Document, Diagnostic]` stops at the first structural error. A successful document can contain warnings.
- `recover(String) -> Document` continues after errors. Check `doc.rejected` before using `doc.records`. A rejected span contains its first `error` and exact `source`. Both modes use the same scanner.
- `doc.diagnostics` lists warnings and errors in encounter order. Use `code` for branching, `is_error()` for severity and `message()` for an English reason. Record numbers and physical lines start at 1. Each quarantined span takes one source number, including stray text outside a record.
- `record.kind` is the TY value. `record.fields` preserves each occurrence, even for unknown tags. `record.values(tag)` returns a fresh array of exact, case-sensitive matches. `AU` and `A1` stay distinct.
- Parsed fields and records carry `source : Source?` with `record`, inclusive `start_line` and `end_line`, and `raw` including the last line ending if present. Source views keep the full input alive. Their indices count UTF-16 code units. Constructed fields and records have no source of their own.

For file input, import `moonbitlang/core/encoding/utf8` and call `@utf8.decode(bytes)`. Handle malformed bytes at the I/O boundary. Keep the default BOM behavior for exact replay. The library holds a complete document in memory.

## Boundaries and recovery

A tag starts in column one with an ASCII uppercase letter and a second uppercase letter or digit. The usual separator is two spaces, a hyphen and one space. A missing value separator raises a warning and keeps the first character. Extra spaces within values survive. Indented text, blank continuation lines and ordinary text containing ER stay inside the current field.

A single space before the hyphen can be established by TY or the first field. In a standard record, an ambiguous line such as `US - China` remains continuation text with an `AmbiguousLine` warning. Alternate horizontal padding needs a space after the hyphen or an empty value. Each new TY resets the dialect. An initial BOM is ignored for parsing. A BOM immediately before another TY is accepted with a warning. LF, CRLF, CR, mixed endings and a missing final newline are supported.

| Error | Detection and action in recovery |
|---|---|
| `MissingTY` | Nonblank material outside a record. Retain it until ER, the next TY or EOF. |
| `UnexpectedER` | Isolate a stray end marker. |
| `EmptyType` | A TY without a type starts a rejected span. |
| `MalformedField` | Text before the first field after TY damages the record. |
| `InvalidEnd` | A standard ER with a value is invalid. Keep the damaged text until an empty ER, new TY or EOF. |
| `MissingER` | Report the next TY line and reprocess it as the new start. At EOF report the last physical line. |

Warnings cover missing separator spaces, nonstandard headers, ambiguous continuations, empty records, unknown types and repeated TI, DO or PY. Unknown types are preserved. A column-one line indistinguishable from a real header follows the header grammar. Two adjacent missing markers can hide a record boundary. The parser never invents a split based on title or author content.

## Output contracts

- `doc.original()` returns the unchanged string, including the BOM, rejected spans and all whitespace. `doc.parts()` returns disjoint `Gap`, `Accepted` and `Quarantined` parts in source order. Concatenating their `raw()` views reconstructs the input. Editing a new record never edits the snapshot.
- `doc.normalize()` fails with `RejectedInput(count)` if any span was quarantined. To export only accepted records, explicitly use `write(doc.records)`.
- `write(records)` returns `Result[String, WriteError]`. It writes one TY, ordered fields and an empty ER per record. Output has no BOM, uses LF and ends each record with LF. A field constructor converts CRLF and CR to LF. Record kinds are trimmed during parsing. Structured input must provide a nonempty, already trimmed, single-line kind.
- `InvalidType(record)`, `InvalidTag(record, field)` and `AmbiguousContinuation(record, field, line)` use one-based positions within the supplied data. TY and ER are reserved. An unindented continuation that would introduce a new header in canonical output is rejected. Indent it explicitly if that matches the intended text.

MIT license. Uses the [MoonBit standard library](https://github.com/moonbitlang/core) (Apache-2.0). [Zotero RIS](https://github.com/zotero/translators/blob/3ed79c547b036191edc0ae79a05c5d38f1a43c93/RIS.js) (AGPL-3.0-or-later) was consulted for format behavior. [rispy](https://github.com/MrTango/rispy) (MIT) was used as an external test reference. Neither is bundled.
