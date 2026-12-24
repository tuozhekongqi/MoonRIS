# JOUR to CSL-JSON and MoonCite

[中文入口](../../README.zh-CN.md) · [Source fixture](../../fixtures/journal.ris) · [Mapping](convert.mbt) · [Rendering](main.mbt)

This independent example uses [MoonCite 0.1.2](https://github.com/yujieMamba/mooncite/tree/83716d9c61e399eaea1f81c1402d8fc51eb7fed6) (Apache-2.0). Its [workspace](moon.work) uses the local MoonRIS library and the CLI's shared file package. It calls both libraries directly. The library and the standalone CLI have no MoonCite dependency.

From this directory on a fresh MoonBit installation, run the following commands. The first run needs access to Mooncakes.

```sh
moon update
moon run . --target wasm -- ../../fixtures/journal.ris references
```

Here `references` must be a new directory. The example intentionally exits 1. Of four input spans, one is damaged and one is a structurally valid book. The two JOUR items keep IDs `ris-1` and `ris-3`. The first uses verified [journal metadata](https://www.jstatsoft.org/article/view/v059i10). The second is a synthetic test of literal names and a partial date.

```text
Wickham, Hadley. Tidy Data. Journal of Statistical Software, 2014, 59(10): 1-23. doi:10.18637/jss.v059.i10
示例实验室, 中文组; 陈. 观察 "ER" 与 Unicode 🚲. 示例期刊, 2024
```

## Conversion rules

| RIS | CSL-JSON | Handling |
|---|---|---|
| `TY  - JOUR` | `type: article-journal` | Other kinds are skipped. `id` uses the original one-based record number, including quarantined spans. |
| `TI`, `T1` | `title` | Required. A titleless JOUR is skipped. |
| `JO`, `JF`, `T2` | `container-title` | Missing journal produces a warning. |
| `AU`, `A1` | `author[].literal` | Keep every nonblank author in source order, without trying to infer family names. |
| `PY`, `Y1` | `issued.date-parts` | Validated numeric components, with no default month or day. |
| `VL`, `IS`, `DO` | `volume`, `issue`, `DOI` | Independent strings. DOI values are not looked up or validated. |
| `SP`, `EP` | `page` | Combine start and end, collapse equal pages, report a lone end or an already ranged start with an extra end. |

For scalar aliases, the leftmost listed tag wins, then its first nonblank value. An earlier lower-priority value cannot silently replace it. Extra values are reported with the selected tag and line. Blank values, unsupported fields and omitted dates keep their original locations in the report. Missing required data is attached to the record's `TY` line. The original RIS stays available for reviewing every decision.

Dates use four year digits and two digits for month or day. The example accepts `YYYY`, `YYYY/MM`, `YYYY/MM/DD`, empty trailing RIS slots such as `2024/05//` and `2024///`, and the corresponding complete or reduced ISO forms `YYYY-MM-DD` and `YYYY-MM`. Year-only and year-month dates produce `PartialDate` information. An invalid primary date, a day without a month or free text produces `InvalidDate` and no `issued`. A lower-priority date does not replace an invalid nonblank primary date. Calendar checks include Gregorian leap years.

## Files and process status

The three [split files](../../cli/README.md) and the following outputs are saved in one new directory.

- `items.json` contains the serialized CSL array. The example uses numeric parts such as `[[2024,5]]`. [MoonCite's date reader](https://github.com/yujieMamba/mooncite/blob/83716d9c61e399eaea1f81c1402d8fc51eb7fed6/item_json.mbt#L108-L136) treats nonnumeric parts as zero.
- `bibliography.txt` comes from `@mooncite.parse_items_json` and `Processor::render_bibliography`. Only the rendering copy trims author padding before punctuation. The embedded original style displays the year and preserves input order. It is a small demonstration style for journal references.
- `conversion.json` separates `skipped` records from `warning` and `info` notices. `counts` summarizes the conversion, `by_code` groups the reasons, and `notices` records each original record number, line, RIS tag, severity, code and explanation. Partial dates, unchanged duplicate values and fields outside the mapping are informational. Review conflicts and invalid dates first.

Exit 0 permits warnings and informational notices. Exit 1 means at least one structural rejection or skipped conversion. Review both `report.json` and `conversion.json`. A skipped book remains in `valid.ris`. With no converted items, `items.json` is `[]` and the bibliography is empty. Exit 2 means usage, input, rendering or output failure. No existing destination is overwritten.

See [the test guide](../../tools/README.md) for schema validation and comparisons with real exports. The [CSL-JSON schema](../../tools/schema/README.md) checks data shape. The additional tests verify date precision, author order and actual rendered text.
