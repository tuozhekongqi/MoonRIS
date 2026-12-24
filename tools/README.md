# Differential test report

Run from the repository root with MoonBit, curl (7.71+), Python and uv available.

```sh
uv run --no-project --with rispy==0.10.0 python -X utf8 tools/corpus.py
```

The optional test needs network access. It checks each file against its pinned Git blob, decodes UTF-8 without dropping the initial BOM and runs a separate MoonBit consumer using `moon work`. The runner creates the input module with `moon tool embed` in a temporary directory. Only comparison results are printed. No upstream records or abstracts are distributed with MoonRIS.

## 2026-12-24 snapshot

Windows x64, MoonBit compiler `v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`, wasm-gc, Python 3.14, [rispy 0.10.0](https://pypi.org/project/rispy/0.10.0/). The first column links to the exact source revisions. License links describe repository code. Third-party abstracts and records may carry separate rights.

| Source | Code license | Files | rispy records | MoonRIS accepted | Quarantined spans |
|---|---|---:|---:|---:|---:|
| [rispy](https://github.com/MrTango/rispy/tree/b7aae3b2069ced3fb75287711300f2edf0bcac21) | [MIT](https://github.com/MrTango/rispy/blob/b7aae3b2069ced3fb75287711300f2edf0bcac21/LICENSE) | 15 | 23 | 23 | 10 |
| [JabRef](https://github.com/JabRef/jabref/tree/6ddcfc749d8b54c2b6d069c713bdeb007554ead3) | [MIT](https://github.com/JabRef/jabref/blob/6ddcfc749d8b54c2b6d069c713bdeb007554ead3/LICENSE) | 19 | 18 | 16 | 14 |
| [ASReview](https://github.com/asreview/asreview/tree/18ccb07f8e4e437345d5837eba80cefe21d7fed0) | [Apache-2.0](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/LICENSE) | 17 | 353 | 351 | 9 |
| Total | | 51 | 394 | 390 | 33 |

All 51 inputs passed the following checks.

- The original string and the concatenation of all source parts both matched the decoded input.
- Strict mode agreed with recovery on success or the first structural error.
- Writing and strictly re-reading accepted records preserved each kind and every ordered tag/value pair. A second normalization was identical. Whole-document normalization refused inputs with quarantined spans.

The rispy comparison uses its default parser, strips one initial BOM and enables universal newlines. It compares record counts, type, AU values and TI values. The 100 records in `_baseline.ris` and the 7,456 author values in `ris_many_authors.ris` matched, including author order.

**43 files matched on the compared fields.** Four JabRef fixtures differ only in author whitespace (Test8_date, TestDate1.1, TestDate1.2 and TestWithEmptyER). MoonRIS consumes one value separator and retains additional spaces.

**Four files differ in count.** JabRef's `RisImporterTest1.ris` has multiple starts and a valued ER. `RisImporterTestDoiAndJournalTitle.ris` also has a valued ER. ASReview's `baseline_reference_types.ris` includes an empty type and `baseline_tag_and_field_definitions.ris` includes a valued ER. MoonRIS quarantines these fragments. rispy emits one additional record per file.

**33 spans across 12 files** comprise 19 missing starts, 10 missing ends, three valued ends and one empty type. The first group includes numbering, preambles and `example_wos.ris` (Web of Science content). A span counts a retained stretch of source, not necessarily a publication. JabRef and ASReview supplied fixtures only. Their applications were not run.
