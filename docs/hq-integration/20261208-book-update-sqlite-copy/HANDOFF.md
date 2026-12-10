# Original book-update SQLite copy — next-wave handoff

## Outcome and release scope

The original scalar-copy path now preserves SQLite storage classes and complete value bytes, propagates real bind failures, and requires successful completion of the source SELECT before its existing transaction may commit.

This is an isolated next-wave change from frozen application source cfef7e0ae6cadb5de3c43064b51853945e5714ae, branch otz/book-update-copy-492f9042, Mac2 worktree /Users/m1/builds/otz-book-update-copy-492f9042. It does not alter the current first-recovery release worktree or SDK.

Source task: https://app.asana.com/0/0/1220539610434045
Agent: /root/rn_expo_producer, conversation conv-492f9042dcb94bc081e99d97a1aba144.

## Concrete defects reproduced

The old text path decoded a SQLite value into Swift and rebound it with length -1. NUL text therefore lost its suffix. Invalid UTF-8 TEXT became NULL. The old blob path treated SQLite's nil pointer for a zero-length BLOB as NULL.

All original sqlite3_bind_* return codes were discarded. A real SQLITE_TOOBIG failure consequently committed a NULL destination and a preceding audit write. The SELECT loop also treated every non-ROW result as successful completion: a real scalar-function read error on the third row left two copied rows committed.

All examples used fresh, owned fixtures. No existing library, external provider, or authenticated update source was opened.

## Production changes

- Source/Features/Library/Database/Updater/BookUpdateMgr+SQLite.swift: replace the per-type Swift round trip with sqlite3_column_value → sqlite3_bind_value. Require SQLITE_OK and throw through the existing sqliteError helper with the destination connection's real extended error code.
- Source/Features/Library/Database/Updater/BookUpdateMgr+Import.swift: use try at the original sole caller; retain the SELECT result and require SQLITE_DONE after the copy loop.
- The existing transaction implementation, provider compatibility gate, file-opening policy, schema checks, and compressed nass path remain unchanged.

The two private text/blob conversion helpers are removed because the original SQLite value API handles all scalar storage classes without loss.

## Actual native acceptance

Identical 13-case harness before and after. Apple Swift 6.4.2, Xcode 27.2 / macOS 27.2 SDK, arm64 Mac2, actual Apple SQLite 3.54.0. Both native compilations exited 0.

| Case | Before | After |
| --- | --- | --- |
| Embedded NUL with Hebrew and emoji | FAIL | PASS |
| Leading NUL | FAIL | PASS |
| Trailing NUL | FAIL | PASS |
| Multiple NULs | FAIL | PASS |
| Invalid UTF-8 TEXT remains TEXT with original bytes | FAIL | PASS |
| Zero-length BLOB remains BLOB | FAIL | PASS |
| Existing NULL, empty/plain TEXT, nonempty BLOB, integer and real values | PASS | PASS |
| Mixed rows with statement rebinding | FAIL | PASS |
| Empty source completes successfully | PASS | PASS |
| SQLITE_RANGE propagates as BookUpdate error 25 | FAIL | PASS |
| SQLITE_TOOBIG propagates as error 18 and rolls back prior writes | FAIL | PASS |
| Third-row SELECT error propagates as error 1 and rolls back partial copy | FAIL | PASS |
| Committed actual WAL copy retains bytes and types after read-only reopen | FAIL | PASS |

Baseline: 2 PASS / 11 FAIL / 0 SKIP, job_58bf5e923dab, actual native exit 1.
Candidate: 13 PASS / 0 FAIL / 0 SKIP, job_58c9db3b402e, actual native exit 0.

The original OwnedChild supervisor was reused unchanged, SHA 8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad. Both runs ended with no owned child processes remaining.

## Exact evidence and source binding

| Input or result | SHA-256 |
| --- | --- |
| Original SQLite copy helper file | eead3a4cd92c8500160db51cfbf27871973c30ebe062ac5a6fbac2c4c02d8482 |
| Fixed SQLite copy helper file | f8bd3180771a7945a8367ffb91298f82317255cb5021f034906ca970ae3a9c16 |
| Original import/copy loop file | d153cd9b3438710d779d81a54e77a7a6faa1b9a9d1b1764cbb321de15982056d |
| Fixed import/copy loop file | c103f2e2e819e2c8e93d03f5de29e2f5e13f5f537e117271ce28a3d4d2a43e3d |
| Same before/after native harness | c7997d39d920ccb32271dcc325974f69ef68e2f7be1b534300295c0cedb91ce7 |
| Same before/after acceptance runner | a177f12540f57076b460c28c9cd676253939ff81507b159d491fc6481de9ca6f |
| Raw baseline RESULT.json | 03a7d65a6c6a5315a1e9b9537966bd5fc75da26aa71ba1924d0a9d2f1f28d01d |
| Raw candidate RESULT.json | 1cf3a46c3c2fe22465b3caa2c5221fe177fefff0f4f42d0dc7d25452a8a2d7a6 |

The raw results include all case observations as type/hex rows, exact source declaration hashes, compiler arguments, SDK headers/link-stub hashes, actual SQLite source identity, and native execution status. RAW-NATIVE.tar.gz retains the native executables, generated exact-source compilation units, owned databases, original source oracles, and logs from both runs; RAW-NATIVE-INVENTORY.json verifies every archived file after readback.

SOURCE-BINDING.json binds both original Git file bytes and the tested candidate file bytes. Native receipts retain their honest pre-commit HEAD cfef7e0; the candidate input hashes, rather than that HEAD alone, identify what actually executed.

## Scope of the component acceptance

The runner compiles the complete original SQLiteDatabase.swift plus byte-for-byte projections of the original private row-copy function, binder, error helper, table-definition helper, and original transaction implementation. It records every projected declaration and uses a test-only owner/access wrapper to exercise the private function. No SQLite API or transaction implementation is mocked.

The unrelated ZSTD compression boundary fails if called. These fixtures intentionally contain no nass column. Compression behavior, full convertBookDatabase provider admission, library authentication, complete corpus installation, iPhone/iPad UI, and TestFlight acceptance were not executed or claimed here.

The source task stays open: the external update provider still lacks the original authenticated backend/schema/source-digest/migration contract, and its existing safe refusal remains in force.

## Existing search evidence reused

This lane first checked the current frozen search source. The native bridge, native models, Tantivy repository and SearchResultItem exactly match the accepted post-cancellation source 3c948a5e35c9f4f1f3567a36093dc487b6c9a18b. No duplicate full corpus query or native engine build was started. The active iOS results view already uses stableID for row/view identity.

The scope controller has a subsequent change from its older 6be5c87 proof, so this handoff does not claim all historical search receipts as exact current-byte acceptance. Existing distinct source-scope and page-ownership fixes were retained; this concrete storage defect was selected instead of speculative ID changes.

## Independent bounded source review

/root/product_native_backlog reviewed the exact candidate delta without edits or native reruns. The single production caller uses try; sqlite3_bind_value executes while the SELECT row remains valid; existing defers retain statement ownership; the terminal-read guard throws before the original table drop/rename inside the existing transaction. The unchanged compressed nass branch remains outside this acceptance and still requires its own qualification.
