# Actual process interruption: observed RED on source 27fa

The complete production file at commit 31b158fa6f87c76a15f6c007d0c9bb0c5b115036 does not recover the demonstrated interrupted migration when the configured legacy root is unavailable. The fresh process also memoizes that incomplete pass, so restoring the original source within the same process does not trigger migration.

This is a separate gap from the previously accepted exception rollback/retry change. The historical 21/21 and selected original 1/1 controls remain valid for their executed scenarios.

## Executed evidence

- Google Cloud development-server, ordinary ubuntu, effective UID 1000.
- Whole production source: 48076 bytes, SHA256 27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390.
- Swift 6.4.3, x86_64 Linux; real SQLite 3.45.1 library. Product and four original support files were copied without edits.
- Job job_d16b353f0535, 2026-12-01 21:46:44–21:46:56 UTC. Swift compile 0; checkpoint C compile 0; executed control exit 1.
- **0 PASS / 2 FAIL / 0 SKIP**.
- Raw RESULT.json: 20109 bytes, SHA256 fc99dd96f39a6a614776bd27283e751c723649d2b86c55a395e3a490093e2f60.
- Retained execution root: /mnt/development/projects/otz-pro02-20261201/library/build/migration-interruption/baseline-27fae35b-libc-checkpoint.

| Actual control | Result | Observed state |
| --- | --- | --- |
| Fresh process with configured legacy root unavailable | FAIL | New metadata present; canonical payload absent and invalid |
| Same recovery process after original legacy root returns | FAIL | Same incomplete state; no retry |
| Source/settings custody witnesses | Retained | Both exact original legacy files and unrelated fixture settings unchanged |

The old and incoming databases are different real SQLite files of equal size, 16384 bytes each. The old metadata is deliberately rejected, so migration is required. This avoids treating equal byte length as payload identity.

## Proven process boundary

The test-only LD_PRELOAD shim intercepted the actual libc rename from the generated staged DB to the exact private fixture destination. It admitted all other calls unchanged and self-stopped only the publisher. Before sending SIGKILL, the parent verified:

- PID 1349817, UID 1000, exact compiled executable and command, kernel state T (stopped).
- Incoming staged DB exactly equals its saved witness; destination DB is absent.
- Published metadata exactly equals the incoming source sidecar.
- Both unique backups exactly equal the previous payload and previous metadata.
- Checkpoint receipt: 679 bytes, SHA256 1c38ca99dadb8baaea7ad8eddbfb42ea58ecb4270e807232e1ca8ab05e55aca0.

Only this owned child received SIGKILL and exited -9. The original legacy root was renamed to a retained private path, never passed to product code. Fresh recovery PID 1349820 ran **without LD_PRELOAD**. After its first result the parent restored the exact original legacy path, and the same process called the original migration API again.

The first fresh migration removed the staged payload via cleanDanglingStaging, did not recover the retained backups, and treated the absence of an eligible source as completion. The second call was suppressed by the session completion set. These conclusions follow both the exact source and the observed filesystem snapshots in the raw receipt.

## Harness attempts that are not product evidence

Two earlier attempts are preserved as NOT_ACCEPTED:

1. job_452547c31d7f: new Linux FileManagerDelegate control failed compilation because the Linux protocol requires explicit neutral callbacks. No controls ran.
2. job_17b5ef30455e: corrected control and complete product compiled, but FileManager.default.delegate.setter trapped with SIGILL in Linux FoundationEssentials before product migration. No controlled checkpoint or SIGKILL occurred.

The approved libc checkpoint fallback supplied the actual RED above. The original production file was never instrumented or substituted.

## Scope

This is a real owned-process kill/restart test on disposable SQLite/filesystem fixtures. It is not Apple UI acceptance, power-loss/fsync proof, a concurrent installer race, or a production-corpus rerun. No 79/79, 84-case, 21-case, selected-original, or v40 production suite was repeated. All sources, fixtures, receipts and failed harness inputs remain retained.
