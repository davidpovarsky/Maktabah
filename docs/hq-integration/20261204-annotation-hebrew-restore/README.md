# Restore the original Annotation Hebrew resource entries

## Change

The shared branch at `f4c312f314f65c798d90e6fabce01fc044743a0a` had all 37 Annotation catalog keys but no Hebrew translations. Original R5 handoff `6ace315b2d33a640e322146fdf275aefb80d0470` contains the already accepted 37 Hebrew entries. This change restores those exact entries in `Source/Features/Annotations/Models/Annotation.xcstrings`.

The restored entire catalog is byte-identical to that historical file (Git blob `cd0b43c1a0264b3692c09f10ec33e2c0a5611244`). No retranslation was performed. The diff adds 222 lines and removes none. Removing only the 37 Hebrew blocks reproduces the current catalog's bytes exactly. Keys, order, other locales, extraction metadata, version and existing placeholders are unchanged.

Original callers include annotation tag dialogs, annotation menus, timeline groups, search scopes, and reader annotation controls. This is a resource integration restoration; it does not change those original callers or their behavior.

## Qualification

`STRUCTURAL-VALIDATION.json` records the exact base/historical source identities, byte preservation and both existing format signatures. `expected-he.json` is the exact original Hebrew key/value map.

`qualify.py` compiles separate before/restored catalogs with actual Apple `xcstringstool`. It requires the only added resource to be `he.lproj/Annotation.strings` and requires every pre-existing compiled locale resource to remain byte-identical. It then builds one small Foundation executable from `Lookup.swift`, which reads the actual compiled Hebrew table using `Bundle.localizedString`, checks all 37 values, confirms the baseline has no Hebrew bundle/matches, and exercises the existing count and positional-string formats.

The runner fails if any compiler/runtime command fails, a required receipt is missing, resource bytes differ unexpectedly or any lookup/format condition fails. Each invocation requires a new output directory and uses its own module cache.

This proof uses an explicit Hebrew resource bundle. It does not claim application language selection, mounted UI, storage, import, SDK, extension or full-application acceptance. Earlier R5 builds are cited only as historical source provenance.

## Observed result

Final run `native02` completed with resource compiler exits 0/0, Swift compiler exit 0, native lookup exit 0 and wrapper exit 0 in 3.01 seconds. Foundation returned all 37 exact Hebrew values. The baseline emitted only ar/en/id, with zero Hebrew value matches; restoration added only he. All three existing compiled resource hashes remained unchanged. Both format checks passed.

Initial run `native01` compiled and returned all 37 exact values, but correctly exited 1 because the fixture initially omitted Foundation's U+2068/U+2069 directional isolates around locale-formatted object substitutions. That raw failure and its original `Lookup.swift` are retained. The final fixture asserts the exact native formatted output including those isolates; it performs no normalization or stripping. Product catalogs, runner, expected key/value map and all compiled resource bytes are identical between runs.

Xcode 27.0 (27A266a), Apple Swift 6.4 (swiftlang-6.4.0.34.1), macOS 27 SDK, arm64 host; executable target arm64-apple-macos15.0. Compiler/runtime logs are empty on both runs. The successful wrapper stderr contains only the Swift driver version line produced by toolchain inventory.

## Reproduction

Prepare an isolated input directory containing:

- `before/Annotation.xcstrings` from base `f4c312f314f65c798d90e6fabce01fc044743a0a`.
- `restored/Annotation.xcstrings` from this change.
- The adjacent `Lookup.swift`, `expected-he.json` and `qualify.py`.

On a qualified Apple host with the matching toolchain, run:

```sh
python3 qualify.py --input-root /absolute/owned/inputs --output-root /absolute/owned/new-output
```

The recorded run uses one Swift compiler job in an independent namespace. Preserve the original source and historical receipts when reviewing this restoration.
