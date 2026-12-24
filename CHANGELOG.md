# Changelog

## [0.1.0](https://mooncakes.io/docs/tuozhekongqi/moonris@0.1.0) — 2026-12-25

The [source at publication](https://github.com/tuozhekongqi/MoonRIS/tree/72ecae1efa5e3630dc51c9b4dfab6bcc546a4644) includes the CLI and examples. The Mooncakes archive contains only the library in `lib/`.

- Added the dependency-free [MoonRIS library](lib/README.md) with strict parsing, ordered recovery, original source views, normalized writing and source-located diagnostics.
- Added [file inspection, strict checking and batch splitting](cli/README.md) with strict UTF-8 decoding, byte-indexed quarantine and a new-directory output policy.
- Added the optional [journal example](examples/mooncite/README.md) with literal authors, validated partial dates, CSL-JSON, mapping notices and MoonCite 0.1.2 rendering.
- Added [three runnable scenarios](fixtures/README.md), [schema and corpus comparisons](tools/README.md), and separate automated checks for the core, CLI and citation example.
- Restricted the library archive to reviewed files and added a [fresh installation check](tools/README.md#package-preflight) for the packaged API and executable documentation. See [sources and licenses](THIRD_PARTY.md) for the library, test data and tools.
