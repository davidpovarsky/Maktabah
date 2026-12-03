# Original compact Search row integration — 2026-12-03

## Product change

Restore the original R3 extension boundary and injected snippet-provider seam in `Source/Features/Search/iOS/SearchResultsListView.swift`, adapted to the current original resolver API. Original donor: `1797f7d56183f23fe547af6aba5c331508c038e7`; source before this change is the integrated product version, not a whole-file donor replacement.

The app-only grouped list and context preview remain byte-identical inside restored `!MAKTABAH_EXTENSION` boundaries. The shared original row remains available to compact extensions. Existing app callers default to the same `SearchHitResolver.shared` owner. Provider request identity wraps the exact current `SearchHitResolver.RequestID` in `AnyHashable`; it does not calculate an alternative identity. Item, keywords, mode, near-distance cache arguments, request-keyed task, debounce, cancellation checks, and final same-request guard are retained. Compact hits can render their already resolved original attributed text without a foreground app singleton. Font expressions are the exact existing `ReaderViewModel` aliases through the original `ArabicFont` owner.

Before SHA256: `09b0b02fc45046854121489c9e078dbb206880c85076a66cc4cb7d8d41fd6671`.
After SHA256: `88c4c3ee3bf68f3f28387ebdf58aef0ff3bc8f9801e057335f559a98c27a52a9`.

## Evidence and limits

`BOUNDARY.json` records the source-preservation checks. `GUARD_CANDIDATES.json` contains the complete 228-path textual comparison with original donors and explicit classification. Textual guard differences are investigation candidates, not native acceptance failures. In particular, `Annotation.swift` was a false positive because its old foreground resolver moved out of the shared model. Root separately restored only the proven original annotation boundaries while preserving current APIs.

The actual Mac1 iOS 27 SDK whole-closure typecheck is retained in `sdk-attempt-01/`. Job `job_714346b0a9f3` ran from 2026-12-03T21:23:44.943929Z to 21:23:53.383836Z, elapsed 8.4393 seconds, exit code 1. Its 17 full original production inputs and their hashes, exact command, SDK, shared cache handoff, disk observations, and raw diagnostics are preserved. Dependency snapshot: `03cdb96d3c8d84e0bc32965b0483b2f94fd9a1d2`, with the changed Search source at the after hash above.

**This attempt is INCOMPLETE SOURCE CLOSURE, not a typecheck PASS.** The supplied original `String+TextCleaning.swift` requires the original `CleanedTextResult`, `UserDefaults.textViewFontName`, and `TabaqaGroup` definitions. Their further real dependencies reach original AppConfig/storage and generated asset symbols. No substitute definitions, protocol stubs, synthetic UIColor asset property, or modified dependency bodies were used.

A proposed primary-file retry was **NOT RUN**. The root stopped new SDK work after observed fleet load pressure. The only owned Search compiler reached a terminal state; borrowed Menu worker module-cache ownership was returned. No additional compile was started and no native runtime or full app/extension target acceptance is claimed.

Root owns final target membership, full source-DAG/native validation, signing and release intake. The existing production `Source/Core/TextProcessing/String+ArabicDigits.swift` is required by this current source cohort and is being added to the shared engine source manifest by root. Actual Search UI/extension runtime and full application branch compilation remain explicit downstream gates.

The compiler stderr is retained byte-for-byte in the UTF-8 text field of `sdk-attempt-01/typecheck.stderr.log.json`, with original byte count and SHA256. This wrapper preserves the compiler's trailing whitespace without turning diagnostic excerpts into repository whitespace violations. The original raw log remains at the Mac1 evidence directory.
