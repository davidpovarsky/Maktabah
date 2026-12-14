# History order and composite connection consistency

**SOURCE_REVIEWED; Apple parse, compile and runtime are NOT_RUN.** Ariel independently reviewed the two-file patch, all eight new cases, exact caller extraction and retained CRUD9 prefix. `ARIEL-SOURCE-REVIEW.json` records publication approval, SHA256 `356621bc31aba9a7eb60e9411c6f57405a96dca1ecbdb20f299eb8913cc1a2f6`. This packet does not qualify its new product source as tested. The prior CRUD9 and original migration17 results belong to the separately identified product commits and receipts below.

## Concrete source defect

At `64ce67d7df3d448a235f6d6be78d5f4569b6b389`, bulk upsert/delete already keep their rows and pending sync on one captured SQLite connection. The surrounding order/composite operations still resolve the manager's current connection again between steps. `replaceHistoryOrder` also resolves it for each SQL statement through `exec`.

Consequently, a replacement published after an original write can direct later order rows, or a later composite step, to a second database outside the transaction that owns the first write. The source fixture installs a real SQLite update hook on the original connection. Its callback calls the actual `setupDatabaseThrowing(at:)` API for a separate file and seeds that replacement through real manager APIs. It does not mutate or close the original handle. Both files are then independently reopened to inspect entries, pending records and ordered history.

`ORIGINAL-CALL-SITES.json` records the real callers. In particular, `History+Core.handleNonFavoritedHistoryRemoval` wraps a tracked deletion and order replacement in a transaction. That caller must retain `trackPending: true`; routing it through the cloud-reconciliation API would lose the intended pending delete. Case eight uses the exact database block extracted from each full original/candidate Core file, with the source and block hashes recorded in `SOURCE-PATCH-PREPARATION.json`. Background dispatch, view model updates and CloudKit scheduling are outside this component fixture.

## Focused correction

Only two product files change:

- `HistoryDatabaseManager.swift` captures one database for order writes and composite operations. Private overloads receive that same database for each bulk upsert, bulk delete and order step. The existing SQL, chunking, nested transactions, pending behavior and throwing semantics remain in the original helper bodies.
- `History+Core.swift` calls one narrow deletion-and-order overload. That overload captures the connection once and explicitly preserves the local pending-delete behavior.

Cloud reconciliation still uses `trackPending: false`. KVS migration and local deletion retain pending writes. The legacy UserDefaults migration implementation is byte exact. No setup/publication, connection lifetime or app/cloud scheduling change is included.

**Behavioral boundary:** replacing the currently published store does not cancel an operation that has already begun. The operation can finish atomically in its captured original file. This change does not make every arbitrary caller-provided transaction closure a global store session or cancel old operations.

## Prepared cases, not results

The complete original CRUD9 helper/case prefix is retained byte for byte: 10,673 bytes, SHA256 `fe8429c20fbf85b1d31fcf6af3a9d5b538eb0b61103f9bbb25e5d37c46546b47`. The full previously executed Driver remains in `original-crud9-Driver.swift`, SHA256 `70039f5cb04df0249eb545889354228445e3d112648e803e5cea594bb4134296`. Its original nine cases and 39 assertions, including all 51 ordered identities in the multi-chunk case, are retained. Only the entry point changes to invoke additional cases.

| New case | Designed assertions | Required behavior |
| --- | ---: | --- |
| Direct order replacement | 5 | All original order rows remain in the captured file; the replacement is unchanged. |
| Public saved order replacement | 5 | The order commits in the original transaction. |
| Outer rollback after order replacement | 6 | The original order rolls back and no row escapes to the replacement. |
| CloudKit delete/upsert/order composite | 5 | All steps remain in the original file, without pending writes. |
| KVS entry/pending/order composite | 5 | Entries, pending upload and order remain in one transaction. |
| CloudKit original order failure | 6 | An actual original SQLite trigger error propagates and rolls back earlier steps. |
| KVS original order failure | 6 | The original entry, pending upload and order roll back together. |
| Original nonfavorite removal caller | 5 | Deletion, pending `record-1:delete` and final order remain in the original file. |

The **designed** total is eight new cases / 43 assertions plus the nine original CRUD controls / 39 assertions: **17 cases / 82 assertions**. No execution of these 17 cases has occurred. They are a distinct fixture from the historical migration17 / 112 acceptance packet.

The negative oracle is an actual `BEFORE INSERT` trigger on the original `history_order` table, raising SQLite `ABORT` for book 3. It requires both the earlier database changes to roll back and the replacement's marker 90 to remain unchanged. An `INSERT` hook is used for order writes because an unqualified `DELETE` may take SQLite's truncate path without per-row update hooks.

## Source preparation and reproducibility

`prepare_candidate.py` verifies the frozen baseline hashes, applies exact one-occurrence edits, emits the two-file `SOURCE.patch`, appends a test-only database accessor and the byte-exact Core database block, and combines the untouched CRUD9 prefix with `new_cases.swift`. The five boundary/dependency inputs are copied unchanged from the executed CRUD9 packet. Running this Python preparation is a source-integrity operation, not Swift parsing, compilation or a component test.

`SOURCE-PATCH-PREPARATION.json` pins both original/candidate product files, the patch and exact caller extraction. `FIXTURE-PREPARATION.json` pins the Driver, dependencies and planned counts. `FIXTURE-PREPARATION.order7.json` preserves the earlier seven-case preparation state; it is not a runtime receipt.

## Prior evidence and current acceptance gap

PR144 commit `64ce67d7df3d448a235f6d6be78d5f4569b6b389` contains the already executed CRUD fix, product blob `2fe70866deb7eb4b7b0334186bcc6849ac990c0d`. Its actual result was baseline 4/9, candidate 9/9, 39 assertions each, both compiles 0. RESULT `03457354d7bba86723224dbc35a5751a7ce3b15dd144eeaab9e868aa1a3aea9a` and closure `274e1eadf75097c8bf5255b0021ac6ed6416c337b28731724063c1304ec17857` remain unchanged. Those successful executions do not qualify this new source.

The original migration17 qualification remains separate, including its explicit outer `REFUSED_OR_ABORTED` bookkeeping result after successful product phases. It has not been replayed.

The new fixture should run both source variants with real Apple Swift, Foundation, OSLog and SQLite, preserving the original focused component limits: 512 MiB RAM, 128 MiB NEW, 120 seconds whole scope including bootstrap/closure, 15 seconds terminal reserve, 45 seconds per compilation and 5 seconds per variant runtime. Original custody/resource helper semantics, full aggregate admission, source pins and independent closure must remain. Preparation does not grant that allocation.

The current blocker is external Fleet turbo activity: the recovered source dynamically rescans queues and allows an archive to coexist with its full split copy, without a source or remaining-queue size ceiling. A 200 MiB part size is not a total future NEW bound. Therefore the earlier offload forecast cannot qualify a new 120-second interval. No Mac dispatch, resource polling loop, reduced guard or inferred release is part of this packet.

An explicit new owner order, general mailbox story `1221452632596196` at 2026-12-14 02:32:10 UTC, prohibits new Mac1 development/build jobs during its migration and directs future macOS work to Mac2 after verification and cumulative capacity coordination. Yael acknowledged it in story `1221452719500160`. No new Mac1 job or observation is part of this delivery.

Resume on the permitted, verified host only after a concrete source-backed bound or actual terminal/closure changes the resource condition. Re-read current peer state and original holds, then prepare and review a fixture-specific successor controller and fresh admission. Run the original nine regression controls together with all eight new cases; record the actual baseline/candidate outputs and independent closure without overwriting historical receipts. No App, native UI, device, release, signing or TestFlight acceptance is claimed.
