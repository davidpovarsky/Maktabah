# Original launch recovery owns its complete asynchronous phase

## Result

The whole original OtzariaBootstrapAdapter.swift reproduced three coordination defects at parent 0c610183666d03bcad57acffd90123da9cbf04de. The unchanged baseline passed 7/10 focused controls; the three-line product change passed 10/10 with the identical fixtures, case names and Apple Swift compiler. This is an adapter ownership proof using explicit recovery, service, storage-shape and bridge boundaries. It is not new SQLite, installer, production-corpus, UI, signed-app or TestFlight acceptance.

Scope: parent regression task https://app.asana.com/0/0/1220539630830553/f/ and Books Updates/data safety https://app.asana.com/0/0/1220539610434045/f/. Those tasks remain open for their actual application/device and provider-contract requirements.

## Root cause and exact fix

restoreForAppLaunch checked the original installationInProgress flag before awaiting detached recovery, but did not acquire it. MainActor reentrancy therefore allowed another restore, external-source import or managed-install request to enter its original operation boundary before the first recovery phase completed.

The only product change adds ownership acquisition and defer release immediately after the existing busy guard:

```swift
if installationInProgress { return OtzariaMaktabahBridge.shared.isEnabled }
// Keep the original owner through detached recovery and activation.
installationInProgress = true
defer { installationInProgress = false }
```

The original recovery, activation, manifest completion, engine close and rollback body is byte-identical after removing these three added lines. The flag was already the adapter's MainActor owner for managed installation and external import. No new installer, lock, engine, callback seam or public API is introduced.

The busy restore path still returns the current bridge isEnabled snapshot using its existing behavior; it does not await the owning phase or claim that a full scene has refreshed. Existing parent-cancellation behavior is preserved: detached recovery completes, then the owner is released. The change does not insert cancellation into a filesystem commit.

## Actual before and after

| Focused control | Original source | Candidate |
| --- | --- | --- |
| Second scene cannot enter a live recovery | FAIL: two recovery entries before release | PASS: one entry |
| External import rejected during recovery | FAIL: entered bridge boundary | PASS: original busy guard rejected before entry |
| Managed installation rejected before preparation | FAIL: entered prepare boundary | PASS: rejected before entry |
| Disabled normal restore releases owner | PASS | PASS |
| Enabled normal restore completes once and releases owner | PASS | PASS |
| Recovery error propagates and releases owner | PASS | PASS |
| Parent cancellation preserves original recovery completion and releases owner | PASS | PASS |
| Interrupted promotion activation succeeds and releases owner | PASS | PASS |
| Failed activation preserves reset/close/rollback/restore order and releases owner | PASS | PASS |
| Existing active installation continues to exclude scene recovery | PASS | PASS |

The first recovery entry is deliberately held behind an explicit semaphore, with an AsyncStream entry signal. A second call is issued only after that signal. This is a controlled interleaving, not a timing-sensitive sleep inference. Each named control runs in its own process so the original private static ownership flag is never reset by a test-only hook. Every boundary event and exit status is retained.

Baseline job job_11cc9c58867d: 2026-12-05 23:11:37–23:11:40 UTC, compile exit0, 7 PASS/3 FAIL/0 NOT_RUN/0 SKIP. Original report elapsed 3.036904084s.

Candidate job job_8a23f507cd7a: 2026-12-05 23:14:39–23:14:43 UTC, compile exit0, 10 PASS/0 FAIL/0 NOT_RUN/0 SKIP. Report elapsed 2.887932375s. These single observations are not a performance benchmark.

Both runs used local DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer, Apple Swift 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1), arm64-apple-macosx27.0.0, Swift 6 complete strict concurrency and warnings as errors. No global Xcode selection changed.

## Source closure and real-helper review

- Sole product path: Source/Otzaria/Bootstrap/OtzariaBootstrapAdapter.swift.
- Before SHA-256: e0230dad1b2346ab1b172794a1f729ac6a6a1f6ff732f478739948e7dae088e4.
- After SHA-256: 423a59d047c224cb7b3c0aa1335d919bb6b5d976a660400500c82918591dc72d.
- Fixtures: Tests/HQ/updates/BootstrapRestoreOwnershipFixtures.swift, SHA 84d0e8d7c8485b3fd80117a0c1ba00cb019310e8578dc9eb471d3a27200c5afb.
- Controls: Tests/HQ/updates/BootstrapRestoreOwnershipControls.swift, SHA 322aa5b92c4527a109217dd2dd0f9248def846e09e03d8f7a8ebdeaf09d364c8.
- Driver: Tests/HQ/updates/run_bootstrap_restore_ownership.py, SHA d40dd897f5aa5b7bfdb4f7c2f7f0ddad44cc96e91c9c694cb529e2a3f23b23f1.

The actual original bridge is defined in Source/Otzaria/App/OtzariaAppContainer.swift, SHA e3d154fa6f62f20639b7f9cb06418212404cd0962c55c1049daecba9db171e3b. Its restore, activate, reset and import helpers use the existing bridge/storage ownership and do not call OtzariaBootstrapAdapter or its private flag. The new adapter ownership therefore does not recursively re-enter its own busy guard. The complete original helper source is retained as a read-only review input; it is not compiled by these controls or modified.

The real bridge and installers have their own locks and admission checks. These controls prove prevention of overlapping adapter phases; they do not prove that the old source corrupted a database, bypassed those independent checks, or overlapped two SQL writes. Controlled marker bytes in the interrupted-promotion cases exercise the adapter's branch and call order, not genuine SQLite/manifest validity. Existing real v40 and rollback receipts remain scoped to their original sources.

## Isolation, storage and preserved failures

Work was performed on Scaleway Mac2 at /Users/m1/builds/otz-integration-library-recovery-owner-82e3b3e5/source-remote. Mac1 intermittently rejected spawning before execution with EAGAIN. No Google development, SDK change, editor change, release-consumer write, simulator, engine build, production extraction or prior full-oracle replay occurred.

The initial shared clone from an existing partial donor failed before checkout because an unfetched promisor object was unavailable; the exact stderr and closed failed lease are retained. The successful fallback was the original GitHub shallow blob-filtered clone of the published 0c610 branch. No donor object store, protection or source was repaired or rewritten.

Source preparation used a 64 MiB budget. The two Swift phases each used the original mac-storage plan, exclusive workspace lock and real PID/child-PID lease with 512 MiB incremental budget, all observed live peer leases and the original 4 GiB shared margin. Each terminal lease was closed. Local .storage-pin and .fleet-preserve retain this workspace until coordinated phase close; they do not create a continuing compiler budget reservation.

Runtime controls deny network and writes to the shared validation, SDK and root-release trees. All disposable marker bytes and generated outputs remain inside this owned workspace. The complete before/after source, native executables, exact commands, original compiler output, entry-event traces, source preparation failures, admissions and closed leases are retained in the packet. Compiler module caches are intentionally excluded from the small evidence packet and remain in the pinned workspace.

## Integration boundary

Only the exact three-line adapter delta and its focused regression/evidence are offered for integration by OTZ-INTEGRATION-RELEASE-PRO. Source freeze, native application launch/upgrade/user-data checks and release acceptance remain owned by the coordinator. The first TestFlight candidate need not wait for any unrelated future feature.

Evidence packet: 240301 bytes, 108 exact members, SHA-256 6ba0813276ec88e49814d1e0921a413c55a9e0e4553eb25133dcbde909ce93b2. Archive members were read back and checked against RAW-MANIFEST.json before publication.
