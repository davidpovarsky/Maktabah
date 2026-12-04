# Preserve unsupported editor preference values

## Corrected behavior

The original editor preference initializer distinguished supported Data from invalid Data, but a present String, number, array, dictionary or date followed the absent-key path. That incorrectly enabled the original setters to replace an unsupported stored value.

The sole production correction reads the existing object first, then accepts it only when it bridges to Data and decodes as the existing version-one record. A missing key retains the original empty-preferences behavior. The existing unsupported-state flag and setter refusal perform all write protection. No storage key, schema, identity, mutation, fallback or UI behavior is replaced.

Base: `0a17860d7d27819bc0787024baf5d40d08a01c93`.

## Actual qualified component

The runner compiles the **entire original AnnotationEditorPreferences.swift** with Apple Foundation and Observation, plus Cases.swift. It uses Swift 6 strict concurrency and warnings as errors. There are no source extractions, substitute preference stores or replacement production models.

The same 122 checks ran before and after the initializer change on the same Mac2 host and recorded Apple Swift 6.4 / Xcode 27 toolchain:

| Phase | Pass | Fail | Compile exit | Runtime / runner exit |
| --- | ---: | ---: | ---: | ---: |
| Original baseline01 | 73 | 49 | 0 | 1 |
| Corrected candidate01 | 122 | 0 | 0 | 0 |

The 49 original failures are the unsupported-state check and the refusal/value-preservation checks for all three original setters across seven present non-Data families. Existing malformed Data, incomplete version-one Data and future-version Data remain protected. The remaining controls cover absent preferences, valid Data, NSData bridging, original global/type/document precedence, profile isolation, removals, reopened instances and existing unknown-editor fallback.

Each phase uses 14 unique disposable UserDefaults suites with the prefix `org.otzaria.completion.preference-types.`. Foundation property-list snapshots compare the **typed stored values** before and after original setter calls. They do not assert byte identity of CFPreferences files. Suite cleanup is confined to the uniquely created test domains; the standard preference domain is not used.

## Evidence and limits

`receipts/DARWIN-PAIR.tar.gz` contains the exact 32 retained input, result, case, diagnostic, launcher-fit and wrapper files. Its manifest and `PAIR-QUALIFICATION.json` bind both phases to their source bytes. Only the product input changes; Cases.swift and run.py are byte-identical across the pair. Both compiler/runtime diagnostic streams are empty. The full product inverse diff restores the baseline bytes exactly.

A first Mac1 capacity probe failed before execution with Errno 35. Its raw tool receipt is retained. No preference compiler or runtime launched on Mac1. Both actual Mac2 runs passed fresh capacity and process-headroom checks while foreign native jobs remained untouched.

This is a same-process original-class component proof. It does not qualify mounted settings UI, cross-process durability, concurrent or late preference changes, database/import behavior, SDK integration, full App builds or release acceptance. OS framework files were not separately hashed.

To run in a new, isolated output directory on an available Apple host:

```sh
python3 Tests/AnnotationEditorPreferenceTypes/run.py \
  --source-root /absolute/path/to/checkout \
  --output-root /absolute/path/to/new-output-directory \
  --phase candidate \
  --base-commit 0a17860d7d27819bc0787024baf5d40d08a01c93
```

The runner propagates compiler/runtime failures and rejects missing, malformed, duplicated or incomplete case reports. The retained pair is sufficient for this correction; do not rerun broader editor/native suites solely for these receipts.
