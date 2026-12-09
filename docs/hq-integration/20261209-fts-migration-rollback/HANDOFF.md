# Original FTS migration rollback repair

The whole original FtsMigrationManager was compiled with the actual original SQLiteDatabase, ArchiveDatabaseTools, Zstd wrappers, text normalizers and the already-qualified native Zstd library. The original AppConfig path methods and FTS version remain verbatim. The fixture boundaries are only the owned configured folder, the app-wide connection owner and progress localization. The public migrateArchive caller and its real migration, SQLite, cancellation, staging and replacement methods execute unchanged in the baseline.

The original writable route opened a new connection and dropped archive_index/archive_fts before its BEGIN. On a genuine SELECT preparation error, a cancelled Task, or the actual public cancel action invoked at the documented owner boundary, rollback could not recover the previous derived index. The original source book database stayed byte-identical; old version4 metadata remained and the original scan offered retry. The explicit source-fixture repair plus original retry control succeeds. This is a derived-index availability/recovery defect, not observed loss of unique user data.

The final product change moves the two existing DROP operations into the existing transaction and uses checked try, preserving the original rollback and error path. No index engine, schema, source-reader, cancellation mechanism, staging/permission handling or metadata policy is replaced.

## Actual results and open limitation

- Baseline b4112e9e: 5 PASS / 4 FAIL, 77 assertions; real Apple SQLite3.54.0; compiler0/runtime1.
- Prospective3f0f89aa: 8 PASS / 1 FAIL. Its additional FileManager new-metadata option did not cure readonly publication and is fully removed.
- Final4b4d9edf: the same whole-source nine cases and77 assertions were executed again after removing that option: 8 PASS / 1 FAIL, compiler0/runtime1. The three writable error/cancellation failures are fixed. The source/fixture/runner/dependency closure is exact except the one product file.
- The readonly successful-rebuild case remains OPEN. The actual original FileManager replacement returns Cocoa513/EPERM for the ordinary owned0444 fixture, despite a writable owned0755 parent, flags0 and noACL. The original index and source remain intact; retry is still offered. No chmod of an existing original, ACL/flag modification, alternate replacement or permission bypass is introduced.
- The eight passing cases and one failing case are not renamed as a nine-case success. No actual app, UI, iPad, full corpus, crash/soak or TestFlight acceptance is inferred.

Raw custody includes all three real runs, binaries, complete compiled sources,77-assertion outcomes, small owned SQLite files, controller logs and permission observations, with every member and file mode freshly read back. Compiler/runtime stderr are empty; the separate Swift version probe emits its normal driver-version line into the controller stderr.

## Integration boundary

The coordinating root classified this as a qualified follow-up rather than a blocker for frozen first source5cf3521a on current evidence. BOOT1219682272017128 separates optional search-index availability from source/user-data readiness and requires truthful errors/retry. PERF-02 and QL-03 retain broader cancellation/recovery acceptance. No direct mandatory selected first-release test for this legacy manager was located in current source; incomplete comment histories and possible residual/custom archives prevent a blanket unreachability claim. The actual Settings route remains documented.

FtsMigrationManager is a newly changed upstream protected path absent from the authentic121-path packet. Future intake needs genuine additional owner approval plus the relevant composed product acceptance. No first-release source, current SDK/Pods/native route, existing owner registry or native acceptance contract is edited here. The readonly publication requirement and overall project stay open.

## Independent review

The coordinating root independently accepted the narrow source/component repair at 17:12:06 UTC on 2026-12-09. The review rehashed all178 archived members and examined the complete original-source fixture/dependency closure, the net product patch and actual three-run outcomes. No tests were rerun. The exact review receipt is INDEPENDENT-PEER-REVIEW.json, SHA256 eb3aa41d4111df9ef00f16b5cf142651177029cfc9668ee2a1cdfb4fb7703173. The actual final result remains8/9 with runtime exit1; readonly513, later authentic protected-path approval and composed product acceptance stay open.
