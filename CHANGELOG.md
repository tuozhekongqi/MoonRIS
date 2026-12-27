# Changelog

## [Tools 0.2.1](https://github.com/tuozhekongqi/MoonRIS/releases/tag/tools-v0.2.1) — 2026-12-27

- Fixed [ASReview export](examples/review/README.md) so an unknown tag's continuation cannot change the preceding title, abstract or year. Wrapped authors and keywords stay in order as individual items.
- Both LAB formats use the first nonblank DOI, discard identical duplicates, and withhold both copies on conflicting values. The original split remains available.
- Added the [wrapped fields sample](fixtures/asreview-wrap.ris) to the offline page and the LAB database checks. The two executable application directories now participate in GitHub language statistics.
- The Mooncakes library remains at `0.1.0` with its parser and public API unchanged.

## [Tools 0.2.0](https://github.com/tuozhekongqi/MoonRIS/releases/tag/tools-v0.2.0) — 2026-12-27

The published `tuozhekongqi/moonris@0.1.0` source, API and parser rules in `lib/` are unchanged.

- Added [ASReview preflight and opt-in RIS/CSV copies](examples/review/README.md) with a source map, column selection checks, year decisions and label warnings. Added SQLite round trips through ASReview LAB 3.3.
- Flagged ambiguous record boundaries, promoted fields and conflicting identities without modifying original values. Tightened demo repair eligibility. Added background processing for large browser inputs and batched CLI output.
- Encoded DOI paths, reconciled page notices with actual output, preserved compatible date precision and added optional batch prefixes for citation keys. Checked the result with gb7714-mbt 0.5.0.

- Fixed extra sentence punctuation, duplicate DOI prefixes and embedded line breaks in [journal references](examples/mooncite/README.md). The rendering copy keeps literal author data separate from punctuation. Unicode-only blanks now fall back or skip consistently. Invalid date reports identify the omitted output.
- Separated accepted references from quarantined source spans in text summaries. JSON counts, original IDs, line ranges and CLI exit codes are unchanged.
- Added a [read-only review demo](examples/review/README.md) with a verified, reversible one-line repair on selected examples and a self-contained browser build. Local files support previewing the original, checking and exporting accepted and quarantined data separately.
- Added [screening and cross-reader examples](fixtures/README.md), a full-field round trip for 51 pinned inputs, exact reference-line comparisons, two downstream readers and JS/wasm byte checks.
- Added release-mode tests, review checks and manual Windows, macOS and browser jobs to [CI](.github/workflows/core.yml).

## [0.1.0](https://mooncakes.io/docs/tuozhekongqi/moonris@0.1.0) — 2026-12-25

The [source at publication](https://github.com/tuozhekongqi/MoonRIS/tree/72ecae1efa5e3630dc51c9b4dfab6bcc546a4644) includes the CLI and examples. The Mooncakes archive contains only the library in `lib/`.

- Added the dependency-free [MoonRIS library](lib/README.md) with strict parsing, ordered recovery, original source views, normalized writing and source-located diagnostics.
- Added [file inspection, strict checking and batch splitting](cli/README.md) with strict UTF-8 decoding, byte-indexed quarantine and a new-directory output policy.
- Added the optional [journal example](examples/mooncite/README.md) with literal authors, validated partial dates, CSL-JSON, mapping notices and MoonCite 0.1.2 rendering.
- Added [three runnable scenarios](fixtures/README.md), [schema and corpus comparisons](tools/README.md), and separate automated checks for the core, CLI and citation example.
- Restricted the library archive to reviewed files and added a [fresh installation check](tools/README.md#package-preflight) for the packaged API and executable documentation. See [sources and licenses](THIRD_PARTY.md) for the library, test data and tools.
