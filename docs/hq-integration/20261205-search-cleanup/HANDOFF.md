# Original Otzaria index cleanup after activation

## Result and scope

Fix the existing file publication transaction in Source/Otzaria/Search/Distribution/OtzariaSearchArtifactInstaller.swift. A failed cleanup of the previous directory must preserve the successfully activated current index. No engine, alternate installer, ABI, dependency pin, SDK, app consumer, runtime runner, project or signing change.

Base: d4595a7ed552ac662747860b52c726134eee2c48.
Branch: otz/integration-search-cleanup-82e3b3e5.
Owned Mac2 checkout: /Users/m1/builds/otz-integration-search-cleanup-82e3b3e5/source.
Original product: 20,469 bytes, SHA256 147f10ec773f5160d1e8c437a7bf631d714bc92a7e4f004a21b1f07d8cebd8df.
Candidate product: 20,874 bytes, SHA256 a6e0a9e47e9de098292b4bb6ec172c75204f2fea942424746a602667eb686edc.

## Actual causal failure

The original promote opened the new final index, obtained its document count and closed it, then deleted the old directory inside the same do/catch. Apple FileManager can delete part of that directory before failing. Its catch then deleted the good new directory and restored the partially deleted old directory.

The source-bound baseline02 executes the whole original Swift file and its original private promote/public recover bodies. It uses real Apple Foundation/FileManager/APFS operations with fresh owned files. In each failing case, FileManager removed the old segment and then failed on the newly created immutable.marker (UF_IMMUTABLE). The original catch removed NEW and restored OLD without segment; a later original recovery retained that damaged OLD. The engine boundary explicitly reported successful open/count/close before the real filesystem failure.

Baseline02: 9 PASS / 2 FAIL / 0 SKIP / 0 NOT_RUN, compile exit0, 12.811858333006967 seconds.
Actual job: job_11083a38db05, 2026-12-05T23:36:04.590587Z–23:36:18.833047Z.
The two failures are cleanup_failure_retains_new and cleanup_failure_recovery_retains_new.

Candidate: 11 PASS / 0 FAIL / 0 SKIP / 0 NOT_RUN, compile exit0, 111.11909458399168 seconds.
Actual job: job_0c2c450b9d8a, 2026-12-05T23:37:19.113159+00:00–2026-12-05T23:39:53.042804+00:00. Timings are execution receipts, not a performance comparison under the concurrent SDK/Notebook/MotionLab load.

## Small original-source fix

Keep the move/open/count/close transaction and its existing rollback exactly as before. Move old-directory cleanup after that catch, log a cleanup failure through the original logger and retain the committed final index. Run the original final repository invalidation after successful activation regardless of cleanup success. Exact inverse restoration of the one replacement reproduces every original byte.

The original pre-update cleanup is unchanged: an undeletable earlier remainder prevents the next replacement before the current index is moved. Recovery still restores previous only when final is absent. The controls cover both a blocked later update that retains current and a successful retry after release of the fixture fault.

## Focused controls and limits

Eleven cases: ordinary replacement, initial install, failed engine-open activation, failed document-count activation, initial activation failure, missing staging, cancellation before publication, post-activation cleanup failure, recovery after that failure, blocked next update with a partial previous directory, and next update after the fault is released.

All product bytes are compiled unchanged except the reviewed fix. The control trailer is appended to the whole product compiler input solely to call its original file-private publication method, avoiding a test hook in production. The fixtures provide explicit engine, extraction, profile path and lock/repository boundaries; the real engine, compressed archive and cross-process lock implementation are NOT executed by this test. Both installer entry points call this same original publication method, but their complete download/extraction/engine validation journeys are not claimed here.

Real Apple Swift 6.4.0.34.1 / clang2100.3.34.1, arm64 macOS27.0, Xcode.app through local DEVELOPER_DIR; Swift6, complete concurrency checks and warnings-as-errors. No global Xcode change, simulator, Rust build, network download or corpus replay. Existing native v40/SQL receipts remain separately scoped and unchanged.

Only fresh case-owned marker files receive UF_IMMUTABLE. Swift finally-style cleanup and the driver's narrow fallback restore the flag; all recorded retained fixture flags are zero. Network and writes to canonical validation, SDK and release workspaces are denied by the executed sandbox profile. All live capacity leases were counted using the original mac-storage plan/lock/lease mechanism with 512MiB incremental budget and shared4GiB margin. Each terminal phase closed its lease. The native02 SDK producer remains separate.

## Initial fixture error retained

The first 4/11 run (job_af63a4236f14) compiled but omitted the original index URL's isDirectory:true and path-extension constructors in its boundary fixture. Seven cases stopped at the unchanged URL identity guard. This is an invalid causal product baseline, not a cleanup reproduction.

The real manager was read separately: OtzariaSearchIndexManager.swift SHA25642d133b5c922fcc286dc1a40a3050d8fbd9641f8f37ca411398c9f540958277f, managed-library with isDirectory:true, previous via appendingPathExtension("previous"). The correction changes only the fixture paths and adds explicit evidence that cleanup cases reached successful activation and that the blocked next update reached old-directory cleanup. Product and guards remained unchanged. Baseline02 and candidate compile the exact same corrected controls. Original failed run, sources, flags, binaries and logs are retained.

## Ownership and review

The affected file is downstream-owned. Actual maintained upstream bismillah-100/Maktabah HEAD/main was independently read as4203de5fd77beb119e5826e039be1a61325f7be0; the untruncated upstream tree has no Source/Otzaria namespace. Exact fork-path history includes e307ddec1dca0f4cceb0dc19c56895bd9b8f09ff and a826e66ab2710f1d3c05342da5b39b79e8c30c44. No upstream or vendored file is edited.

Independent Reader review: SOURCE CLEAR on a6e0a9e, reading the actual delta and promote/install/installStreaming/recover. The reviewer did not rerun tests or grant native, filesystem, SDK or app acceptance. See PEER-REVIEW.json.

## Remaining acceptance

No full app/real-user data/UI/physical-device acceptance is added. Root must review and integrate this commit and bind the new product source before application validation. The regression parent and Otzaria index task remain open for their actual integrated-app gates. Original service publication/download/extraction, corpus identity and original ABI contracts are unchanged.

## Durable evidence

BEFORE.json is the genuine baseline02; AFTER.json is the candidate result. SOURCE-CHANGE.json deliberately retains its historical candidateRuntime=NOT_RUN at edit time. RAW-EVIDENCE.tar.gz and RAW-MANIFEST.json preserve original commands, source captures, binaries, case bytes/flags, logs, admission/closed leases, provenance and the initial invalid fixture run. Every archived member was read back and SHA256 verified; module caches remain pinned on the owned Mac but are not in the Git packet.
