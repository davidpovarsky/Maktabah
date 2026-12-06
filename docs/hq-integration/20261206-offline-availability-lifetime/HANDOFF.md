# Offline availability refresh retains its source and request owner

## Result and scope

The original shared controller could replace a current installed-book snapshot with an older asynchronous reply. A second failure let a cancelled scheduled task clear its successor's task handle, so a later refresh could not cancel that successor.

The same seventeen focused native cases changed from **10 PASS / 7 FAIL** to **17 PASS / 0 FAIL**, with **183 assertions** in each qualified run. The complete original controller, its NSLock snapshot, its nonisolated read methods and actual NotificationCenter publication are compiled. Provider return values and suspension are controlled boundaries, not real providers or an installed corpus.

This is a next-wave change above `482aa198780c4c98e5e9c7eb228cb84391c6b6c0`. The frozen first application consumer is not modified. No SQL, real provider, installation/removal, UI, simulator, full-app, v40 or performance acceptance is inferred.

## Source and ownership

- Mac2 checkout: `/Users/m1/builds/otz-integration-offline-availability-lifetime-82e3b3e5/source`
- Branch: `otz/integration-offline-availability-lifetime-82e3b3e5`
- Parent: `482aa198780c4c98e5e9c7eb228cb84391c6b6c0`
- Sole product file: `Source/LibraryBackend/LibraryOfflineAvailabilityController.swift`
- Before: 3,448 bytes, SHA256 `a72820e02a483addaf982009824603661b5abb3a680a927fb448506fa1f4f8f0`
- After: 4,065 bytes, SHA256 `2033085393d3f3482d9f74707ff237f19dcedcba316033b1bba1ff1aa15c07d6`
- `PRODUCT-INVERSE.json` verifies complete byte-for-byte restoration through five inverse replacements. No other product file changed.
- Root authorized the sole controller and private harness after a causal baseline. All work, compilation and Git publication occurred on Mac2.

## Causal path

The shared controller is called by the existing LibraryViewModel load path and by completed bulk book installations. OfflineLibraryManagementView also refreshes it after its original operations. These are direct `await refresh()` calls. Such direct refreshes are not represented by the original `refreshTask` property.

The source witness is not hypothetical: the Embedded provider's original `installedWorkKeys()` awaits package preparation and then the `downloads.installed` RPC. The Legacy implementation is an actor method. Both permit another MainActor caller to begin a refresh before the older caller receives its result. This matrix does not invoke either actual provider.

In the baseline, the second call first accepted keys `["B"]`. The older reply then replaced the real controller fields and NSLock snapshot with `["A"]`, and posted a second notification. Both Legacy and Embedded cases reproduced this.

The scheduled case demonstrates a separate causal chain: A is held, B cancels A and is held, A returns and clears the shared task handle, then C cannot cancel B. C accepts `["C"]`; B later publishes `["B"]`. The baseline records both `ownerRetainedAfterOldCompletion=false` and `middleTaskCancelled=false`.

A backend-name-only guard also admits an old reply after a same-backend resource generation change or a backend A→B→A transition. The fixtures use the original coordinator generation publication and ResourceWitness statements, with a private registration container. They do not claim execution of the complete production coordinator or backend lifecycle.

## Minimal product change

A private refresh generation is advanced synchronously in each existing entry point, `refresh()` and `scheduleRefresh()`, before their first suspension.

The existing `performRefresh` receives that generation. It rejects a cancelled or retired request before acquiring its provider, then captures the original coordinator backend and generation. After the original provider await, cancellation, request ownership and source identity are checked together in the same MainActor turn as the original state/snapshot/notification writes.

The scheduled closure clears `refreshTask` only while its own generation is still current. A terminated predecessor therefore cannot erase a live successor or defeat the next original cancellation.

The NSLock snapshot implementation, provider calls, snapshot assignments, notifications, reset method and valid unsupported-provider behavior remain original. There is no new installer, cache, provider, retry path, scheduler or UI state. A direct caller still awaits the original provider operation; the fix suppresses a retired reply rather than claiming interruption of work inside a provider. A previously accepted snapshot remains until an original reset or a valid current refresh replaces it.

## Native runs

All times are UTC on 2026-12-06.

| Phase | Job | Time | Compiler / native process / driver | Result |
| --- | --- | --- | --- | --- |
| Baseline01 | job_24162d1ebc8c | 02:46:27.203983–02:46:32.134554 | 1 / NOT_RUN / 1 | 17 NOT_RUN |
| Baseline02 | job_44f4498f139d | 02:51:18.024594–02:51:21.205823 | 0 / 0 / 1 | 10 PASS, 7 FAIL, 183 assertions |
| Candidate01 | job_d6f82fa5dd17 | 02:52:18.579824–02:52:22.935640 | 0 / 0 / 0 | 17 PASS, 0 FAIL, 183 assertions |

Baseline01 is an unqualified fixture compilation failure: the extracted original OfflineWorkProviding protocol referenced OfflineInstallProgress, whose original declaration had not been included. Baseline02 adds only that exact existing struct from LibraryBackendProtocols.swift. The product and the seventeen cases/assertions were unchanged. The failed compiler stderr, first driver, generated sources and admission/closed lease are retained.

Qualified baseline02 and candidate01 use identical fixture, controls and driver bytes. The driver independently checks all original dependencies against parent 482aa and records exact excerpts and generated-source hashes. No production method is replaced, and no test-only scheduling mutation is inserted in the product. A private appended extension constructs an isolated instance and observes existing fields/task/snapshot.

Toolchain: Apple Swift 6.4, swiftlang-6.4.0.34.1, clang-2100.3.34.1, arm64-apple-macosx27.0.0. The local DEVELOPER_DIR selects the existing Xcode27.0; no global selection was changed. Compile and native execution elapsed 2.280 seconds before and 3.076 seconds after. Those times are diagnostic only.

Baseline binary SHA256: `8beb884f533836dde4e88e19a9ac9fcd9522d1b5a37652458fab5f9f3ee97094`

Candidate binary SHA256: `7ec651bf7ffde9fa4d10a51728409af48a2dffec26305766f400fcab68695b80`

## Seventeen cases

| Cases | Original result | Fixed result |
| --- | --- | --- |
| Current Embedded, current Legacy, unsupported native provider | 3 PASS | 3 PASS |
| Two direct replies, Legacy and Embedded | 2 FAIL | 2 PASS |
| Scheduled successor after an unowned direct reply | FAIL | PASS |
| Direct refresh cancels a scheduled predecessor | PASS | PASS |
| Old scheduled cleanup, live successor handle and next cancellation | FAIL | PASS |
| Cancelled direct reply and changed backend | 2 PASS | 2 PASS |
| Same-backend resource generation and backend ABA | 2 FAIL | 2 PASS |
| Backend reset to a new backend | PASS | PASS |
| Backend reset ABA keeps latest snapshot | FAIL | PASS |
| Valid empty refresh, current scheduled completion, cancelled scheduled predecessor | 3 PASS | 3 PASS |

All owned provider continuations are released and all captured task completions are awaited. The oracle reads the controller's actual snapshot and counts actual NotificationCenter posts. It checks that a newer accepted snapshot survives old completion, that valid empty data clears old keys, and that an old cleanup cannot prevent the next cancellation.

## Test sources

- `Tests/HQ/library/LibraryOfflineAvailabilityLifetimeFixtures.swift`: 3,714 bytes; SHA256 `773e9161e9bd7f669a0bd87b067039b395a879232e52fb455a7ac51db7bdc995`.
- `Tests/HQ/library/LibraryOfflineAvailabilityLifetimeControls.swift`: 12,268 bytes; SHA256 `9df8771832e345ee2268a4ea3ea764c6cf2b74f4107e7ef51797c02d2c490e41`.
- `Tests/HQ/library/LibraryOfflineAvailabilityLifetimeTests.py`: 10,817 bytes; SHA256 `1496cb07c66653b4b418afbdfae3f46ab0024aff1956ec6ffdc8fa29685cf143`.

Run the focused driver only when a relevant source change requires it:

```text
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
/opt/homebrew/bin/python3.12 Tests/HQ/library/LibraryOfflineAvailabilityLifetimeTests.py \
  --repo /Users/m1/builds/otz-integration-offline-availability-lifetime-82e3b3e5/source \
  --output <new-owned-output-directory> \
  --expected-product-sha 2033085393d3f3482d9f74707ff237f19dcedcba316033b1bba1ff1aa15c07d6
```

The recorded supervisors perform the unchanged original mac-storage plan, workspace lock, live lease accounting and 4GiB shared margin before invoking this command. Each native phase reserved 512MiB and closed its real lease at termination. The workspace is pinned using the original retention markers.

## Durable evidence and remaining acceptance

The raw archive includes all three attempts, exact original inputs, generated sources, binaries, compiler/native logs, original capacity receipts and fixture correction. Its member manifest is checked by reading every archived byte back. Raw compiler-version whitespace and unified diff context are stored losslessly in gzip files; the unchanged Git whitespace check still passes.

The full task remains open until application-level QA. The accepted v40 database/search/installation evidence is preserved and was not repeated. This handoff does not claim that the real Legacy or Embedded provider can be cancelled internally, nor that files are installed or deleted by these tests. Provider methods other than installedWorkKeys are fail-fast boundaries and are never called.

The independent source-review status is recorded separately in INDEPENDENT-REVIEW.json. Source review is not additional runtime acceptance.
