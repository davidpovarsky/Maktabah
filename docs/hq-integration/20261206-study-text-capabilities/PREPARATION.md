# Study text capability cache — prepared isolated delta

## Current state

PREPARED_NOT_EXECUTED. This packet stages a scoped product change and an actual SQLite/native comparison. It does not claim a compiled candidate, native acceptance, original iOS bridge execution, app/UI acceptance, or a new TestFlight build. The current frozen app consumer is not modified.

Owner: /root/reader_study, conversation conv-e4c21e0a8b8f441a9f5fa58bd29d4ce3. Branch: otz/reader-study-capabilities-e4c21e0a. Preparation base: ca2ed2d0116cfcfb0649abfc18f7b06adc90f27c. Original source and all prior receipts remain recoverable in Git.

## Actual observed product gap

The already completed original portable v40 Study composition passed all complete 100 / 500 / 2006 relationships, anchored mapping and all original repository text hydration. Its actual SQLite trace contains 111,574 statements. Repeated capability reconstruction accounts for 106,700 (95.63%): 2,425 schema inventories, 94,575 table_xinfo calls, 2,425 user_version reads, 4,850 metadata existence reads and 2,425 metadata value reads. Each of the 2,418 physical text loads created a fresh immutable capability description and a separate mutable decoder.

The successful original receipt is reused, not rerun:
- docs/hq-integration/20261206-study-v40-hydration/native-results/RESULT.json
- SHA256 083c758ce2f07590a17e358a1a3eb75d0d8cf5b41c7c6fe435b718d9e9ac7ca3
- Original actual SQL trace SHA256 c55a27cbe0a0d8b4a0d9896348b535cafa714361f2a376269d2a07a7d899417a
- Evidence commit ca2ed2d0116cfcfb0649abfc18f7b06adc90f27c.

## Product change

Only Source/Otzaria/Reading/OtzariaLineSourcesService.swift changes. fetchStudyText obtains the immutable OtzariaDatabaseCapabilities through a private bounded cache. The rest of that original service, the text SQL and chunking/order, source identifiers, graph provider/mapper, query content and ZSTD decoder construction remain unchanged.

The cache is admitted only when sqlite3_db_readonly(connection, "main") confirms actual read-only main access. Each entry holds a weak reference to the actual SQLiteDatabase owner and matches both object identity and its immutable dbPointer. SQLiteDatabase opens that let pointer once and closes it on deinitialization; the original bridge separately fences its resetConnection generation. This cache cannot keep the database or its file lease alive.

Snapshots are bounded to four live owners and an estimated 1 MiB retained string/collection cost. Immutable capability values can be shared; mutable ZSTD_DCtx and dictionary decoder state remain per request. Concurrent cold callers may duplicate reconstruction, with first current valid publication retained. They do not share mutable decoders or hold the cache mutex during SQL.

Each attempt reads main.schema_version, main.data_version, temp.schema_version and sqlite3_total_changes64 before lookup. A cache hit rechecks all four outside the lock before return; reconstruction has the same before/after bracket. The main read-only connection can still mutate TEMP: the original capability initializer inventories main sqlite_master but performs unqualified table_xinfo and metadata queries. The TEMP schema cookie and same-connection change counter preserve those existing lookup semantics.

Changed cookies discard only the exact entry and retry twice; repeated drift follows the existing CancellationError policy. Failed/cancelled cold work cannot publish an empty/failed snapshot. A late builder cannot overwrite a newer entry. Writable main connections retain original uncached behavior.

Original production source SHA256:
3b28decbdc582787d6f5b5a9c313e99bb997e9854f96adbf8e005b6d73b0a361

Prepared candidate SHA256:
e2a89bc65899236562cf7c9fea37b4ea0cfcbd05bf25de8cc5254b6846b1bdbd

## Exact native delta design

The fixture exercises the actual original fetchStudyText, original decoder and studySegment mapping. It takes the complete request/segment oracle from the already passed full graph and text output, preserving graph order and deduplicating only identical full target locator arrays exactly as the original repository. Workloads retain 100 / 500 / 2006 graph links and 99 / 456 / 1860 physical target requests. Every request checks all original locators, heRef, full primary UTF8/UTF16 lengths and full primary/canonical hashes.

Three native samples per variant open independent actual read-only immutable connections to the same full corpus. Baseline/candidate proof bytes must match each other and every retained original segment. Baseline must reconstruct capabilities 2,415 times per sample; candidate must reconstruct once. No graph/provider or original shared repository acceptance suite is rerun.

The same fixture additionally creates its own actual SQLite WAL files for lifecycle controls:
- Warm immutable capability reuse and writable-main uncached behavior.
- Schema and metadata commits from another WAL connection, plus data-only invalidation.
- An actual external commit between the initial cookie read and hot lookup.
- TEMP shadow creation, mutation and removal on read-only main.
- Cancellation during cold reconstruction and on a warm hit, followed by valid retries.
- Actual sqlite3_progress_handler failures before and after reconstruction.
- A cold schema-drift retry and a concurrent different owner read while SQL is blocked, proving the cache mutex is not held during SQL.
- Bound of four owners, oversized metadata refusal, weak owner release and simultaneous cold reads with actual duplicate reconstruction counts.

All these assertions are unchanged between the baseline and candidate. Two explicitly identified reuse controls must fail on the authentic old baseline and pass on the candidate; all safety/data controls must pass both. Gate locations adapt only to the actually observed cache/no-cache path, and are recorded.

The portable host boundary is the exact original standalone database/category/logging prefix already used and qualified by the original full v40 route. No provider behavior, SQL result or decoder output is mocked. It does not execute the iOS bridge singleton/generation wrapper. The original native UI Study22 route remains owned by build_release.

## Source-only preparation

Executed once at 2026-12-06 16:57:07 UTC:
- Sentinel job job_fa1e9a03c986.
- Original mac-storage lease c0be4312068d228f223db827, state finished, estimate 0.
- Own source tree: /Users/m1/builds/otz-reader-study-v40-e4c21e0a/source
- Prepared pair: /Users/m1/builds/otz-reader-study-v40-e4c21e0a/capabilities01
- Native execution: false.
- Complete request inputs and all source byte bindings are in PREPARATION.json and complete-target-inputs.json.gz.

The current driver checks the unchanged original eight Core source blobs using the original qualification helper and manifest. It compiles that exact Core once for the pair, and all 22 original production inputs plus the exact host boundary and fixture in both variants. Only the selected service file differs. The toolchain must match the previously observed Apple Swift 6.4 / macOS27 SDK, with Swift6 complete concurrency checking and -O.

## Corpus identity reuse

The actual canonical database remains:
 /Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db
4,355,063,808 bytes; SHA256 8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01.

The previous successful 16:14 UTC run freshly hashed all bytes and captured equal before/after device, inode, size, mtime_ns and ctime_ns. This pair may reuse that full-hash receipt only when all five actual stat fields still match exactly before and after execution. It does not report a new full hash. Native ZSTD bytes and the actual compiler/SDK must also match the original successful receipt.

## Next command and admission

The following command requires a fresh original mac-storage lease and actual disk/RAM/app-owner admission; it is not an automatic permission to compete with the app compiler or hosted reservation:

python3 -B Tests/HQ/study-layout/study_text_capabilities_checks.py --output /Users/m1/builds/otz-reader-study-v40-e4c21e0a/capabilities01 --database /Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db

Own estimate: at most 0.5 GiB incremental disk. Original app 10 GiB and hosted 18.1 GiB reservation priorities and the original 4 GiB margin remain in force as applicable. No foreign process, simulator, corpus or cache is removed. The original supervisor records exact commands, exit results, admission and closed lease. Failed attempts remain preserved and cannot be relabeled successful.

After the paired native attempt, publish its actual receipt, source/corpus bindings, complete text proof, query counts, timing and resource observations. The measured API/decoder/oracle timing is a component observation; no native device UI performance budget is inferred.
