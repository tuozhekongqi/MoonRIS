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

On 2026-12-24 the Windows wasm run produced the following results.

- [`_baseline.ris`](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/tests/demo_data/_baseline.ris) contained 100 JOUR records. Types, titles, 648 authors, 390 keywords, years, DOIs and journal names matched rispy 0.10.0 in order. All tag/value pairs survived normalized export. All 98 abstracts matched the source lines. For records 11, 18, 59, 64, 81, 91, 95 and 96, rispy folded continuation whitespace. MoonRIS kept the line breaks and indentation.
- All 100 CSL items passed the schema check. Each rendered line included the corresponding authors, title, journal, year and DOI. The conversion report logged 100 year-precision dates and 1,803 fields outside this example's mapping. No record was skipped.
- [`ris_many_authors.ris`](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/asreview/webapp/tests/data/ris_many_authors.ris) preserved the complete 7,456-value AU sequence through CLI inspection, CSL-JSON validation and rendering.
- The separate offline CLI test wrote and read back a UTF-8 title larger than 1 MiB and an abstract with 4,096 continuations.

## Full corpus

Run from the repository root with MoonBit, curl (7.71+), Python and uv available.

```sh
uv run --no-project --with rispy==0.10.0 python -X utf8 tools/corpus.py --cli
```

The optional test needs network access. It checks each file against its pinned Git blob, decodes UTF-8 without dropping the initial BOM and runs a separate MoonBit consumer using `moon work`. The runner creates the input module with `moon tool embed` in a temporary directory. Only comparison results are printed. No upstream records or abstracts are distributed with MoonRIS.

With `--cli`, the runner also checks the built CLI against that consumer. It compares exit codes, record counts, diagnostics and saved titles and authors, verifies every input and rejection byte range, strictly checks the exported RIS and splits it again to test idempotence. The 51-file run covered 1,106,678 input bytes and 23,849 quarantined bytes across 12 files. Omit the flag to run the library comparison alone. The manual GitHub Actions workflow runs the public checks separately from ordinary pull request tests.

### 2026-12-24 snapshot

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
