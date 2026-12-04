# Original annotation timeline date buckets

## Correction

The original `DateBucket.bucket(for:relativeTo:calendar:)` accepts a reference time, and the original `populateTimelineTree` captures one time and passes it for every annotation. Its first two checks nevertheless used the live wall clock. Its week check additionally required equal calendar years, excluding a single calendar week that spans a year boundary.

Only that method in `Source/Features/Annotations/Models/AnnotationNode.swift` changes (+4/-5): today compares with the supplied reference day; yesterday uses the supplied calendar's day arithmetic; the existing full week comparison handles the calendar's week-year boundary. The remaining month/older classification, ordering, titles, node model and original callers remain unchanged.

Base: `2c56d5d9319b9a8b1102fbaee92e31e40f85be49`. Preimage blob `aefdacf6d13ea0c13d6fde3ed0b160421006290a`; postimage `fa43553ea871872429ba11ef0315f111381ae617`. The complete DateBucket enum and original method preimage also match upstream `bismillah-100/Maktabah` at `4203de5fd77beb119e5826e039be1a61325f7be0`. The entire upstream file differs in unrelated node metadata; that difference is preserved.

## Actual Foundation evidence

| Run | Symbol generation | Swift compile | Runtime / wrapper | Passed | Failed |
| --- | --- | --- | --- | ---: | ---: |
| baseline01 | 0 | 0 | 1 / 1 | 29 | 24 |
| candidate01 | 0 | 0 | 0 / 0 | 53 | 0 |

Both runs compile the three **complete original** files AnnotationNode.swift, Annotation.swift and LibraryBackendModels.swift, together with actual generated symbols from the original Annotation catalog and the same Cases.swift. There is no extraction, class shell, replacement model or replacement Calendar logic. Only AnnotationNode.swift differs among the six input paths; the five other inputs, compiler, flags, generated symbols and all 53 check names are identical.

The 39 explicit date fixtures cover past/future reference times, midnight and year transitions, Gregorian/ISO/Hebrew year-spanning weeks, Monday/Sunday week starts, leap day/month priority, UTC/Jerusalem/Los Angeles/Tokyo local days and New York 23/25-hour daylight-saving transitions. Fourteen controls preserve the original ordering and default current-time path. Actual Foundation evaluates every case; expected buckets are explicit fixture values.

Raw manifests, checks, logs, generated symbols, process/capacity snapshots and wrapper return codes are retained under `receipts/`. All symbol/compiler/runtime diagnostics are empty. The baseline and candidate took 4.88 and 5.53 seconds respectively on Mac1, Xcode27.0 (27A266a), Swift6.4 (swiftlang-6.4.0.34.1), arm64, macOS27 SDK, target arm64-apple-macos15.0, one compiler job.

The first Mac2 fit check detected active original Hanlin and Cherri jobs and **did not launch** this component. Its staged inputs and raw fit observation were preserved. After reader coordination, Mac1 had sufficient capacity and no compiler; its existing Markdown endurance process and child remained untouched. Separate source/output/module-cache namespaces were used. No own process remains.

## Scope

This is original Foundation model behavior. It does not establish the complete AnnotationTreeBuilder, a mounted timeline/editor, localization selection, storage/database, SDK, full application or system release acceptance. The original catalog is used to generate symbols; prior catalog and tag native cohorts were not repeated.

The original TreeBuilder caller is reviewed source evidence: it captures `Date()` and `Calendar.current` once, then calls this same helper for each original annotation's `createdAt`. Full tree execution is deliberately not claimed.

## Reproduction

On a qualified Apple host, with a complete immutable source checkout and a fresh output path:

```sh
python3 Tests/AnnotationDateBuckets/run.py \
  --source-root /absolute/source \
  --output-root /absolute/owned/new-output \
  --phase candidate \
  --source-sha IMMUTABLE_SOURCE_COMMIT
```

The runner copies all exact inputs, records their Git/SHA256 identities, invokes actual string-symbol generation and Swift/Foundation, requires actual check rows, and propagates compilation or runtime failure. It refuses an existing output directory. To reproduce the baseline, use the parent source with the same adjacent test files.

Rollback is limited to restoring the previous three condition sequences in the one method; no data or schema migration is involved.
