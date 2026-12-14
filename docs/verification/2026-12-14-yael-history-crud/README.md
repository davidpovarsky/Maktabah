# History bulk CRUD connection consistency

Actual component result: **baseline 4/9, candidate 9/9, 39 assertions per variant; both Swift compilations returned 0**. The original SQLite files, replacement callbacks and independently reopened contents were exercised on Mac1. `controller-mac1-attempt02/raw/RESULT.json` records `RED_GREEN`.

## Defect and correction

The public bulk upsert/delete captured a SQLite connection for row work while repeatedly looking up the manager's current `SyncPendingStore` for pending writes. A real SQLite update callback can publish a different manager connection during the original INSERT/DELETE. The baseline then commits pending records into the replacement file, outside the transaction that owns the original rows. A later failure can leave rows or pending records inconsistent across those two files.

The correction captures one database handle and creates one `SyncPendingStore` for it, then performs the bulk transaction, rows and pending records through that same handle. The existing SQL statements, chunk sizes, delete precedence, `trackPending=false`, throwing API and nested transaction/savepoint behavior are retained. The migration implementation is unchanged.

**Boundary:** replacing the current store does not automatically cancel an operation that already began on the previous store. Such an operation can complete atomically in its captured original file. This patch establishes per-operation row/pending consistency; it does not establish all-operation session atomicity or change higher-level wrapper contracts.

The baseline is full `HistoryDatabaseManager.swift` from PR138 `0783d78a0c8042a1f301558862b6a00c6d875ac2`, blob `46ad77f29292f16ca540f75636ea7c86cbbc2e1a`. Candidate product blob: `2fe70866deb7eb4b7b0334186bcc6849ac990c0d`, SHA256 `baa35dc98dca4f4e9acc3c1762ed09bc5bd556cb62b2e15c6105fcdcd7065cb4`. The original History17 migration packet remains a separate source/acceptance scope.

## Actual cases

The complete product source is compiled with real SQLite and the original explicit boundary ports. The fixture changes the store via the actual setup API inside a SQLite update hook and reads both database files through independent connections.

| Case | Assertions | Baseline | Candidate |
| --- | ---: | --- | --- |
| Upsert during store replacement | 5 | Fail | Pass |
| Delete during store replacement | 5 | Fail | Pass |
| Replacement across two upsert chunks, all 51 entries/pending records | 6 | Fail | Pass |
| Upsert pending-write failure after replacement | 6 | Fail | Pass |
| Delete pending-write failure after replacement | 6 | Fail | Pass |
| Ordinary delete precedence | 2 | Pass | Pass |
| `trackPending=false` during replacement | 5 | Pass | Pass |
| Caller-owned outer rollback | 2 | Pass | Pass |
| Ordinary pending-write failure | 2 | Pass | Pass |

The tested fixture is SHA256 `70039f5cb04df0249eb545889354228445e3d112648e803e5cea594bb4134296`, 12,282 bytes. No App, physical device, native UI, release build, signing or TestFlight acceptance is claimed.

## Preserved first attempt and fixture correction

Attempt01 actually produced baseline 4/9 and candidate 8/9, with both variants reaching all 39 assertions. The candidate's only failed expectation concerned ordering in the 51-row case. The SQL query orders `ck_record_id` and then the fixture appends `:upload`; the first expectation sorted the completed `ID:upload` strings. For prefix-related IDs, `record-1` and `record-10`, those orders differ. All 51 actual entries and pending rows were present in the original file, and the replacement was empty.

The one-line correction sorts the IDs first and then appends the operation. It still requires all 51 ordered exact identities/operations. No Set comparison, count reduction, product change, rollback change or assertion removal was used. `fixture-order-correction/` contains the exact diff, source ordering diagnosis and original preparation files. Ariel reviewed the correction and the associated new fixture pins before the second execution.

Attempt01 remains immutable: RESULT SHA256 `f27f5eb10b0efbb4ab0c30d6cf1c87df2d72dd1935ac407d9feae949b59d0912`, status `RESULT_REQUIRES_REVIEW`; independent closure SHA256 `38a90964ae79687eed32953df85b023bdf0b1b4a4ea9c941cb47117ad82eb5e5`. Nothing retroactively changes that outcome.

## Successful second execution and closure

The single reviewed second execution was `job_30c7e4ce3ad9`, completed at 2026-12-14 01:26:59 UTC. Its baseline and candidate compiles took 4.395 and 1.976 seconds; baseline runtime took 0.469 seconds and candidate runtime 0.264 seconds. The sampled owned RSS peak was 367,853,568 bytes; final budgeted NEW allocation was 37,707,776 bytes. Terminal errors were empty.

- RESULT SHA256: `03457354d7bba86723224dbc35a5751a7ce3b15dd144eeaab9e868aa1a3aea9a`.
- Independent closure SHA256: `274e1eadf75097c8bf5255b0021ac6ed6416c337b28731724063c1304ec17857`, read at 01:28:28 UTC.
- Executed stage SHA256: `531869bf81aa8bececf8bc17da51fd9a8f92c291534ceedfe2d89e97de47c40f`.
- Executed runner SHA256: `04089ff3ee60d778fddc38a8145abb094427ab483595766cff2da74038d06321`.
- Executed closure source SHA256: `88b4ad2bd39a9471f4bb17084acfe237509d1a096bef78fe333f0c24c1f5570c`.

The independent closure verified every known controller/child process and process group absent twice, all ten inputs unchanged, and own future RAM/NEW equal to zero. Twelve raw files were transferred and hash checked. Foreign allocations were not released by this receipt.

Both executions retained the original 512 MiB RSS, 128 MiB NEW, 120-second whole scope, 15-second terminal reserve, 45-second compile and 5-second runtime limits. Fresh aggregate admission included source-backed peer/offload forecasts. All original custody/resource helper bodies remained byte exact; only the new private root, fixture pin and exact input-byte total changed for attempt02.
