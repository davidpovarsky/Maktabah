# Original generic library publication — source/generation return-hop repair

## Outcome and scope

The same **15 controls / 110 assertions** produced **9 PASS / 6 FAIL** on the original source and **15 PASS / 0 FAIL** on the candidate. Both qualified runs compiled and exited their native executable normally. The six failures establish a source-publication race in the generic LibraryDataManager branch. They do not establish a remote catalog, database, UI or complete application result.

This is a separate next-wave handoff above `daa5d4cba5ef993d005b572252cb6f053c22c259`, branch `otz/integration-library-generic-lifetime-82e3b3e5`. The first-release consumer is not a write target. All source, compilation, native execution, Git and evidence preparation happened directly on Scaleway Mac2. No accepted full-v40, engine, SQLite, SDK or app campaign was replayed.

Owned workspace:

`/Users/m1/builds/otz-integration-library-generic-lifetime-82e3b3e5/source`

Sole product path:

`Source/Features/Library/Database/LibraryDataManager.swift`

| Input | Bytes | SHA256 |
| --- | ---: | --- |
| Baseline product, daa5 | 47,964 | `047687d9a927aa96307ad11ffaa79c461fc2567c35ff0525e69a160377639ef0` |
| Candidate product | 48,042 | `9881fd3c009e728259f88fa0f841ac24748f9592a197daafaa809fe61d9975b4` |
| Bytes outside the one changed block | 46,976 | `e67ca75bc944c0e3c59011a9666bc2995dfdf8f15e25989c2160cbf9ebaa8b76` |

The whole-file inverse is exact. The native publication blocks accepted in daa5 are unchanged, as are the generic adapter, providers, coordinator, reset/reload methods, public APIs, model types and original loadingTask cleanup.

## Actual cause and minimal change

The original generic branch obtains its catalog from the MainActor adapter. It then computes `contextIsCurrent` in a separate `await MainActor.run`, returns to the nonisolated loading task, and only then enters the state Mutex to publish the catalog.

The original coordinator commits backend/generation synchronously. The actual Library observer schedules the reset/reload in a later Task. A coordinator publication, or an original same-backend resource-generation change, can therefore occur after the validation closure has returned but before the old loading task writes its state. The loadGeneration guard cannot reject this interval before a new manager load or reset has advanced that manager's own epoch.

The qualified baseline holds precisely the queued return job after the context check. In every failing case its executor reports **enqueued 5, executed 4, queued 1**. The catalog is still empty before retirement. After the current coordinator changes, the original continuation writes `generic-A`, the old backend/generation tags and `isDataLoaded = true`. Example: current coordinator is `sefariaEmbedded / 106`, while the newly published manager state is `sefaria / 105`.

The candidate keeps the same catalog assignments and loadGeneration guard, but places the Mutex publication **inside the same MainActor.run** as the cancellation/backend/generation check. No await separates that check from the write. The existing cleanup remains guarded by the original manager epoch and cannot release a newer loadingTask.

A catalog already published while its source was current may remain until the original observer resets it. The oracle deliberately allows that state. It forbids a **new** publication after retirement. In the candidate's held-return observation, publication has already happened before the switch; the resumed job only performs the original cleanup. No change was made to the oracle between baseline and candidate.

## Test scheduling and the retained unsuccessful attempt

The product methods are extracted from the exact source. The private owner/state, Mutex, loadData control flow, reload/reset behavior, source-generation checks and original coordinator publication/resource-witness statements are exercised.

There is one explicit **test-only initializer adaptation** in the generated harness:

`let newTask = Task { [self] in`

becomes:

`let newTask = Task(executorPreference: FixtureExecutorContext.current) { [self] in`

Only the executor preference is selected. The owner closure body and all original await boundaries remain unchanged. The source file in the product does not contain this adaptation. The caller supplies the executor through a private TaskLocal, and the harness uses public Swift TaskExecutor/UnownedJob APIs to run real runtime jobs one at a time. It does not add a product await, mutate a coordinator getter or replace the product Mutex.

Why this is explicit: the initial baseline01 tried controlling only the outer caller. Swift's original SE-0417 contract does not propagate that preference to an unstructured Task. Its native executable consequently timed out waiting for a job it did not own. That attempt is **unqualified fixture failure**, not a product RED and not partial acceptance. The compiler logs, generated input, binary, supervisor, 40-second TimeoutExpired traceback and original test revision are retained. That first driver did not persist subprocess buffers on TimeoutExpired; no aggregate result exists and no pass count is inferred. The corrected driver preserves buffers for any subsequent timeout.

Primary semantics reference:

https://github.com/swiftlang/swift-evolution/blob/main/proposals/0417-task-executor-preference.md

The actual installed SDK declaration is bound separately:

`/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/lib/swift/_Concurrency.swiftmodule/arm64e-apple-macos.swiftinterface`

SHA256 `eae690c16125f9e38a983ae9570b6be61b1fe0125fc44a1afbea665ea8963b19`.

The task-executor adaptation, driver, dependencies, 15 cases and all 110 expectations are identical in qualified baseline02 and candidate01. The acquisition of generic data and presentation data objects are declared doubles. The native database/metadata/cache boundary types link the extracted source but are not called by this matrix. The actual adapter and observer are preserved as source witnesses, not claimed as exercised UI/provider integrations.

## Results

| Scenario | Original daa5 | Candidate |
| --- | --- | --- |
| Current Legacy and Embedded catalogs | PASS, both | PASS, both |
| Same-source loaded catalog reuse | PASS | PASS |
| Cancelled UI waiter preserves the shared generic load | PASS | PASS |
| Legacy → Embedded after context check | FAIL | PASS |
| Embedded → Legacy after context check | FAIL | PASS |
| Legacy → native backend after context check | FAIL | PASS |
| Same-backend resource generation, Legacy and Embedded | FAIL, both | PASS, both |
| Legacy → Embedded → Legacy generation change | FAIL | PASS |
| Backend switch before context check | PASS | PASS |
| Reset after context check | PASS | PASS |
| New-backend successor survives old completion | PASS | PASS |
| Same-source reload survives old completion | PASS | PASS |
| Original generic-provider error releases loading owner | PASS | PASS |

| Phase | Sentinel job | Result |
| --- | --- | --- |
| Isolated source preparation | `job_2022b1648c6a` | 2026-12-06 02:26:14 UTC, exit 0; daa5 unchanged |
| Initial fixture attempt | `job_bfa87948b117` | 02:29:13 UTC, exit 1; unqualified runtime timeout |
| Qualified baseline02 | `job_b698063cddd1` | 02:31:27 UTC; compile 0, native 0, driver 1; 9/15 |
| Candidate01 | `job_bfb09cb00fd6` | 02:32:42 UTC; compile 0, native 0, driver 0; 15/15 |

Qualified baseline binary SHA256:

`384b533010fc4adc7832fa9f4141b62cacebc01127bc7c75c9448fe197180d98`

Candidate binary SHA256:

`92aba8fb27310062040e07e5a87ff2c6a63c05e05400ccdcc021e96290c43743`

The command and compiler version are saved verbatim. Each native supervisor used the original mac-storage plan, exclusive workspace lock and an actual 512 MiB lease, counted live peer leases and the shared 4 GiB margin, then closed its own lease on termination. Qualified baseline free space was 15,124,033,536 bytes; candidate free space was 14,277,881,856 bytes. Neither admission observed a live foreign lease at that instant. Earlier expired HQ or SDK reservations were not counted again. There was no cleanup.

## Source and evidence custody

New tests:

- `Tests/HQ/library/LibraryGenericLifetimeFixtures.swift`: 9,037 bytes; SHA256 `ae951d96df336fc7ca551b1227ed608dddcf692214aeb4fd823b7d809850fffb`.
- `Tests/HQ/library/LibraryGenericLifetimeControls.swift`: 11,859 bytes; SHA256 `3ed5565b3f3034ab4ae3207c6ed17d2170cc0ddd180826bec62e4ce368d9425f`.
- `Tests/HQ/library/LibraryGenericLifetimeTests.py`: SHA256 `b9e07825f6f6eaf3713ddefd330e0357866af0b1334e6d4910c3748a14c4feb4`.

`RAW-MANIFEST.json` binds every retained archive member and its verified readback. RAW includes preparation, the failed first attempt, both qualified executions, source snapshots, binaries, exact supervisors, commands, capacity/lease receipts and test revisions. Only the reproducible module cache stays outside the archive on the pinned Mac. Exact patches and compiler-version text are losslessly gzip-encoded to preserve whitespace under the unchanged Git whitespace check.

Independent source review, if completed before publication, is recorded separately. It does not confer native execution credit.

Remaining gates: real catalog providers/SQL/network, actual application UI and performance, complete backend-switch journeys and first-release acceptance remain with their original application gates. No such result is inferred from these 15 controls.
