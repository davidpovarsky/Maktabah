# Migration interruption recovery — candidate a7c8

The migration now retains discoverable transaction state before changing canonical paths. A fresh process recovers the validated candidate with its original metadata even when the configured legacy source is unavailable. Unknown or conflicting transaction state is preserved and remains retryable within the same process.

Root reviewed the complete 38069-byte source diff and approved this bounded process-interruption scope. Product source: **71390 bytes, SHA256 a7c8f41542589c8179b2ae85dda9ec167c82b521bca0b7c937ec0bef0e4207bb**. The baseline proof/design commit is 9cd6e1d5e853317c498364fd1751290e91d4933f; it remains a separate ancestor.

## Actual results on this exact source

All runs used ordinary ubuntu UID1000 on Google Cloud, complete unmodified product/support source snapshots, Swift6.4.3 and real SQLite. Compilation used one worker. No Apple or production-corpus job was dispatched by this worker.

| Group | Actual result | Receipt SHA256 |
| --- | --- | --- |
| Eleven ordered-boundary and invalid-state scenarios | 22/22 PASS | d7f7bd7adbffbfef32272312a186a3694b36eeaa08cd311517a49a7550a80b08 |
| Original controlled process-kill comparison | 2/2 PASS | 9ba244f741f0cd7021ce3c599e674d693a36a850c777fb94f44b00d1443ec163 |
| Seven affected exception/rollback/retry scenarios | 21/21 PASS | 24f424a40207666d4cc512dcb9ade1cfdeb9151984575757dbcff3d466274d66 |
| One selected original migration success control | 1/1 PASS | 0d2b62eae063267ce25fa3e2a0eee9b488913611f3756bc5e72a4afdaa2ab929 |

**46 PASS / 0 FAIL / 0 SKIP** across these four groups. Jobs: job_d684be516a83 and job_c6f101319e4d. Exact commands, source input hashes and process identities are in the raw receipts. The final sequential checks finished at 2026-12-01T22:17:26 UTC.

The unchanged two-case harness is identical to the RED control used against source27fa. Its historical literal scope label contains “actual-27fa”; that label is not a source binding. The authoritative input hash in the candidate receipt is a7c8. The earlier 13e candidate's 2/2 result is retained as historical, not substituted for the final a7c8 execution.

## What the implementation changes

A private, bounded migration-pending record names only the expected component's safe sibling paths and records version, component kind, profile, transaction/staging identifiers and local filesystem object identities. The original staged sidecar remains on disk until the record retires; nil records genuine metadata absence. Original installed metadata formats and validation contracts are unchanged.

The record is written after the existing staged validation and before hiding old payload. Recovery precedes both staging cleanup and the normal destination-valid shortcut. It reuses the original component validator once; a successful recovery returns immediately. With no pending record, the existing fast startup validation remains unchanged. Normal publication does not add another full database validation or corpus hash after rename.

Old payload is hidden before old metadata. New metadata is published before incoming payload. Rollback first establishes that the complete recorded prior pair is available, hides any new canonical payload by moving it back to staging, restores prior metadata and finally restores prior payload.

Database and Tantivy index staging share the production Otzaria directory. Cleanup is now restricted to the exact current component's payload/sidecar prefixes, so database cleanup cannot discard an index candidate owned by its own pending record.

## Concrete state evidence

- **Already promoted:** incoming and old payloads were distinct objects on device2049, inode1934371 versus1934362, both16384 bytes. The owned publisher was killed after the actual rename. Fresh recovery admitted the exact incoming inode and original sidecar bytes, then retired the pending state.
- **Genuine legacy absence:** the pending record's incoming metadata identity was null. Canonical and staged metadata were actually absent; the previous rejected metadata object remained in backup until publication completed.
- **Shared-directory index:** directory inode1934421 was retained apart from old1934408. An existing validator observation hook ran after the DB fast path and before index publication, proving exact candidate bytes, exact pending record bytes and unchanged database. Index recovery then succeeded.
- **Equal-size conflicting payload:** the exact original staged object was retained outside the product's configured paths and replaced by another real same-sized SQLite file with a different inode. Recovery preserved every shared byte. Restoring the recorded object enabled success in the same recovery process.
- **Invalid authority:** malformed JSON, unsupported record version/kind, wrong profile, unsafe relative name and conflicting canonical metadata all preserved shared bytes and the outside sentinel. Exact owned repair enabled same-process retry.
- **Partially retired prior pair:** after an actual post-publication kill, the test retained previous metadata outside the transaction and corrupted the incoming canonical payload in place at the same size/inode. Recovery did not restore the old payload without its missing old identity and changed no shared bytes. Exact repair enabled same-process completion.

All twelve controlled publisher processes in the final two process-test groups were private child processes. The parent verified PID, UID, exact executable, stopped kernel state and real filesystem witnesses before SIGKILL. Every recovery process ran without LD_PRELOAD. Legacy source bytes, fixture settings and unrelated files were retained.

## Evidence reuse and limits

The entire 26217-byte source prefix before legacy migration, the 15052-byte validation region, the four original support files and the 2693-byte lock enum are byte-identical to their historical validated versions. See SOURCE-FINGERPRINTS.json. This supports reuse of the original real-v40 validator result for those unchanged functions; it does not mean this entire new source file ran the4GB production corpus.

The old84 and79 suites were not rerun. The one selected original migration body remained byte-identical; the other83 original controls were not executed. Root's earlier whole-27fa Apple SDK typechecks are historical after this change. Native UI, original native index-engine acceptance, Darwin process locking and actual installed-library acceptance remain separate gates.

Filesystem identity is a local rename witness, not cryptographic payload identity or cross-volume restore evidence. These SIGKILL tests do not prove directory fsync/power-loss durability or isolation from installers using other lock names. The separate LOCK-CALLGRAPH.md diagnoses those inherited ownership and fail-open issues; this change leaves locks untouched.

Unrecorded backups from older source versions are retained; recovery does not guess their identity from names or size. Malformed/conflicting records fail closed until trustworthy state is restored. This bounded result is not a declaration that all possible storage-media corruption or externally modified transactions recover automatically.
