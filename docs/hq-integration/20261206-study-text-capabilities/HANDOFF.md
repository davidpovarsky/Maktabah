# Study text capability cache — actual paired native PASS

## Outcome and integration

The scoped candidate passed the actual portable native delta on Mac2 at 2026-12-06 17:01:11 UTC. It removes repeated full schema reconstruction from original Study text loading while preserving every original complete text oracle and all actual SQLite lifecycle controls.

Product source commit: e8d2d2e4e9f34ba407125e6626b6d7ed7ef643e0.
Branch: otz/reader-study-capabilities-e4c21e0a.
Base: ca2ed2d0116cfcfb0649abfc18f7b06adc90f27c.
One product file: Source/Otzaria/Reading/OtzariaLineSourcesService.swift.
Candidate SHA256: e2a89bc65899236562cf7c9fea37b4ea0cfcbd05bf25de8cc5254b6846b1bdbd.
Original baseline SHA256: 3b28decbdc582787d6f5b5a9c313e99bb997e9854f96adbf8e005b6d73b0a361.

This change and the graph optimization 540c3fa remain outside the original frozen app04ec consumer. Root owns inclusion in the next candidate. The shared text pool ca9 was already in the current app source. No app source, gate, Pods, SDK checkout or signing identity was changed by this lane.

## Native evidence

- Sentinel job: job_28de35f965bc.
- Actual interval: 17:00:05.512593–17:01:11.323527 UTC, 65.81 seconds.
- Original mac-storage lease: fca56b0fb0b8cf6535fe8f62.
- Lease finished at 17:01:11.311313 UTC, exit 0, estimate 0, child_pid null.
- Initial disk: 7,520,899,072 B; required peers + own 512 MiB + original 4 GiB margin: 4,831,838,208 B.
- Actual reclaimable RAM estimate: 4,507,238,400 B; requirement 1 GiB.
- No active app xcodebuild or peer storage lease at admission. App owner confirmed its earlier compiler had closed; root confirmed no competing metadata-restoration worker.
- Final free disk: 7,474,798,592 B.
- No foreign process or simulator cleanup, shared corpus mutation, extra SDK production or duplicate full-app build.

Result status: PASS_PORTABLE_ORIGINAL_STUDY_TEXT_CACHE_DELTA.
RESULT.json SHA256: 8e8d3f55dff0ec1e00230315b4905adbcc157e8a4798b0eae7852edcd358d25e.
Preparation SHA256: 73ce42e9deafd2b66c6c7dfdb760d4d00ac50fd32e2fef5fb5e28787724bc8f1.

Both component compilations and the pinned Core compile exited 0 with empty compiler stderr. Same Apple Swift 6.4 / macOS27 arm64 toolchain, -O, Swift6 complete strict concurrency checking. Core compiled once (6.761 s); authentic baseline component compiled in 24.137 s; candidate in 24.225 s. No source or fixture changed between variants.

## Complete original workload and measured delta

The already passed full-v40 graph/metadata/repository suite was not rerun. The new native pair executes only the changed original fetchStudyText path, original decoder and original studySegment conversion. It reuses all original complete target body expectations from that passed suite.

| Original graph links | Original unique text requests |
|---:|---:|
| 100 | 99 |
| 500 | 456 |
| 2006 | 1860 |
| Total 2606 | 2415 |

All 2,415 complete target requests execute in each of three samples for each variant. The fixture verifies every original locator, heRef, complete primary UTF8/UTF16 length and primary/canonical SHA256. This includes original multi-segment targets; no partial preview, cap reduction, alternate provider result or shortened text oracle is used.

The complete actual text proof is byte-for-byte equal between all six samples: 902,667 B, SHA256 0802d8b6df30c9003bc19bdcd45ec0c15163dfc86b2781a1a82c10320283809d.

| Measurement per sample | Authentic baseline | Candidate |
|---|---:|---:|
| Full schema inventories | 2415 | 1 |
| table_xinfo statements | 94185 | 39 |
| user_version reads | 2415 | 1 |
| Metadata existence reads | 4830 | 2 |
| Metadata value reads | 2415 | 1 |
| Cache version-cookie PRAGMAs | 0 | 14490 |
| Original Study text SELECTs | 2415 | 2415 |
| Original independent decoder dictionary loads | 2415 | 2415 |
| Total statements | 111090 | 19364 |
| Median seconds | 1.581767 | 0.941404 |

SQL statements decrease by 82.57%. The observed median improves by 1.6802×. Baseline samples are 1.947474 / 1.581767 / 1.574314 s; candidate samples are 1.149137 / 0.941404 / 0.903204 s.

These are three sequential samples per variant on this Mac and include actual SQLite trace instrumentation, original API/decoder work, complete text hashing and oracle checks. They are a scoped component observation, not an installed-app, UI-frame, physical-device or pre-feature baseline claim.

Native process maximum RSS was 134,086,656 B baseline and 134,529,024 B candidate. Peak footprint was 89,195,168 B and 89,670,304 B. Runtime stderr records zero process swaps for both; host swap usage at admission remains separately recorded and is not hidden.

## Actual SQLite controls

Candidate: 19/19 PASS. Authentic baseline: 17 safety/data controls PASS and exactly two expected reuse failures. The same committed fixture and assertions ran for both. Those two failures were declared in PREPARATION.md before execution and are not relabeled as product acceptance.

The 19 controls cover:

1. Every complete native v40 target body matches the retained original oracle.
2. Warm read-only capability reuse. Baseline reconstructs twice; candidate once.
3. A real external WAL schema + metadata commit changes the original inline/split projection correctly.
4. A real external WAL data commit invalidates the snapshot.
5. A real commit between the initial version read and hot lookup cannot return the old projection. The actual candidate pauses at temp.schema_version after its initial main cookies; the uncached baseline pauses at its original inventory.
6. TEMP shadow creation on read-only main preserves original unqualified lookup behavior.
7. Same-connection TEMP data mutation invalidates capabilities.
8. Dropping TEMP shadow restores the original main projection.
9. A truly writable main connection retains uncached behavior.
10. Cancellation during cold reconstruction does not publish an invalid snapshot; retry rebuilds correctly.
11. Cancellation on a warm hit is delivered and a later read remains valid.
12. Actual SQLite progress-handler interruption before reconstruction does not leave a failed snapshot.
13. Actual SQLite interruption after reconstruction does not leave a failed snapshot.
14. A cold external schema drift retries, while a different actual connection reads successfully during the blocked SQL callback. Candidate actually performs two inventories; no cache SQL mutex is held.
15. Five live database owners preserve distinct content and evict/reload the oldest under the four-owner limit.
16. Oversized metadata is read correctly but not retained under the 1 MiB cost bound.
17. The weak database owner and its actual connection lifetime are released.
18. Six simultaneous cold callers preserve their original independent decoder results. This actual candidate observed five duplicate cold inventories before one valid snapshot was reused; it does not promise single-flight capability reconstruction.
19. The completed parallel snapshot is reused. Baseline performs another inventory; candidate does not.

All complete raw control results, exact gate prefixes, query counters and runtime stderr are retained in native-results.

## Identity, mutability and generation

The private cache retains only immutable capabilities. Every decoder remains per-request because ZSTD_DCtx is mutable. Read-only admission uses the actual SQLite main connection flag, never a path assumption.

The owner key checks a weak SQLiteDatabase reference with === and the actual immutable dbPointer. This wrapper cannot reopen or replace its let pointer. The original bridge's reset/generation fence remains unchanged and is not replaced by the cache. Values cannot retain a connection or file lease.

Main schema/data cookies plus TEMP schema and sqlite3_total_changes64 are read before lookup and after either a hit or a reconstruction, outside the short cache lock. This protects the original initializer's main inventory and unqualified table/metadata reads. Drift discards only the exact entry and retries within the existing cancellation/error policy. Failed/cancelled builders cannot overwrite a newer owner's snapshot.

## Reused unchanged evidence and corpus

The previous actual full-v40 pass remains:
docs/hq-integration/20261206-study-v40-hydration/native-results/RESULT.json
SHA256 083c758ce2f07590a17e358a1a3eb75d0d8cf5b41c7c6fe435b718d9e9ac7ca3.

All 21 common production inputs, original standalone host boundary and all eight pinned TorahInspectorCore source blobs match its source bindings. The original Core qualifier/manifest are reused byte-exactly. No trimmed newer SDK checkout or alternate provider logic enters this component.

Canonical database:
 /Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db
4,355,063,808 B, SHA256 8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01.

The complete hash was freshly measured by the prior 16:14 UTC pass. This pair explicitly reuses that hash with equal actual device 16777231, inode 24823184, size 4355063808, mtime_ns 1796330448886124263 and ctime_ns 1796544582871816135 before and after. It does not claim a new 4GB hash.

The same actual native ZSTD binary was verified by SHA256 91b46027de259efcb7c77c3fd1c482304912d501edf360d1364c9f346bc80ad7. The portable component pins do not qualify the app's broader SDK route.

## Artifacts and next work

This Git packet contains all raw result/observation JSON, six benchmark SQL traces, lifecycle SQL traces, all command records and compile/runtime streams, complete proof gzip, initial admission, closed lease, supervisor and Sentinel result. RESULTS-FILES.json binds their complete bytes. The native executables remain on Mac2 at the exact paths in ARTIFACTS.json, with hashes for reproducibility.

No further native rerun is needed for unchanged inputs. Root can mechanically review and integrate the product commit into the next candidate together with the graph optimization and other accepted changes. The original app/full Study22 gate remains the build owner's work: 19 iPad + 3 iPhone, genuine provider/observer/source/SDK admissions. No UI PASS follows from this component result.

Reader/Study work continues with a fresh source audit of Study09/Study10 semantic synchronization, per-tab restoration/cancellation, settings identity and the original accessibility/adaptive requirements, without replacing already implemented original UI.
