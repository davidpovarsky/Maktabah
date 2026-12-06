# Original Otzaria synchronous search cancellation repair

## Problem and change

The full-v40 original bridge run at cc0ee73f6163735a2be2ccdb22c277a6ba80145f passed 32/33 checks: the already-cancelled Swift task still entered synchronous native search and returned a page. That raw failure is retained in ../20261205-otzaria-v40-native.

Only Source/Otzaria/Search/OtzariaSearchEngineBridge.swift changes in product code. Its search method checks Task cancellation before callJSON and again before publishing the returned page, following the existing Zayit cooperative boundary. The common call method, mutators, engine lifecycle, native ABI, Rust source, dependencies and index formats are unchanged. This is not internal interruption of synchronous Rust work.

Bridge SHA: 51ba13a30cf33d7a3c274531a44f2a3eb8098c42614e7ffd5a306e714b805c5e → eeb647f4568672862a1f6c3cd803ce409ca6a9fb4a23e8be2d137d0618a4be03.

## Actual focused before/after

New Tests/HQ/search/OtzariaBridgeCancellationNativeTests.swift compiles whole original production files with the unchanged original OccurrenceSwiftFixtures.swift and the already-built real d5 Rust static library. No native engine substitute or new product test hook is used. The existing OTZARIA_OCCURRENCE_TESTING hook only schedules the original queue barrier.

| Control | Unchanged cc0 bridge | Repaired bridge |
| --- | --- | --- |
| Already-cancelled original task | FAIL | PASS |
| Live task after cancelled search | PASS | PASS |
| Pre-cancelled task while native queue held | FAIL | PASS |
| Original native write/commit contract in cancelled task | PASS | PASS |
| Synchronous caller outside a Swift task | PASS | PASS |
| Closed engine's original error | PASS | PASS |
| Pre-cancelled closed engine rejected before native call | FAIL | PASS |

Before: 4/7, exactly those three cancellation failures. After: 7/7. The blocked-queue control uses explicit semaphores and requires completion before releasing the queue, rather than inferring cancellation from a race. Actual single-run case times were 2.135211s before and 0.000644s after; these observations are not a benchmark.

The unchanged original OtzariaBridgeNativeTests.swift was then compiled against the repaired bridge and run in its existing probe mode on the already-extracted full-v40 index: 3/3 (cancellation, exact d5 and lexical-only declaration). The previous 32 full-mode successes, occurrence/SQL comparison and 150 SQL locators were not replayed or reclassified as new-source full acceptance.

The deterministic controls prove pre-cancellation and preserve adjacent behavior. They do not measure the exact instant of cancellation during a Rust call. The post-call checkpoint is present in the reviewed source; no internal interruption or new full-app acceptance is claimed.

## Exact execution and inputs

Sentinel job job_0ddf0ac44e6e ran on Mac2, 2026-12-05T21:38:49Z–21:40:17Z. The authorized Mac1 route encountered EAGAIN before script/edit execution; direct file transfer remained available. Root authorized the alternate Mac route. The release consumer was not edited.

Local DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer selected exactly the previous compiler: Apple Swift 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1), arm64-apple-macosx27.0.0. No global xcode-select change occurred.

The original d5 static archive was transferred directly from Mac1: 338,793,736 bytes, SHA 72e01529ee4a65bdf772baee4d438d7a42ed0591b03d5e77f50eebdcd6623311, provenance 99d7e0868f2ccdad7db73a327836e09bd6128a8f. No Cargo/Rust/iOS/framework rebuild occurred.

Original fixture SHA 13d6f15c1d7cb39501c653c09679033b22a458c4a43b2561a7006a2a19ec10d8.
Focused gate SHA 5cbc35039048f4561dd0571a0804f4476aa1d000042b727b6a87468e5fc7ed65.
Whole source closure, exact compiler commands, all stdout/stderr and both source snapshots are in the raw packet. Original disposable fixture directories and binaries remain retained at the paths recorded in RESULT.json.

The real original mac-storage lease aa05dfa213ff170dff4edf04 reserved 1GiB, with actual free 60,054,646,784 bytes against 57,982,058,496 bytes total reserved (all observed foreign/SDK leases, root2GiB and original4GiB margin included). It closed after the terminal result. Owned workspace measured 601,960KiB afterward; whole-volume changes are not attributed to this job.

## Review and integration

Product change: one downstream Otzaria Swift file, +5/-1 lines. Added QA: one focused native harness. No upstream Maktabah UI, Vendor, editor, runtime pipeline or lockfile change.

Merge/release owner: root OTZ-INTEGRATION-RELEASE-PRO. Integrate this exact committed change, recalculate the final source closure, and keep original app/UI/signing gates intact. The standalone native repair is not a signed app or TestFlight delivery.
