# SQLite statement value integrity — 2026-12-05

Base: `2a2193d3d0d004499e6385fd795b111ae68e867a`.
Branch: `otz/integration-sqlite-values-82e3b3e5`.
Execution: Scaleway Mac1, user m1, Apple Swift 6.4, system SQLite 3.54.0.

## Fix

The original statement adapter truncated embedded NUL bytes when binding and reading text, and treated an empty BLOB as SQL NULL. Keep the original adapter and its public methods; bind the UTF-8 byte count using SQLite's original text64 API, decode the complete returned byte buffer, and distinguish SQL NULL from a zero-length BLOB. A reported allocation failure continues to yield nil.

Only `Source/Otzaria/Core/OtzariaSQLiteStatement.swift` changes in product code. Connection queue/lifetime, error handling, schemas, database files, package locks and Xcode settings are unchanged.

## Ownership

| File | Classification | Change |
| --- | --- | --- |
| Source/Otzaria/Core/OtzariaSQLiteStatement.swift | Downstream original Swift adapter | Three existing value methods |
| Tests/HQ/sqlite/OtzariaSQLiteStatementValueAcceptance.swift | Downstream focused regression | Real in-memory SQLite boundary |
| This handoff and two result receipts | Downstream evidence | Exact input hashes and outcomes |

The current maintained upstream HEAD was read directly as `4203de5fd77beb119e5826e039be1a61325f7be0`. Its tree has neither `Source/Otzaria` nor `Tests/HQ/sqlite`. No upstream file or vendored engine changes; no upstream sync. The isolated checkout is shallow, so no historical merge-base claim is made.

## Actual verification

The same 17 controls and original full source files were compiled and executed once before and once after the repair on Mac1. Baseline: **10 PASS / 7 FAIL**. Candidate: **17 PASS / 0 FAIL**. Both compilations used Swift 6, strict concurrency and warnings-as-errors, with empty diagnostics. Candidate runtime exit is zero.

The seven reproduced failures are four embedded-NUL bindings, two embedded-NUL reads and empty-BLOB handling. Preservation controls cover ordinary/empty Unicode text, SQL NULL, arbitrary binary bytes, malformed UTF-8 replacement, integer/boolean reads and typed binding errors. Only an isolated in-memory database was opened.

Connection SHA256 remains `2f15ef14ba6ce1b71176b241db097bf47ec5c713069568a0fc0e5e72377e0978`; Error remains `4efcd109c42e95d78710ae031cc2ee750186691c596660542f81752807232dad`. Original Linux/Darwin lifetime campaigns were not replayed or relabeled. This is component acceptance; integrated app, simulator and release acceptance remain with the root owner.

Raw compiler/runtime logs and binaries:
`/Users/m1/builds/otz-integration-core-82e3b3e5/build/sqlite-values/{baseline,candidate}/`.

Reproduce on macOS from the checkout:

```bash
mkdir -p build/sqlite-values
xcrun swiftc -swift-version 6 -strict-concurrency=complete -warnings-as-errors -parse-as-library Source/Otzaria/Core/OtzariaSQLiteStatement.swift Source/Otzaria/Core/OtzariaSQLiteError.swift Tests/HQ/sqlite/OtzariaSQLiteStatementValueAcceptance.swift -o build/sqlite-values/statement-values -lsqlite3
build/sqlite-values/statement-values
```

Rollback is the inverse of the single Statement diff. It requires no data migration.
