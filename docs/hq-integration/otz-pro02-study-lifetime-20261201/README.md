# Study selection publication lifetime — OTZ-PRO-02

## Delivered change

Only product file Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotatedText.swift changes. Source SHA-256: 8f34eecbfa2b3a2bc0c8140ed3a66b84018eb9a83cf0c9ea09d62a8ada4a24c4. Base: 2b12e74c0886ec939f812652ec38699ed3a73004.

An action now belongs to one qualified Reader publication. Activation captures the existing loaded ReaderContentRequestToken once. Validation checks that same Reader, captured token, original coordinator ownership, qualified publication, canonical context, backend generation, content identity and exact text bytes. Failed validation permanently retires the lifetime. A later equal-text edition cannot reactivate it.

Harmless refreshes retain the same lifetime. A real source/publication change creates a new instance. All text callbacks capture that instance. The existing native text block's SwiftUI identity uses the instance identity, preventing a retained UIKit annotation menu from acquiring a new coordinator parent after identical-text publication. Annotation editor state retains its original owner too. The original renderer, annotation operations, sharing, Mini Apps and Study chat calls remain in place.

No locator, context/selection DTO, persistent annotation envelope, provider, content service, navigation implementation or global counter changes. Legacy readers without a backend locator retain their supported path.

## Integration dependency

Integrate edition commit 7418804067d5b8824e4d7d4b9fdcd54c51a76804 first. Required ReaderViewModel members are loadedBackendContentToken and hasCurrentBackendContent, alongside the existing contentLoadCoordinator.canApplyContent API.

Reviewed Reader source SHA-256: 12b165951042d9ea72284a1851ce2763e60de0d92e1bdbbc287f83364e4f7d57. Its readiness binds loaded state, selected/loaded edition tuple, retained raw body, book, section and the active original token. This branch does not duplicate that code.

Read-only review found the final Study controller's deterministic ordered title/language key and current/published tokens compatible with this repair. Source-version partitioning stays in the graph cache key; commentary target versions and original providers stay unchanged. The existing presentation index is preserved. Source-mode publication uses the same original token and retention contract.

## Actual focused result

google-02/RESULT.json SHA-256: 64ad4c99e43bbeaa7c7152daf9812ecdb0bd6209dfac8967b267f0cddc874b37.

| Variant | Behavioral controls | Passed | Failed |
| --- | ---: | ---: | ---: |
| Original production lifetime and guards | 43 | 19 | 24 |
| Revised production lifetime and guards | 43 | 43 | 0 |

Both variants compile exact extracted production method bodies with the unchanged original ReaderContentLoadCoordinator, request/token types, canonical models and range/context functions. INPUTS.json records complete source and exact method hashes. The runner obtains the original production file from the pinned Git object and verifies its complete SHA-256 before extracting methods.

The existing Google Cloud x86_64 Swift 6.4.3 compiler ran with -j1, Swift 6, complete strict concurrency and optimization. Compile exit 0, empty stdout/stderr, 24.991 seconds. Executable exit 0, 0.017 seconds. These are harness times, not Reader performance measurements.

Controls cover identical-body A-to-B-to-A with and without intermediate UI observation; stale annotation/selection actions; pending, failed and recovered publication; source-mode token replacement; observed readiness loss; permanent retirement; old callbacks after fresh activation; new current actions; generation/text/backend rejection; independent Reader ownership; harmless/legacy refreshes. Original failures are 24 control outcomes around the same lifetime gap, not 24 independent product defects.

Eight separate static wiring checks cover captured owners, native block identity, editor retention and listeners. They are explicitly static and are not counted among the 43 runtime controls.

## Preserved first attempt

google-01/RESULT.json remains FAIL, SHA-256 5db09f0698d232ac261057a26c46c8afe08cb09a32d5a737453969a5cc31f05b.

That run compiled and candidate passed 43/43. The harness captured A's custom selection before an independent refresh probe; original refresh changed its ID and masked a required baseline failure. The corrected harness captures A after that probe. Only this test setup changed before the second run; product bytes stayed identical. The first harness snapshot, receipt and raw logs are retained without relabeling.

## Boundaries and native follow-up

The test carrier supplies narrow Reader publication, BackendCoordinator state, annotation error and callback boundaries. It calls actual source-extracted Lifetime, currentness, validation and candidate refresh functions, with the real original token issuer/invalidator. It does not instantiate SwiftUI, UIKit, the app or content providers.

Parent OTZ-PRO-02 owns integration and Apple execution. Pending acceptance:

1. Typecheck this actual product file with the edition Reader APIs and original native dependencies.
2. In the original app, exercise retained annotation menus, editor save/delete, selection actions and source-mode/edition changes. Include identical-body A-to-B-to-A, pending/failing load, fresh action after recovery and harmless layout rerender.
3. Confirm SwiftUI identity changes retire the old native coordinator while current selections remain usable.
4. Carry final native/app and release acceptance to OTZ-PRO-03.

Historical receipt Tests/HQ/study-layout/receipts-ui22-6859735/apple-ui-typecheck.json, SHA-256 49f6f607522df73661e9aa68c6cc454649338cea8d9d54d9a7b96b6911248ce7, covers 37 original UI TEST-target sources. It is not product-file compile evidence.

No Mac job, app build, native execution, push, historical 79/79 gate, historical 1447 planner suite or previous graph benchmark was run here.

## Reproduction and rollback

Tests/HQ/otz-pro02-study-lifetime-20261201/run.py accepts --swiftc and a new --out directory, refusing to overwrite an existing run. Exact commands are in RESULT.json. Reuse this evidence while relevant code, dependencies and environment are unchanged.

Rollback reverts the single product-file edit. No migration or persistent data change needs reversing.
