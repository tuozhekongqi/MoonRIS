# Dependencies, references and data

The [MIT license](LICENSE) covers MoonRIS code and its original examples. Third-party files retain their own licenses. The [library archive](lib/.moonignore) contains only the MoonBit library, its tests, package metadata, generated interface, README and license.

## Runtime and development

| Project | License | Use |
|---|---|---|
| [MoonBit standard library](https://github.com/moonbitlang/core) | [Apache-2.0](https://github.com/moonbitlang/core/blob/main/LICENSE) | Only dependency of the core. The file example also uses standard library I/O. |
| [MoonCite 0.1.2](https://github.com/yujieMamba/mooncite/tree/83716d9c61e399eaea1f81c1402d8fc51eb7fed6) | [Apache-2.0](https://github.com/yujieMamba/mooncite/blob/83716d9c61e399eaea1f81c1402d8fc51eb7fed6/LICENSE) | Resolved by the [citation example](examples/mooncite/moon.mod) only. Reads CSL-JSON and renders the bibliography. |
| [Zotero RIS translator](https://github.com/zotero/translators/blob/3ed79c547b036191edc0ae79a05c5d38f1a43c93/RIS.js) | AGPL-3.0-or-later, in the file header | Behavioral reference for tags and record boundaries. The MoonBit scanner and recovery logic were implemented separately. |
| [Moon build system](https://github.com/moonbitlang/moon/tree/6ec65eac16d1d7e00a66331468e48a5381119ce6) | [Apache-2.0](https://github.com/moonbitlang/moon/blob/6ec65eac16d1d7e00a66331468e48a5381119ce6/LICENSE) | Toolchain. The [registry tests](https://github.com/moonbitlang/moon/blob/6ec65eac16d1d7e00a66331468e48a5381119ce6/crates/moon/tests/registry_metadata.rs) informed the local HTTP fixture used during package verification. |

## Offline review page

- The [review engine](examples/review/moon.mod) uses the local MoonRIS library and the standard library. The [page builder](tools/build_review.py) embeds the active MoonBit toolchain's `lib/core/LICENSE` and `NOTICE` alongside the [MoonRIS license](LICENSE). The JavaScript adapter uses the [official foreign-library export API](https://docs.moonbitlang.com/en/latest/language/ffi.html#export-functions).
- [Geist 1.10.0](https://www.npmjs.com/package/geist/v/1.10.0) from [Vercel](https://github.com/vercel/geist-font) supplies the unmodified `dist/fonts/geist-sans/Geist-Variable.woff2`. See the included [SIL Open Font License 1.1](examples/review/ui/assets/Geist-LICENSE.txt).
- [Reicon 1.2.6](https://www.npmjs.com/package/reicon/v/1.2.6) from [dqev/reicon](https://github.com/dqev/reicon) supplies the [SVG symbols](examples/review/ui/assets/Reicon.svg). The selected 24-unit paths use `currentColor`. See the [MIT license](examples/review/ui/assets/Reicon-LICENSE.txt). Both the font and the symbols are bundled with their licenses in the offline page.
- [Playwright Core 1.62.1](https://www.npmjs.com/package/playwright-core/v/1.62.1) (Apache-2.0) drives optional browser tests. [setup-moonbit](https://github.com/moonbit-community/setup-moonbit/tree/04293a8a813bfd4b6c2fce22701b52ae1050d100) (MIT) installs MoonBit in the manual Windows and macOS jobs. Neither is included in the page.

## Tests and data

| Source | License | Use |
|---|---|---|
| [rispy 0.10.0](https://pypi.org/project/rispy/0.10.0/) and [rispy repository](https://github.com/MrTango/rispy/tree/b7aae3b2069ced3fb75287711300f2edf0bcac21) | [MIT](https://github.com/MrTango/rispy/blob/b7aae3b2069ced3fb75287711300f2edf0bcac21/LICENSE) | External comparison parser and 15 inputs. |
| [JabRef](https://github.com/JabRef/jabref/tree/6ddcfc749d8b54c2b6d069c713bdeb007554ead3) | [MIT](https://github.com/JabRef/jabref/blob/6ddcfc749d8b54c2b6d069c713bdeb007554ead3/LICENSE) | 19 inputs only. |
| [ASReview](https://github.com/asreview/asreview/tree/18ccb07f8e4e437345d5837eba80cefe21d7fed0) | [Apache-2.0](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/LICENSE) | 17 inputs including the 100-record import and the 7,456-author test. |
| [CSL data schema](https://github.com/citation-style-language/schema/blob/e3ce254a72c4470a5ed3b9d23b428017d25674e9/schemas/input/csl-data.json) | [MIT](tools/schema/LICENSE.txt) | [Unmodified schema and license](tools/schema/README.md) included only under `tools/schema/`. |
| [layooo-lyers/ris 0.2.0](https://mooncakes.io/docs/layooo-lyers/ris@0.2.0) | Apache-2.0, included in the [upstream archive](https://download.mooncakes.io/user/layooo-lyers/ris/0.2.0.zip) | Optional [reimport check](tools/peer/main.mbt) built in a temporary workspace. No upstream implementation is vendored. |
| [jsonschema 4.25.1](https://pypi.org/project/jsonschema/4.25.1/) | MIT | Optional Draft 7 validation in Python. |
| [gb7714-mbt 0.5.0](https://github.com/tforgit/gb7714-mbt/tree/5d2129d066142d27a78c5f1eb226391caa4debb1) | [MIT](https://github.com/tforgit/gb7714-mbt/blob/5d2129d066142d27a78c5f1eb226391caa4debb1/LICENSE) | Optional second formatter compiled from a pinned archive in a temporary workspace. |
| [ASReview LAB 3.3](https://pypi.org/project/asreview/3.3/) | [Apache-2.0](https://github.com/asreview/asreview/blob/18ccb07f8e4e437345d5837eba80cefe21d7fed0/LICENSE) | Optional [integration test](tools/test_asreview.py) using rispy 0.9.0, pandas 2.3.3 or 3.1.2, NumPy 2.5.5 and SQLAlchemy 2.1.10 in isolated Python environments. |

The [corpus runner](tools/corpus.py) downloads inputs at pinned revisions and checks the [pinned SHA-256 digests](tools/corpus.sha256). The [public demo](tools/public_demo.py) checks SHA-256 digests. Repository licenses in the table describe the upstream projects. Bibliographic records and abstracts may have separate rights. The external RIS collections are used for local comparisons and are excluded from this repository and the library archive.

The six small [example inputs](fixtures/README.md) combine synthetic test data and manually entered publication facts for [Tidy Data](https://doi.org/10.18637/jss.v059.i10). Tests also generate long strings and repeated authors in memory. See the [comparison report](tools/README.md) for coverage and known differences.

## Development process

Codex assisted with design, implementation, tests, documentation and local verification. Gemini Neon High reviewed design choices and proposed counterexamples. The tests and [reproduction commands](tools/README.md) let readers check the behavior independently. The `pkg.generated.mbti` files are generated by the MoonBit toolchain with `moon info`.
