# Preserve one entity-decoding level in search snippets

## Outcome and scope

The original downstream `MaktabahSearchSnippetFormatter.decodeEntities` rescanned text after replacing named entities and then decimal entities. Literal encoded references could become different content: `&amp;#65;` became `A`, and `&#38;#x41;` also became `A`. The same formatter supplies attributed text and highlight terms through the existing search adapter.

The correction matches supported tokens in the original input once, then replaces those original UTF-16 ranges from right to left. Newly emitted ampersands are not rescanned. The source delta is **22 additions / 21 deletions in this one method**; all bytes outside it and the existing seven-entry entity table are preserved.

| Original input | Required one-level result |
|---|---|
| `&amp;#65;` | `&#65;` |
| `&amp;#x5D0;` | `&#x5D0;` |
| `&#38;#x41;` | `&#x41;` |
| `&amp;#38;#x41;` | `&#38;#x41;` |

The existing limited vocabulary, case-sensitive names, semicolon requirement, lowercase `x` prefix, decimal/hexadecimal parsing, and `UInt32`/`UnicodeScalar` rules remain intact. The original `&nbsp;` maps to an ordinary space. Existing handling of invalid scalars, unknown entities, control characters and noncharacters is preserved. This change is not an implementation of the entire HTML tokenizer.

## Exact source and ownership

- Branch: `otz/completion-snippet-entities-20261204`.
- Immutable base: `d7f79404e0294968d2ffaff3143177ca6c9562b0`.
- Sole product: `Source/LibraryBackend/MaktabahSearchSnippetFormatter.swift`.
- Baseline: Git blob `f6631839b2d3255e1e3b72f5acbbfca9a274195d`; SHA-256 `5451ab37151f881feef36996ac7fa052ee973d95d2e640843285cb8528ac1551`.
- Candidate: Git blob `536223f741c01cd49a5d5b27f68e5d70469f02f5`; SHA-256 `c9f784c03cb64edc528a0e89c3a6fea8ef50a5612a55c6065802c49e01828679`.
- Frozen runner: `Tests/HQ/search/MaktabahSnippetEntityTests.py`, SHA-256 `71cc19b4c83c5b66fa4433ab78d21faeca456cd3de3025caec3ef1db110dca85`.

The file is **DOWNSTREAM_OWNED**, introduced by `1af82b7b562962a42b0f2cf14c26cd7d789cefa6` on 2026-09-17. Its last earlier change, `f34e26d41a26b46bc449ba4e0c6009945638a4f0`, added the shared highlight marker and native red attributes; those additions remain exact. The affected decoder slice was unchanged since introduction. Observed maintained upstream `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0` has no `Source/LibraryBackend` directory. No maintained-upstream source file is changed by this leaf.

The original live call chain remains untouched:

1. `SefariaRemoteStore.mapSearchHits` and the embedded adapter forward snippet strings.
2. `Search+Execution` maps the original result pages through `MaktabahBackendAdapter.searchItem`.
3. That adapter invokes this formatter and preserves its attributed text and highlight terms in the original result model.

The original `testSefariaHTMLSnippetFormattingContract` supplies an existing contract for HTML tags, entity decoding and native markers. Its relevant input and literal expectations are represented in one focused fixture; the original full suite was not replayed. `SOURCE-CONTRACT.json` identifies the exact source and caller provenance.

The one-level interpretation is supported by the [WHATWG named character reference rule](https://html.spec.whatwg.org/multipage/parsing.html#named-character-reference-state) and [tokenization rules](https://html.spec.whatwg.org/multipage/parsing.html#tokenization): decoded character-reference output is emitted as character tokens. It is not inserted back into the tokenizer input. This is the rationale for the literal expectations above; it does not expand the original formatter's supported HTML vocabulary.

Current ownership was reconciled before mutation across 787 retained contexts, 114 common-ref namespaces, actual index owners, direct Heartbeat records, Asana, physical source and processes. Historical missing/sparse/error states stayed explicit and original owners stayed protected. Allocation: Asana story `1221175987965692`; worker claim `1221176025512297`.

## Actual qualification

The whole original formatter was compiled unchanged at baseline and with the sole method correction at candidate. There are **no extracted product methods, algorithm replacements, endpoint substitutions or model ports**. Foundation and AppKit are real.

| Qualified phase | Product PASS | Product FAIL | Qualification PASS | Compile | Runtime / wrapper |
|---|---:|---:|---:|---:|---:|
| Original `baseline01` | 107 | 54 | 5 / 5 | 0 | 1 / 1 |
| Corrected `candidate01` | 161 | 0 | 5 / 5 | 0 | 0 / 0 |

The fixed inventory consists of 63 literal decoder examples and 14 formatted-snippet fixtures with seven observations each: exact text, term order, highlight ranges, bold ranges, italic ranges, native red ranges and bold-font ranges. Comparisons use Unicode scalar arrays, preserving distinctions that normalized string equality could hide. Independent literal UTF-16 offsets cover Hebrew, Arabic, combining marks and non-BMP characters. The five separate setup controls qualify native UTF-16 range observation, AppKit font/color and punctuation primitives.

Both phases use the same ordered 161 product names, the same literal expected values, the same five qualification controls and the same runner. Exactly 54 product observations change; all 107 previously passing observations are unchanged. Both complete source snapshots, the driver, fixtures, expected inventory, commands, outputs and outer launch/terminal records are retained.

Observed environment: same Mac2 host, macOS 27 arm64, Xcode 27.0 / 27A266a, Apple Swift 6.4 (`swiftlang-6.4.0.34.1`), macOS 27.0 SDK. The target is `arm64-apple-macos15.0`, with Swift 6, complete strict concurrency, warnings-as-errors and one compiler job. Actual compiler SHA-256 is `84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7`.

Compile, runtime and outer stderr are empty in both phases. The `swift --version` command emits the same **30-byte driver-version banner on stderr**, retained verbatim. It is not represented as empty diagnostics. Each phase records actual incremental resource admission and an empty own process group after completion. The many existing simulator processes are only observed and remain untouched.

## Evidence and reproduction

`PAIR-QUALIFICATION.json` seals the exact ordered inventory, expected-oracle digest, source inverse, normalized commands, toolchain, phase receipts and changed observations. Its SHA-256 is `5954d228d0fc70803488223065606478bab56f62eac9c41581b39c1cda5f3a1b`.

`RAW-EVIDENCE01.tar.gz` is 173,636 bytes, SHA-256 `c7599b5411f294e68fe270c474f4164b1637fcfc0c42ebd797ff44dd1f79484b`. It contains 58 indexed raw/source/launcher files plus their index, with all 59 members independently compared byte for byte on the canonical development host. The index SHA-256 is `c9ebebb374d01d375c565807406caf55934b6fc17e725aedf6a24c8a84146507`. Compiler module caches and executable binaries are omitted from the archive; the two binary paths, sizes and digests are recorded, and the closed binaries remain on the original Mac. No evidence or process was deleted.

The frozen runner can execute in a separate authorized macOS workspace:

```sh
python3 Tests/HQ/search/MaktabahSnippetEntityTests.py \
  --repo /absolute/path/to/isolated/checkout \
  --output /absolute/path/to/new/component-output \
  --phase candidate01 \
  --base d7f79404e0294968d2ffaff3143177ca6c9562b0
```

The output path must be new. The baseline uses the separate original source from the immutable base and is expected to return 1 for its 54 product failures; the corrected source returns 0. Both cases require all setup controls to pass. No repeat run is required to review the retained proof.

## Acceptance boundaries

This is functional evidence for the original Foundation/AppKit formatter. It does not establish UIKit execution, displayed reader/search UI, a real server payload, provider/engine/database/corpus behavior, application builds, SDK composition, a simulator campaign or physical-device acceptance. No network search, corpus, database or existing native suite ran.

The prior original file identity was `f6631839`. Any older whole-source or application receipts that include it remain evidence for that older tuple, even though the unrelated methods are byte-identical. This component does not relabel them as current integrated acceptance. The observed short durations are operational records, not performance claims.

Root owns the ordinary PR and shared integration. This branch preserves all peer changes in its immutable base; no shared reference, package, caller, catalog, editor, engine, database or original native producer is changed.
