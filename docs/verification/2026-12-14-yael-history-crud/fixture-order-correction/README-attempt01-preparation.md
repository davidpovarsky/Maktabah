# History CRUD connection consistency — independent V4 regression

Status: source hypothesis and new focused reproduction preparation. No runtime result yet.

Baseline is the full HistoryDatabaseManager.swift from PR138 head 0783d78a0c8042a1f301558862b6a00c6d875ac2, blob 46ad77f29292f16ca540f75636ea7c86cbbc2e1a. The original History17 migration packet, source pins and oracles are unchanged and remain separate.

The public bulk upsert/delete captures a SQLite connection, then asks the manager's current syncPendingStore for each pending write. An actual SQLite update callback can replace the published manager connection while the original INSERT/DELETE runs. The pending records can then commit in the replacement database outside the original transaction, including when the original transaction later fails. The planned regression opens two real SQLite files and replaces the manager through its real setup API at that callback. It inspects both files through independent connections and keeps the complete source implementations.

The proposed narrow correction pins each bulk CRUD transaction and SyncPendingStore to the same captured connection. It retains the existing ordinary transaction/savepoint API, pending delete precedence, SQL statements and chunk sizes. It does not change migration, all-operation session atomicity, setup publication, or higher-level wrapper contracts. Replacement after an operation starts can still leave the complete operation in its captured old store; this patch prevents a single bulk CRUD operation from splitting across stores.

Planned controls cover replacement during upsert/delete, rollback of pending-write failure after replacement, multi-chunk writes, trackPending=false, ordinary pending failure propagation, and outer transaction rollback. No assertion or outcome is inferred from source inspection.
