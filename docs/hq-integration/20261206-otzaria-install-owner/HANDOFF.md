# Otzaria managed-install owner and current-source publication

## Result and exact scope

The original `installManagedArtifactAndWait` entrypoint now rejects a second local installation before it can alter the active owner's flags or status generation. An installation that finishes for a retired library still invalidates the repository cache of the path actually changed, but cannot publish readiness or an error for the current library.

This is next-wave component work, based on `04eb8a7d1799236ccd5e3316e537c4c7cc4f32af`. It does not alter the first release consumer, engines, original installer/service, rebuildIndex, installPrebuiltIndex, database data, SDKs or project settings. Root decides integration.

- Branch: `otz/integration-otzaria-install-owner-82e3b3e5`.
- Mac2 workspace: `/Users/m1/builds/otz-integration-otzaria-install-owner-82e3b3e5/source`.
- Asana: https://app.asana.com/0/1219602719070493/1220539645638524
- Sole product: `Source/Otzaria/Search/OtzariaTextSearchViewModel.swift`.
- Before: `96d58901102745b00ef364bf49d94b701542a0120100625ceecf928c38f9ea8d`, 33,234 bytes.
- After: `b7ffeb85ebcb013c4e2a1bfebdc953a9de23cfd8092095ce330cf3dae43e2781`, 34,297 bytes.
- All 31,572 bytes outside the changed method are unchanged. The complete inverse restores the baseline file; outside-method SHA `e18de0db391672262c76940fa35a63898c1cab47e8bb1bcd256602b41e8a5060`.

## Real caller and causal failure

The original `SearchDataView` repair button calls `Task { _ = await otzaria.installManagedArtifactAndWait() }` without an active-install disable condition. The independent install-missing action uses the same entrypoint. The actual App bridge is `Source/Otzaria/App/OtzariaAppContainer.swift`, whose database path reads the original shared access controller; the separate verification bridge was not used.

The service itself was correct: its original actor checks `installTask == nil`, retains a single Task, cancels that owned Task through its original cancellation handler, and releases it with its original defer. Baseline observations show the second same-model call receiving operationInProgress while the first service Task remains held. The second call nevertheless changed statusGeneration from 1 to 2, cleared both flags, and published a failure. A later successful first completion could still carry that unrelated busy error.

Five further controls used the original selection publication/observation and revision logic to retire a captured selection after the install await: A→B, clear, A→B→A, same-path republication, and failure after replacement. The old entrypoint published old readiness/error/details into that retired selection.

## Product changes

The busy guard is first, before statusGeneration and all flags. After acquiring the local operation, the method captures the original SelectionObservation, process-fixed profile, path and generation.

Queued progress requires the captured source, current generation and a live local installation flag. Success always performs the original `repository.invalidate(databasePath: path)` before the current-source publication check. Error publication uses the same captured identity. The defer belongs only to a call that acquired the flags; a rejected busy call cannot register it. It releases that call's flags on every terminal path, including source retirement. It invalidates retired readiness and clears the stale error only when its generation still owns that state.

The historical rebuildIndex/installPrebuiltIndex entrypoints are unchanged and are not claimed to receive new cross-entry serialization. This patch does not prove that broader interleaving behavior.

## Actual baseline and candidate

| Run | Time (UTC) | Compile / runtime | Cases | Assertions |
| --- | --- | --- | --- | --- |
| baseline01, job_2dcb62c7709b | 2026-12-06 03:23:08–03:23:11 | 0 / 0 | 9 PASS, 8 FAIL, 0 SKIP, 0 NOT_RUN | 183 |
| candidate01, job_d15d49e3a58b | 2026-12-06 03:25:48–03:25:50 | 0 / 0 | 17 PASS, 0 FAIL, 0 SKIP, 0 NOT_RUN | 183 |

The baseline driver exit is 1 because the eight assertions groups fail; neither run has a compiler or fixture failure. The two runs use byte-identical test sources, driver and nonproduct source inputs. Their binaries are retained:
- Baseline: `e63cfb1dc2b34323d4a35d56376d95db07582c16f9e9e6d0ae85a0d58adbf2b4`.
- Candidate: `9f2e83f5cdec219269f60c70977150d3d7b9f0995cd7d9dd2d4c42be7d6de32b`.

The 17 cases cover existing readiness, missing source, success, error, cancellation before service entry and while held, three same-model busy successors, separate-view shared-service rejection, retry, five selection retirement outcomes, and all four original current progress stages. The original service remained single-owner and released its Task in all cases.

Compiler: Apple Swift 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1), arm64-apple-macosx27.0.0, with local `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. No global Xcode setting changed. Strict concurrency and warnings-as-errors were enabled. Exact commands, versions, output, inputs and closed storage leases are retained.

## Acceptance boundary

The driver extracts the complete original public service install/cancel owner logic and the complete VM entrypoint, along with the original selection observation/publication, bridge getters, fingerprint function and original value types. It executes real Foundation, Combine and NSLock behavior.

The physical `performInstall` boundary is an owned continuation which invokes the original validateContext closure before and after the controlled await. It does not download, extract or activate an index. Repository invalidation is observed, not an engine run. buildInfoDetail and bookmark persistence are declared boundaries. The original currentFingerprint reads only tiny newly created private files explicitly marked non-SQLite; they are not corpus copies or installed databases. Source publication is the original in-memory mechanism after a declared picker/bookmark admission boundary.

No test changes a process profile at runtime, installs a library, exercises the UI, accepts an SDK, reads the v40 corpus or gives complete application acceptance. The previously accepted native engine and v40 campaigns were not repeated. Current progress is tested directly; broader service, storage and cross-entry operations retain their separate gates.

## Review, custody and resources

Reader performed a source-only review of the actual method and lifetime callers: SOURCE REVIEW CLEAR on the exact after SHA. No independent 17-case rerun or extra native acceptance is attributed to that review. The caveat about separate historical rebuild/prebuilt entrypoints is recorded in INDEPENDENT-REVIEW.json.

Each run acquired the original mac-storage workspace lock and a 512 MiB lease after checking live peer leases and a shared 4 GiB margin. Baseline observed 8,010,530,816 free bytes; candidate observed 8,525,303,808. Both observed no live peers and closed their leases. No simulator, SDK build, engine build or other owner's cache was used.

RAW.tar.gz includes the failed baseline, candidate binaries, generated original-source excerpts, complete copied source inputs, exact drivers, controls, supervisors and their terminal receipts. RAW-MANIFEST.json verifies every member and the compressed archive by SHA/readback. The compiler module cache remains pinned separately and is excluded from archival qualification; it is reproducible from the recorded commands. PRODUCT.patch.gz is a lossless encoding of the actual diff, preserving unified-diff whitespace under the unchanged Git whitespace gate.

The branch is committed with [skip ci], pushed normally and read back. No root/shared merge, automatic build, TestFlight upload or parent-task completion is performed by this handoff.
