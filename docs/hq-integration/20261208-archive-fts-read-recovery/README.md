# Original archive FTS read-failure recovery

This isolated next-wave change prevents the original FTS helper from treating a failed SQLite SELECT as a completed read. It does not change the frozen first TestFlight candidate.

## Proven failure and correction

The original `appendBookFast` and `processFtsRows` loops stopped whenever SQLite stopped returning a row. They never required `SQLITE_DONE`. In actual Apple SQLite 3.54.0 WAL fixtures, a controlled error on the third source row committed two partial index rows, removed the previous book index and published current FTS metadata. The partial state survived close/reopen. An error on the first row removed the prior book without indexing replacements.

The bulk-path IOERR fixture also demonstrates SQLite's automatic rollback: the prior data was restored, but the original caller continued and created current metadata before its later COMMIT failed. The new guard propagates the original read error before that continuation.

Only the two existing loops change: preserve each step status, advance after the unchanged normalization/insertion body and require DONE. Original NSError construction, normalization, compressed payload decoding, transaction ownership, insert statements, metadata implementation and public APIs are unchanged. Existing callers receive the error and perform their original rollback/cleanup.

## Actual paired native results

- Original source: 4 PASS / 5 FAIL; compiler exit 0, native exit 1; 20:58:16–20:58:19 UTC.
- Corrected source: 9 PASS / 0 FAIL; compiler exit 0, native exit 0; 20:59:08–20:59:11 UTC.
- The test program, runner, all other selected source files, Apple toolchain and native Zstd archive were byte-identical across the pair. No previous accepted suite was replayed.

The nine cases cover complete raw-text and original Zstd indexing; normalized-empty rows; first/later SELECT failure with unchanged old-book and unrelated-book state across WAL reopen; complete legacy indexing; legacy partial-row rollback without current metadata; direct bulk error propagation to the original outer transaction; and retry on the same connection after a failed attempt.

The complete original ArchiveDatabaseTools, SQLiteDatabase, Arabic processing, Zstd wrappers/shim and logger compile in the harness. Only complete original pure string-cleaning members and the original FTS-version constant are extracted into namespace wrappers; their byte ranges/hashes are recorded. Actual SQLite UDF fault injection supplies source-read errors. This is a controlled error-path test, not evidence of a physical disk failure. The original already-qualified native Zstd 1.5.7 archive is reused with SHA256 3a40f92afbff0a767a4300e59cee3836e2ae891f27502f33297e90d990c7f790; no dependency was rebuilt.

## Ownership and integration

Base source df9e95c65eacbbc01dd1370103bcc0c02cad6310. Actual upstream HEAD was read as 4203de5fd77beb119e5826e039be1a61325f7be0 before editing; merge base a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. ArchiveDatabaseTools was byte-identical to that upstream. All known refs and the other product owner had no ready fix for these loops.

| Path | Ownership | Necessary change |
|---|---|---|
| Source/Core/Database/ArchiveDatabaseTools.swift | Upstream-owned | Two localized terminal-state guards in the original implementation. An outside wrapper cannot observe its private SELECT status; duplicating the indexer would create another engine. |
| Tests/ArchiveFTSReadRecovery/ | Downstream test support | Focused whole-original-helper native fixtures and runner. |
| docs/hq-integration/20261208-archive-fts-read-recovery/ | Downstream evidence | Exact source/result pair, raw logs/sources/WAL fixture databases and custody. |
| PROJECT_BOARD.md | Shared project memory | The meaningful SQLite automatic-rollback/metadata finding. |

Live callers include FtsMigrationManager's original bulk migration, BookArchiveIntegrator and the original updater. This change does not enable any disabled updater route. Rollback is the one production-file patch; no schema migration or user-data conversion is introduced.

## Boundaries

No full app build, production-corpus migration, physical iPhone/iPad session or UI acceptance was run. The legacy buildFTS method still creates its target table before its inner transaction, as it did before; this test proves partial row rollback and skipped metadata, not restoration of a replaced legacy table. Caller policies and full recovery/soak acceptance remain open.

Raw native binaries, original dependency and complete owned fixture directories remain protected in the worktree. The committed ZIP includes their exact result/source/log/fixture evidence; binary hashes remain in the original results. No source/receipt was relabeled as a new acceptance run.
