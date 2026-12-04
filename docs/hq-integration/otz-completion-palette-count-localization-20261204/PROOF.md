> Historical initial en/he qualification. The final four-language correction and matched follow-up are documented in [FINAL-PROOF.md](FINAL-PROOF.md). Its raw initial receipts remain unchanged.

# Command palette count localization

The original command palette counted distinct command IDs correctly, but its `countLabel` returned English literals even when the application selected Hebrew. The actual caller is `Text(countLabel)`.

## Product change

Only the existing getter and one new main-catalog key change:

- `Source/ChavrusaText/Dependencies/CommandPalette/Sources/CommandPalette/Views/CommandPaletteView.swift`: route the existing count through `String(localized:)`.
- `Source/Localizable.xcstrings`: add `%lld commands`, with English one/other and Hebrew one/two/other variants.

The original count expression, selection, current-command dispatch, actions, focus, recents, and UI composition are unchanged. Removing the exact inserted catalog block reproduces the prior catalog byte for byte: all 818 existing entries, metadata and other languages remain intact. The resulting catalog has 819 entries.

## Actual matched qualification

| Check | Original baseline | Candidate |
| --- | ---: | ---: |
| Catalog compilation | exit 0 | exit 0 |
| Five original model files and getter compilation | exit 0 | exit 0 |
| English process | 10 pass / 0 fail | 10 pass / 0 fail |
| Hebrew process | 2 pass / 8 fail | 10 pass / 0 fail |
| Overall | 12 pass / 8 fail | 20 pass / 0 fail |
| Runtime/outer failure propagation | exit 1 | exit 0 |

Both phases ran on the same Apple host and exact compiler binary. Each compiled the complete actual `Localizable.xcstrings` using `xcrun xcstringstool compile`, installed its output into an isolated app bundle, and launched a separate English and Hebrew process. The production getter is inserted **verbatim** into an explicitly declared selection-value wrapper. It receives no test-only bundle or locale argument; the default `Bundle.main` lookup is exercised.

Each process first checks `Bundle.main.preferredLocalizations` and the preexisting translated `Command palette` key. Both witnesses pass in the baseline, including the Hebrew value `לוח הפקודות`; the eight original Hebrew count failures therefore demonstrate the product defect rather than a missing test locale.

The eight count fixtures cover empty and header-only lists, one, two and twelve distinct commands, duplicate command IDs under a header, and Unicode IDs. They use complete original `Command`, `CommandShortcut`, `CommandPaletteResults`, `CommandPaletteSelection` and `FuzzyMatcher` files. The independently specified expected labels preserve singular English and check Hebrew `פקודה אחת`, `שתי פקודות`, and numeric plural labels. The test accepts only an optional exact FSI/PDI pair around the numeric span; all actual labels in this pair were plain strings.

Eight inputs are hashed before and after each phase. Six are identical between phases; only the two allocated product files differ. Resource compilation, Swift compilation and runtime diagnostic files are empty. The normal `swiftc --version` driver-version stderr is retained separately. An initial evidence-aggregation assertion incorrectly classified that version output as a diagnostic; `MIRROR-CHECK-ATTEMPT01.json` records the correction. No product/test change or native rerun followed that aggregation correction.

## Scope and provenance

Base: `f4ca6f6c44297ae1f196866eb952a071fb4897eb`. Allocation and claim: Asana `1221159988672052`, task `1220036884173010`, after the 177-root ownership receipt at 08:20:35 UTC. All times in the raw receipts are UTC.

The original baseline inputs and candidate inputs are retained under the evidence directory `/mnt/development/projects/evidence/otz-completion-palette-count-localization-20261204`. Raw Apple receipts are in this directory's `darwin-receipts` child, including input hashes, exact generated probes, commands, language results, resource hashes, launch/exit records and toolchain information. The actual app wrapper and module caches remain in the separately owned Mac1 validation namespace.

This qualifies the original value getter and real Foundation resource lookup. It does not claim mounted SwiftUI behavior, action dispatch, engine/corpus tests, a complete application build, physical-device acceptance, or release acceptance. The prior 56-action suite was not repeated. Original endurance and native-producer lanes were left untouched.

## Focused runner

`Tests/HQ/search/CommandPaletteCountLocalizationTests.py` requires Darwin, an explicit checkout, a new output directory, a phase name, a source SHA and an explicit `swiftc` path. It preserves actual compile/runtime output and propagates nonzero failures. It does not change user preferences: language selection uses each process's volatile argument domain.

The two retained raw `swift-version.stderr` files include the compiler's original trailing space. A whole-evidence `git diff --check` reports precisely those two data lines; the product/catalog/test diff check passes. The raw version evidence is intentionally preserved byte for byte.
