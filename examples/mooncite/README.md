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
Wickham, Hadley. Tidy Data. Journal of Statistical Software, 2014, 59(10): 1-23. https://doi.org/10.18637/jss.v059.i10
示例实验室, 中文组; 陈. 观察 "ER" 与 Unicode 🚲. 示例期刊, 2024
```

## Combine batches

Run `moon run . --target wasm -- --id-prefix lab01 ../../fixtures/journal.ris lab01-output` from this directory. The keys are `lab01-ris-1` and `lab01-ris-3`. Choose a distinct stable prefix for each input file. It must contain 1–64 ASCII letters, digits, underscores, dots or hyphens and start with a letter or digit. Without this flag the original `ris-N` keys are unchanged. Empty arrays can be skipped when calling another formatter. [The second-consumer test](../../tools/gb7714.py) runs both GB/T 7714 editions and checks for key collisions. Multiple records with the same DOI are retained.

## Conversion rules

| RIS | CSL-JSON | Handling |
|---|---|---|
| `TY  - JOUR` | `type: article-journal` | Other kinds are skipped. `id` uses the original one-based record number, including quarantined spans. |
| `TI`, `T1` | `title` | Required. A titleless JOUR is skipped. |
| `JO`, `JF`, `T2` | `container-title` | Missing journal produces a warning. A longer `JF` becomes the full title when corroborated by an identical `T2` or when `JA` or `J2` confirms the shorter `JO`. |
| `JA`, `J2` | `container-title-short` | Store a supplied abbreviation or the corroborated shorter `JO`. |
| `AU`, `A1` | `author[].literal` | Keep every nonblank author in source order, without trying to infer family names. |
| `PY`, `Y1`, `DA` | `issued.date-parts` | Select the highest-priority nonblank date. Use greater precision only if every supplied date is valid and consistent. |
| `VL`, `IS`, `DO` | `volume`, `issue`, `DOI` | Separate strings. Only the display copy recognizes common DOI spellings. |
| `SP`, `EP` | `page` | Combine start and end, collapse equal pages, report a lone end or an already ranged start with an extra end. |

Blank means empty after Unicode whitespace trimming, including tabs, nonbreaking spaces and ideographic spaces. A blank `TI` can fall back to a populated `T1`. Blank author fields are omitted. For scalar aliases, the leftmost listed tag wins, then its first nonblank value. An earlier lower-priority value cannot silently replace it. Extra values are reported with the selected tag and line. Blank values, unsupported fields and omitted dates keep their original locations in the report. Missing required data is attached to the record's `TY` line. The original RIS stays available for reviewing every decision.

Dates use four year digits and two digits for month or day. The example accepts `YYYY`, `YYYY/MM`, `YYYY/MM/DD`, empty trailing RIS slots such as `2024/05//` and `2024///`, and the corresponding complete or reduced ISO forms `YYYY-MM-DD` and `YYYY-MM`. Year-only and year-month dates produce `PartialDate` information. An invalid primary date, a day without a month or free text produces `InvalidDate` and no `issued`. A lower-priority date does not replace an invalid nonblank primary date. Calendar checks include Gregorian leap years.

For example, `PY  - 2013`, `Y1  - 2013/07/22` and `DA  - 2013/07/28` retain just 2013. The conflicting lines appear in the report. With two matching days instead, the full date is retained. Page handling also uses the final decision for each notice. A lone `EP` or any `EP` after `SP  - 1-5` is omitted and reported individually. Two prefixed page values `S-1` and `S-9` give `S-1-S-9`.

## Reference text

Two small, original MoonCite layouts render the author list and the journal, year, volume, issue and pages. Each is initialized once per batch. The example joins these sections with the title and DOI in record order. Existing sentence endings (including `。`, `！`, `？` and `…`) need only a space. Internal punctuation such as `A..B` stays intact. A physical continuation in the title produces a space in the reference, while `items.json` retains the line break.

The [Crossref display format](https://www.crossref.org/display-guidelines/) is `https://doi.org/…`. For example, `doi:10.1000/182`, `http://dx.doi.org/10.1000/182` and `10.1000/182` render as the same link. Recognition accepts a `10.` prefix, 4–9 digits, a slash and a nonblank suffix without whitespace or ASCII controls. The suffix case and punctuation are preserved. This offline heuristic does not check DOI registration. A different spelling stays as supplied with an `UnrecognizedDOI` warning. The CSL field keeps the selected spelling.

For a bare DOI, the [DOI Foundation encoding rules](https://www.doi.org/the-identifier/resources/factsheets/doi-resolution-documentation/) apply to the display path. A literal `#` becomes `%23` and a literal `%23` becomes `%2523`. A recognized resolver URL is stripped of its query and fragment and its path is decoded once before quoting. Invalid escapes are reported. The [Crossref legacy DOI example](https://www.crossref.org/documentation/member-setup/constructing-your-dois/suffixes-containing-special-characters/) is covered by an [offline path round trip](../../tools/test_cite.py).

For `PY  - 2023/02/29` plus `Y1  - 2024/02/29/`, both notices explain why `issued` was omitted. A valid lower-priority date never silently repairs an invalid higher-priority date.

## Files and process status

The three [split files](../../cli/README.md) and the following outputs are saved in one new directory.

- `items.json` contains the serialized CSL array. The example uses numeric parts such as `[[2024,5]]`. [MoonCite's date reader](https://github.com/yujieMamba/mooncite/blob/83716d9c61e399eaea1f81c1402d8fc51eb7fed6/item_json.mbt#L108-L136) treats nonnumeric parts as zero.
- `bibliography.txt` comes from `@mooncite.parse_items_json` and `Processor::render_bibliography`. Only the rendering copy trims author padding before punctuation. The journal layout displays the year. Each converted item produces one line. It is a small demonstration style for journal references.
- `conversion.json` separates `skipped` records from `warning` and `info` notices. `counts` summarizes the conversion, `by_code` groups the reasons, and `notices` records each original record number, line, RIS tag, severity, code and explanation. Partial dates, unchanged duplicate values and fields outside the mapping are informational. Review conflicts and invalid dates first.

Exit 0 permits warnings and informational notices. Exit 1 means at least one structural rejection or skipped conversion. Review both `report.json` and `conversion.json`. A skipped book remains in `valid.ris`. With no converted items, `items.json` is `[]` and the bibliography is empty. Exit 2 means usage, input, rendering or output failure. No existing destination is overwritten.

See [the test guide](../../tools/README.md) for schema validation and comparisons with real exports. The [CSL-JSON schema](../../tools/schema/README.md) checks data shape. The additional tests verify date precision, author order and actual rendered text.
