# Differential test report

## Package preflight

Run `python -X utf8 tools/verify_package.py` from a Git checkout with MoonBit and Python 3.10+ on PATH. Stage any intentional edits to `lib/` first. The script builds a new ZIP with `moon package --list --frozen`, compares the contents with the Git index and runs the tests from the archive with workspace discovery off. It never publishes anything.

The library is a single package. [Its inclusion rules](../lib/.moonignore) keep the manifest, package, README, license, interface and top-level MoonBit sources including tests. Adding a subpackage requires reviewing both the filter and this check. Unexpected files, missing files, duplicate ZIP entries and byte differences fail the check.

The default installation check starts a temporary HTTP server on `127.0.0.1`. It serves only a test release descriptor and the newly built ZIP. A new application containing only `moon.mod` starts with its own empty `MOON_HOME` and `MOON_WORK=off`. The real `moon add` client downloads the exact version. The server shuts down before `moon tree --json` verifies one registry dependency, and the check compares the installed files with the archive. It then compiles the two code blocks from the [packaged README](../lib/README.md), runs [a consumer test](consumer_wbtest.mbt) and compares the program's output. No login or public release is needed.

The fixture follows the [Moon CLI registry tests](https://github.com/moonbitlang/moon/blob/6ec65eac16d1d7e00a66331468e48a5381119ce6/crates/moon/tests/registry_metadata.rs) for `MOON_REGISTRY_API=1`. It checks local installation independently of the checkout. The registry protocol may change with the toolchain. This check does not cover public visibility, the public index or permissions.

After publication, check out the released commit and run `python -X utf8 tools/verify_package.py --published`. This uses the default Mooncakes registry and a fresh index, with no loopback fallback. It must fail if the exact release is missing. Compare the files inside the ZIP and the installed directory even when separate builds use different ZIP metadata.

## File and citation checks

From the repository root, with MoonBit and Python 3.10+ on PATH, run the following commands. The citation example resolves MoonCite from Mooncakes on first use. The CLI and its tests need only the local modules and the MoonBit toolchain.

```sh
python -X utf8 tools/test_cli.py
python -X utf8 tools/test_cite.py
python -X utf8 tools/demo.py
```

For Draft 7 validation and an independent comparison against real exports, install [uv](https://docs.astral.sh/uv/) and curl. These two commands isolate test dependencies from the application.

```sh
uv run --no-project --with jsonschema==4.25.1 python -X utf8 tools/demo.py --schema
uv run --no-project --with rispy==0.10.0 --with jsonschema==4.25.1 python -X utf8 tools/public_demo.py
```

The [pinned schema](schema/README.md) and [jsonschema 4.25.1](https://pypi.org/project/jsonschema/4.25.1/) are MIT-licensed test assets and tooling. The second command fetches two [ASReview](https://github.com/asreview/asreview/tree/18ccb07f8e4e437345d5837eba80cefe21d7fed0) exports into a temporary directory and verifies their SHA-256 values. To rerun with local copies, append `--cache <directory>` with both original filenames. No abstracts are committed.

On 2026-12-27 the Windows wasm run produced the following results.

- [`_baseline.ris`](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/tests/demo_data/_baseline.ris) contained 100 JOUR records. Types, titles, 648 authors, 390 keywords, years, DOIs and journal names matched rispy 0.10.0 in order. All tag/value pairs survived normalized export. All 98 abstracts matched the source lines. For records 11, 18, 59, 64, 81, 91, 95 and 96, rispy folded continuation whitespace. MoonRIS kept the line breaks and indentation.
- All 100 CSL items passed the schema check. Each entire line matched the text reconstructed independently from rispy, including literal author punctuation, title, journal, year, available volume, issue, pages and the DOI link. The report lists 93 compatible date refinements, seven year-only dates, 12 identical first and last pages and 1,710 fields outside this example's mapping. No record was skipped.
- [`ris_many_authors.ris`](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/asreview/webapp/tests/data/ris_many_authors.ris) preserved the complete 7,456-value AU sequence through CLI inspection, CSL-JSON validation and rendering.
- The separate offline CLI test wrote and read back a UTF-8 title larger than 1 MiB and an abstract with 4,096 continuations.

## Review demo and browser checks

Run these commands from the repository root with Node 22+ and Python 3.10+. The browser build itself needs only Python and the MoonBit toolchain. See [the review guide](../examples/review/README.md) for the actual UI and repair limits.

```sh
moon -C examples/review fmt --check
moon -C examples/review test --target wasm --release --deny-warn --frozen
moon -C examples/review test --target js --release --deny-warn --frozen
python -X utf8 tools/test_review.py
python -X utf8 tools/build_review.py
python -X utf8 tools/test_review_web.py
```

The [MoonBit tests](../examples/review/repair_test.mbt) cover confirmation and undo with and without a BOM, LF/CRLF/CR, and a present or absent final terminator. They also exercise duplicate titles, uncertain boundaries, unrelated warnings, stale input and repeated confirmation. [File tests](test_review.py) restrict confirmation to the built-in demonstration. [Node](check_review.mjs) compares spans, diagnostics, advisories, the target report and the actual RIS/CSV bytes against the wasm CLI. The 32 default inputs include wrapped fields, four renamed controls and a title over 1 MiB.

Add a directory with `--extra DIR`. Names of external files never designate a built-in demo. Optional `--expect FILE` accepts a JSON object such as `{"copy.ris":{"codes":["EarlyEnd"]}}` to check specific advisories in addition to the universal comparisons.

For an optional UI test, install the [Playwright Core](https://www.npmjs.com/package/playwright-core/v/1.62.1) test driver outside this checkout. The following Bash commands use an installed Chrome. Set `BROWSER_CHANNEL=msedge` for Edge. On Windows, set `NODE_PATH` to the temporary installation's `node_modules` directory in PowerShell.

```sh
DEPS=$(mktemp -d)
npm install --prefix "$DEPS" --no-save --ignore-scripts playwright-core@1.62.1
NODE_PATH="$DEPS/node_modules" node tools/test_review_browser.cjs
```

The [browser test](test_review_browser.cjs) opens the local HTML over `file:`, inspects the license panel, changes samples, confirms and undoes a repair, and verifies actual downloads. It checks ASReview preflight, jumps to source, cancellation, markup as text, encoding and size limits, large fields, five-digit record numbers, pagination, storage and external HTTP requests at 1440, 861, 390 and 320 CSS pixels. Chrome and Edge ran these checks on Windows. Set `REVIEW_HTML` to test a downloaded release instead.

## Full corpus

For the complete checks use MoonBit, Node 22+, curl (7.71+), Python and uv. The first command builds a temporary consumer, exercises the file CLI, compares two readers and checks each citation line. The second adds the pinned files to the adapter tests.

```sh
uv run --no-project --with rispy==0.10.0 --with jsonschema==4.25.1 python -X utf8 tools/corpus.py --cli --peer --cite --gb --save-cache ../moonris-fixtures
uv run --no-project --with rispy==0.10.0 python -X utf8 tools/test_review_web.py --corpus --cache ../moonris-fixtures
```

The [manifest](corpus.sha256) pins the 51 files from the repository revisions below. If the raw download fails after retries, the reader requests the same path and commit through the [GitHub Contents API](https://docs.github.com/en/rest/repos/contents#get-repository-content). A SHA-256 mismatch stops the run before decoding. The test preserves the initial BOM and embeds the source strings with `moon tool embed` in a temporary workspace.

For cached runs, use `--cache DIR` with the 51 original basenames, plus `--peer-archive FILE` with `--peer` for a local copy of the matching Mooncakes ZIP. Missing or changed cached samples fail locally. [Reader tests](test_corpus.py) exercise both download paths and the read-only cache. MoonCite must also be available to run `--cite`. No upstream abstracts or comparison library source are committed.

| Check | Reproduced on 2026-12-27 |
|---|---|
| Library only, no flags | 51 sources, 390 accepted records, 33 quarantined spans, 8 known differences from rispy. |
| `--cli` | 1,106,678 input bytes, 23,849 quarantined bytes. Match original record numbers to the accepted order after export. Verify type and 15,404 ordered tag/value pairs, strict reimport, rispy counts, exact rejection ranges and idempotence. |
| `--peer` (includes `--cli`) | rispy 0.10.0 read 394 records from raw data. layooo-lyers/ris 0.2.0 read 412. Both matched every accepted file count after splitting, a total of 390. |
| `--cite` | 273 JOUR records, 6 missing titles, 267 complete references. The 117 other valid publications were skipped. All 267 items passed the CSL schema. Every line matched the separate Python reconstruction, including sentence boundaries and DOI prefixes. |
| `--gb` | Pass the 32 nonempty CSL batches to [gb7714-mbt 0.5.0](gb7714.py) in its 2015 and 2025 modes. Each mode prints 267 references. In the 2015 merged control, `--id-prefix` reduces duplicate-key diagnostics from 167 to 0, retaining 108 duplicate-DOI diagnostics. |
| `test_review_web.py --corpus` | 83 cases including the 51 files. Each of 10 real JabRef fragments lacking ER was isolated and followed by a fresh standard record. All 10 were withheld from recommendation. |

Use a new directory for `--save-cache`. Later runs can replace that option with `--cache` and supply `--gb-archive FILE` for a local copy of the pinned source ZIP. Of 267 journal items, 193 now retain a full calendar date. The separate [100-record check](public_demo.py) compares 93 of these dates with rispy.

[Boundary tests](check_boundaries.mjs) inject four independent faults into each of 390 records, covering 1,560 cases. All preserve the two neighbors and isolate exactly the damaged bytes. Of 390 missing ends the demo offered 265 repairs, each identical to the known input after repair. With a second damaged boundary (`TY -JOUR`), all 389 merged records receive a warning. Another 10,000 inputs with seed 20261227 check byte partitions, diagnostic counts and normalization stability.

The [screening fixture](../fixtures/screening.ris) is checked with the [rispy call used by ASReview](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/asreview/data/ris.py#L109-L122) and a [second MoonBit consumer](peer/main.mbt). Both readers associate A and C with their own IDs and ordered notes. The incomplete B and its unread label go only to quarantine. On [ambiguous.ris](../fixtures/ambiguous.ris), rispy and MoonRIS read one record. The second reader interprets the single-space `ER - prose` continuation as an end marker and splits off the author. The review example flags the source line without changing it.

The [workflow](../.github/workflows/core.yml) runs the core, CLI, review and citation jobs on ordinary branch pushes. A push to `master` whose final commit message starts with `release:` also runs the corpus, browser and Windows/macOS jobs in the same workflow. Manual dispatch still runs all five jobs. Publish `tools-v*` tags only on the verified commit. Those tags do not trigger a duplicate run.

## ASReview LAB

Use the cache from the full corpus run. [The integration test](test_asreview.py) uses the in-process LAB project creation route in a disposable directory and reads back the actual SQLite records in dataset order. LAB needs rispy 0.9.0, separate from the comparison environment.

```sh
uv run --no-project --python 3.12 --with asreview==3.3 --with rispy==0.9.0 --with pandas==2.3.3 --with numpy==2.5.5 --with SQLAlchemy==2.1.10 python -X utf8 tools/test_asreview.py --cache ../moonris-fixtures
```

Repeat with `pandas==3.1.2` for the second supported test environment. Omit `--cache` to fetch the verified files. No LAB service or credentials are needed.

| Input | Database check |
|---|---|
| [Wrapped fields](../fixtures/asreview-wrap.ris) | LAB keeps the title, abstract and year, one DOI, two authors and two keywords in both formats. Local fields use one physical line because [LAB skips unknown tags](https://github.com/asreview/asreview/blob/v3.3/asreview/data/ris.py#L108-L119) while [rispy keeps the previous tag active](https://github.com/MrTango/rispy/blob/v0.9.0/rispy/parser.py#L179-L205). |
| 46 nonempty original splits | 36 projects created, 10 year-related failures. Five additional inputs had no accepted records. |
| Merge of the 36 successes | Of 377 records, 34 lose titles and 26 lose abstracts due to [file-wide column selection](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/asreview/data/base.py#L184-L196). The same 39 affected records are flagged in `column_risks`. The targeted RIS restores all 297 supplied titles and 249 abstracts. |
| 46 RIS copies and one combined import | 390 records, 310 titles, 253 abstracts, 249 DOI values, 270 years, 9,034 ordered authors and 1,369 keywords. One undecidable `10 15` year stays blank. Text comparisons fold whitespace. |
| 45 CSV copies and one combined import | 389 records and 239 first URLs. The 7,456-author record exceeds the default CSV field limit and remains available in RIS. |
| Screened A/C and repaired A/B/C | A=1, B=unread, C=0. With pandas 3.1.2 the all-labelled A/C RIS control triggers an upstream `included` error. Its CSV and both A/B/C files import correctly. |

## Pinned sources and known differences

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

The [comparison script](corpus.py) checks these eight differences by path and category. A new difference, a missing expected difference or a count gap other than one in the documented direction fails the run. Review the source record and update the expectation and this report together when intentionally changing parser behavior or upstream revisions.

**33 spans across 12 files** comprise 19 missing starts, 10 missing ends, three valued ends and one empty type. The first group includes numbering, preambles and `example_wos.ris` (Web of Science content). A span counts a retained stretch of source, not necessarily a publication. JabRef and ASReview supplied fixtures only. Their applications were not run.
