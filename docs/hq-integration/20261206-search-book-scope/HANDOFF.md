# Original Search in this book: source and book-scope preservation

## Result and ownership

The original controller action now accepts a valid negative surrogate for a loaded Legacy/Embedded catalog book, and refuses a selection that cannot be safely scoped to its current source. Only `searchInBook` in `Source/ZayitSearch/UnifiedSearchSessionController.swift` changes. The existing resolver, generic scope mapping, engines, registry product source, UI, dependencies and release consumer are unchanged.

- Parent: `4164e16320d9f244875f19dc7652a43c97d86309`.
- Isolated branch: `otz/integration-search-book-scope-82e3b3e5`.
- Mac2: `/Users/m1/builds/otz-integration-search-book-scope-82e3b3e5/source`.
- Owner: OTZ integration Core/Search, conversation `conv-82e3b3e5c46a40c0b1fb8f431a3bba27`.
- Source before: `3e0bcd3bc621f4e92a32344dcc5268e3e42188871fc4262fd56fae22f1d870f7` (39839 bytes).
- Source after: `410cccf80635ab1f04436d8b033c68bf98ca95c86c88cec9cff885f02620665f` (40008 bytes).
- Whole-file inverse proves all **38,967 bytes outside this one method remain identical**.
- Root authorized this exact change after reviewing the real baseline. Root owns integration and release; this branch does not upload or merge any shared candidate.

## Causal findings

The actual context-menu action reaches the original method without restricting it to positive-ID books. The original `LegacyIdentityRegistry` deliberately assigns stable negative surrogates to qualified work/segment locators. The old positive-only guard therefore rejected both loaded Legacy and Embedded books.

The original adapter can synthesize a book when the catalog is cold. The original generic request maps selected IDs through `LibraryDataManager.booksById`; an absent catalog entry disappears from that mapping. The baseline directly observed an empty `scopeWorkKeys` and empty filters for a cold canonical-positive selection. Merely admitting all negative IDs would also fail to establish a scope for cold entries.

The same baseline observed the fallback selecting content ID **9301** after book ID **701** failed to resolve. It also observed dispatch after backend/generation/query invalidation and after cancellation. These are method/data-flow observations through explicit in-memory catalog and dispatch boundaries, not reproduced application gestures.

## Minimal change

The action first uses the existing `resultsAreDirty` and cancellation predicates. An explicit locator must belong to the current backend. The selected book must then resolve through the original resolver; raw result content IDs are no longer guessed to be book IDs.

For generic providers, the loaded catalog entry must carry the same backend and work key as the selected result. Only after those guards does the unchanged selection/update/`runSearch` sequence run. Native Otzaria continues to require a positive resolved book ID. There is no suspension between validation and mutation.

**Cold catalog limitation:** a cold or unknown generic book is safely refused, with the previous selected books and title filter unchanged and no request dispatched. This patch does not implement cold-book search, catalog loading, a new scope mapper, or a new error/UI flow.

## Actual focused native evidence

Both runs used Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1); Target: arm64-apple-macosx27.0.0 on the actual Mac, strict Swift6 concurrency and warnings-as-errors. No Xcode project, SDK, simulator or Rust build ran.

| Run | Compiler | Native process | Driver | PASS | FAIL | NOT_RUN | Compile/execution seconds |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Original baseline | 0 | 0 | 1 | 10 | 14 | 0 | 6.872316 |
| Candidate | 0 | 0 | 0 | 24 | 0 | 0 | 18.368358 |

The native program emits the assertion report and returns normally so its private-UserDefaults cleanup defer executes. The driver returns nonzero on semantic failures. Both compiler logs are retained. There were no fixture/compilation retries. The **same 24 cases, expectations, driver and fixture bytes** were used before and after.

The original controller `searchInBook`, `resolveBook`, `runSearch`, `runSefariaSearch`, capability/freshness getters, adapter `searchItem/resolveBook`, view-model selection/options methods, original models and reader-destination resolver are compiled from their exact source. The registry's complete original implementation is compiled with **one test-only shared initializer substitution** injecting a unique owned UserDefaults suite and long batching delay; all registry methods and the complete-file inverse are verified. Shared SQLite activation is a fatal boundary and is not exercised.

The original initial generic request mapping is inserted verbatim and its normalized bytes are checked against the unchanged continuation mapping. The fixture captures the constructed request at the engine boundary. It does not run pagination, a provider, database, network, native search engine, UI or whole app. Post-action task/catalog interleavings are outside these 24 controls; no later provider lifetime guarantee is inferred. The cold/canonical and foreign catalog cases exercise the supplied catalog state; they do not claim an observed UI transition or full catalog-loading acceptance.

| Case | Baseline | Candidate |
| --- | --- | --- |
| original_private_registry_negative_stability_and_reverse | PASS | PASS |
| legacy_warm_negative_work_is_scoped | FAIL | PASS |
| embedded_warm_negative_work_is_scoped | FAIL | PASS |
| legacy_cold_negative_never_broadens | PASS | PASS |
| embedded_cold_negative_never_broadens | PASS | PASS |
| legacy_warm_canonical_positive_keeps_scope | PASS | PASS |
| embedded_warm_canonical_positive_keeps_scope | PASS | PASS |
| legacy_cold_canonical_positive_never_broadens | FAIL | PASS |
| embedded_cold_canonical_positive_never_broadens | FAIL | PASS |
| otzaria_current_qualified_positive_keeps_scope | PASS | PASS |
| otzaria_current_native_table_keeps_book_not_content_id | PASS | PASS |
| otzaria_current_legacy_table_keeps_scope | PASS | PASS |
| otzaria_missing_book_must_not_select_content_id | FAIL | PASS |
| foreign_unknown_negative_id_is_refused | PASS | PASS |
| foreign_unresolvable_positive_content_id_is_refused | FAIL | PASS |
| legacy_result_cannot_dispatch_on_embedded | FAIL | PASS |
| legacy_result_cannot_dispatch_on_otzaria | FAIL | PASS |
| otzaria_result_cannot_dispatch_on_legacy | FAIL | PASS |
| changed_backend_generation_before_action_is_refused | FAIL | PASS |
| changed_source_before_action_is_refused | FAIL | PASS |
| changed_query_before_action_is_refused | FAIL | PASS |
| cancelled_results_before_action_are_refused | FAIL | PASS |
| invalidated_results_before_action_are_refused | FAIL | PASS |
| presentation_only_filter_does_not_retire_selection | PASS | PASS |

## Reproduction and source closure

The exact native compiler argv is in each `*-COMMAND.json`. The actual supervised driver argv, original storage plan, live leases, source inputs, binaries and raw output are preserved in `RAW.tar.gz`. The focused driver is:

```text
/opt/homebrew/bin/python3.12 Tests/HQ/search/GlobalSearchBookScopeTests.py
  --repo /Users/m1/builds/otz-integration-search-book-scope-82e3b3e5/source
  --output <new-owned-phase-directory>
  --baseline-ref 4164e16320d9f244875f19dc7652a43c97d86309
  --expected-controller-sha <exact-original-or-candidate-SHA256>
```

Use the original mac-storage plan/workspace lock/lease before any new execution. These two accepted runs need not be repeated merely for documentation or integration.

| Test source | Bytes | SHA256 |
| --- | --- | --- |
| Tests/HQ/search/GlobalSearchBookScopeFixtures.swift | 6735 | 6fec55429cf3c22a674a3b2afc4bb44f7726d97f6ac2f1d3ef7346642b7907ed |
| Tests/HQ/search/GlobalSearchBookScopeControls.swift | 11754 | 364af50950f71131550a3dca6e222de7f2487dc0b9d26499765629e1f4dec72e |
| Tests/HQ/search/GlobalSearchBookScopeTests.py | 10980 | 220ac08e7b59327ab4741fa1b1ea31f13258588c9488393f7b1f0f63643de82f |

- Baseline binary: `30325c4160d3b25e8709476ccd5f279b5fbef7a62da8cb5dc14e09b7412562d3`.
- Candidate binary: `c8a54f50f511cee48ac975d212e6683e584a8bc32840edb25670976cb6109dbe`.
- Independent Reader review: SOURCE REVIEW CLEAR on exact `410cccf80635ab1f04436d8b033c68bf98ca95c86c88cec9cff885f02620665f`, read-only; it adds no native credit.
- RAW: 1340800 bytes, 134 members, SHA256 `06ea846de0802215700eb9571fd400671c41d650a241bbe226c830f75b85d3e5`; every member read back byte-exact.
- Original unified diff is gzip-preserved without modifying its context whitespace. See `PATCH-ENCODING.json`.
- Both 512 MiB native leases closed normally. Source/evidence phases use 64 MiB, with the original shared 4 GiB margin and all live foreign leases counted.
- All raw outputs and the owned module cache remain pinned on Mac2. No original corpus, cache, SDK workspace or user data was removed.

## Acceptance still open

This qualifies the focused original controller/adapter/registry/request-mapping boundary only. Global Search's current integrated application tests, all UI and physical-device requirements, complete cold-book capability and release acceptance remain open. No old engine, v40, SQLite, Library or UI result is re-attributed to this delta.

## Evidence publication note

The first publication attempt stopped before commit/push because the actual swift-driver version output has a trailing space. The unchanged Git whitespace gate correctly rejected the two verbatim text copies. Both logs are now gzip-encoded with exact readback and remain byte-identical in the original RAW archive; no compiler output was rewritten. The original failed publication command, supervisor, lease and output are retained separately. This was not a product/test failure and caused no native rerun.
