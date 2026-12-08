# SQLite text binding: preserve the complete value

Status: **ready for root intake**. This branch does not change the frozen release candidate.

## Problem and change

The original generic SQLiteDatabase bound a Swift String through sqlite3_bind_text with a length of -1. SQLite therefore stored only the prefix before an embedded NUL. An exact bound predicate could also select the prefix row, and the truncated prefix could bypass SQLite's limit on the full value.

The one production hunk now calls the original sqlite3_bind_text64 API with the complete UTF-8 byte count and the existing SQLITE_TRANSIENT ownership. The existing bind-error handling remains in place. This does not change schema, transactions, statement caching, locks, readers, other parameter types, or any SDK.

This is a distinct defect from the previously integrated OtzariaSQLiteStatement value fix (0ad8867cf79416d2c8fcf84a55506adc03d296e3). That adapter and the f67d8f32 connection-lifetime repair remain unchanged.

## Ownership and source

| Path | Ownership | Reason |
| --- | --- | --- |
| Source/Core/Database/SQLiteDatabase.swift | Upstream owned, with existing downstream hooks | The private central binder must preserve the value supplied to the original API. A caller wrapper would bypass this existing storage contract. Only the String binding call changes. |
| tools/hq-sqlite-acceptance.py | Downstream | Adds an opt-in --suite text-binding selector to the existing runner. The default original suite and compile/fixture flow remain intact. |
| Tests/HQ/sqlite/SQLiteDatabaseTextBindingAcceptance.swift | Downstream, new focused fixture | Exercises the whole production file against actual SQLite in fresh owned databases. |
| This evidence directory | Downstream | Exact before/after receipts, logs, native artifact identity and handoff. |

Base: 287edd997831d81e63331209c8c8e3ef686be808.
Branch: otz/sqlite-text-binding-492f9042.
Worktree: /Users/m1/builds/otz-sqlite-text-binding-492f9042 on Mac2.

The live original upstream HEAD was read as bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0. Its same binder still used length -1; merge base is a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. No upstream merge, dependency update, or replacement file was performed.

Production file before:
f0b3cd80cebf6d0d8b48234732b21551e7422cb7c9c4b25046beb3a6e6f02171

Production file after:
0bf362b87ecc0eb18d0a1e6f477f3eb03f458961eaf250ed05cdf6be12c589c2

Unchanged focused fixture:
fb326c97ca6e5c9ee19c1213f96b6e014cc9059b5c89859a53c15a00e74d74e0

## Actual native result

Both variants compiled and executed on Mac2 with the same selected Xcode 27.2 toolchain, Swift 6 strict concurrency, and actual system SQLite 3.54.0. The complete original SQLiteDatabase.swift was compiled. SQLite was not mocked; the existing unrelated ZSTD boundary traps if called and was not exercised.

| Case | Original | Fixed |
| --- | --- | --- |
| Embedded NUL with Hebrew and emoji | FAIL | PASS |
| Leading NUL | FAIL | PASS |
| Trailing NUL | FAIL | PASS |
| Multiple NUL values | FAIL | PASS |
| Cached statement rebinding | FAIL | PASS |
| Exact predicate retains suffix identity | FAIL | PASS |
| Original WAL commit and independent connection reopen | FAIL | PASS |
| Actual SQLITE_TOOBIG refusal and cached-statement recovery | FAIL | PASS |
| Empty and ordinary Unicode text | PASS | PASS |
| SQL NULL remains distinct from empty text | PASS | PASS |

**Original: 2 PASS / 8 FAIL. Fixed: 10 PASS / 0 FAIL / 0 SKIP.**

The byte oracle uses SQLite's hex(value) and the complete UTF-8 input. The exact-predicate fixture seeds its rows through hex literals, independently of the binder under test. The length-limit case changes SQLite's real connection limit and requires the original SQLiteError.bindFailed path.

Original runner invocation, with a distinct new output directory for each source:

    python3 tools/hq-sqlite-acceptance.py --suite text-binding --artifacts-dir build/sqlite-text-binding/ATTEMPT/actual

Actual jobs:
- Baseline job_04daa9f1eecd, compiler exit 0, test exit 1.
- Fixed job_0801a2485b70, compiler exit 0, test exit 0.

The observer's exit 0 only reports successful collection; the actual test exits and failures are retained separately. Both original supervisor process groups were empty at terminal. The existing OwnedChild implementation was reused without replacement.

The runner recorded the execution parent SHA and exact file bytes because the production change was uncommitted during the comparison. SOURCE-BINDING.json binds the actual native source digests to the committed content. No test output is relabeled as a run of a different binary.

## Retained evidence and limits

baseline01/ and candidate01/ contain the untouched original runner result, compiler/test logs and supervisor receipt. NATIVE-ARTIFACTS.json records the retained fixture databases and executable hashes at their original owned Mac2 paths. OWNERSHIP.json records the pre-edit ownership decision.

Existing generic SQLite error-propagation, lifetime Linux/Darwin 5,500-operation, Otzaria statement-value, and full-corpus acceptance evidence was read and reused for its unchanged scope. Those suites were not replayed.

This result qualifies the original generic SQLite component and the selected text-binding behavior. It does not claim full-app, signed Archive, TestFlight, UI, power-loss, physical-device or full-corpus acceptance. No production database was opened. Broader PERF-02 remains open.

Root decides whether to intake this source before the final release freeze or into the next wave. The upstream source protection mechanism remains authoritative; this branch supplies the precise hunk and evidence and does not reuse a signature for different source.

Rollback is the single production hunk. The fix prevents future truncation; it cannot reconstruct suffix bytes already lost by historical writes.
