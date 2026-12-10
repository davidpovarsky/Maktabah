# PRO-02 — Core, Reader and Study handoff

Status: work continues. This packet is ready for coordinated source intake; it is not full application or release acceptance.

## Source and ownership

Base: `fb8e280c7dc06e341b3e81e180441bb2bfef84c1`.
Current product checkpoint: `35343fd85039192cca4afc9e557fb20a092f14c8`, branch `otz/core-reader-study-04cf8e1a`.
This checkpoint changes17 product files and3 original Core test files from the recovered base. The exact publication commit of this document is authoritative for its own tree.

PRO-02 owns original data safety, native search/actions, Reader/Study and native product UI. PRO-01 owns full Apple acceptance, Study13/14, the final candidate and TestFlight. PRO-03 owns editor/shared SDK/AI/Hanlin/MCP exposure. No shared SDK pin was changed by this lane.

The source fixes preserve the original product components:

| Area | Delivered behavior | Evidence scope |
| --- | --- | --- |
| Library and bootstrap | Original scalar/NASS import and corrupt sidecar recovery | Original qualified inputs; fresh Bootstrap18 Darwin pair retained |
| Search ownership | Stale action rejection and exact database identity through staging/publication | Original current source controls and independent review |
| Search history | English/Hebrew labels with the original native heading, layout and accessibility | All819 prior catalog entries retained; full native UI pending |
| Native actions | Exact canonical title/root TOC resolution and UUID-bound package cancellation | Actual current-v42 resolver8/10 to10/10; selected Core52;436 raw items independently checked |
| Study controls | Bind option, mode and global-default callbacks to their original book/backend | Original40/28/23 component receipts;9 current generated inputs byte-identical;317 raw items checked; no replay or combined91 run |
| Backend switching | Restore the saved active tab and display mode through the original transaction | Same14 scenarios/383 assertions:342PASS41FAIL to383PASS0FAIL;228 raw items checked; actual UIKit publication pending |
| Index update guidance | One EN/HE message for an outdated index | All822 existing entries preserved; the version3 consumer itself is still in the separate Search lane |

See [Action intake](ACTION-INTAKE.json), [Study intake](STUDY-OWNERSHIP-INTAKE.json), [backend intake](BACKEND-SELECTION-INTAKE.json) and [source scope](SOURCE-SCOPE.json). Current original reader-unit-mode repairs are already present; the later legacy publication invalidation guard was preserved. No older ReaderViewModel was restored.

## Current full corpus and Reader/Study result

The actual production corpus is `v42-20261206004418`, schema7, database version42, 4,623,663,104 bytes, SHA-256
`a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9`.
All lanes use the same immutable acquired database.

Original Reader/Study component execution `job_3fc37f294710` passed on source
`990ffdbc876e5d811296e1da946aff0b0379fa95`.
This used 21 complete unchanged product source files, one explicit test-only unused Zstd boundary and the complete 14-file TorahInspectorCore pinned by the app at
`fc4b0aca347e6ad9f9172231b3f06d0fba184fea`.
The original production schema/dictionary decoder and real libzstd were exercised. The unrelated legacy convenience decompressor is an explicit fail-if-called test boundary.

| Natural unit | Complete relationships | Anchored rows including multiplicity | Unique hydrated targets |
| --- | ---: | ---: | ---: |
| Yoma, book107, daf3 | 100 | 104 | 101 |
| Joshua, book6, chapter6 | 503 | 567 | 461 |
| Genesis, book1, chapter38 | 2,039 | 2,218 | 1,993 |

The original services, graph and repository were exercised with complete natural units, metadata-only loading, original text fetching, a maximum of three concurrent physical loaders, warm reuse and invalidation. Independent QA then compared every retained source and target text against direct immutable SQL and independent raw-dictionary Zstd decoding. It verified all graph identifiers, anchors, target spans, groups and exact row multiplicities, rather than relying only on counts or sets.

The independent oracle `job_20ba5a0cdf06` passed once in 49.32 seconds: 2,616 unique source/target lines, 527 bounded SQL selections. No component recompile or replay was needed. Metadata traces show one window query per natural unit and no eager content reads; mentions of line_content during schema introspection are distinguished from content access.

Native01 failed because the new fixture captured a non-Sendable service across a task boundary. Native02 failed because the Linux driver passed a versioned shared library as an autolink input. Native03 failed because the fixture C trace callback inherited MainActor isolation. All three actual failures, their exact inputs and diagnostics are retained. Native04 fixes only those harness boundaries. The original production Reader code was not changed to make the test pass.

### Exact scope

This is Linux component and current-corpus acceptance with explicit host and constant resource-generation ports. It is not UIKit/SwiftUI rendering, the iOS singleton bridge, generation transitions, physical-device acceptance, a performance SLA, or full app/release acceptance.

[Component result](../20261210-study-v42/native04/RESULT.json)
· [Independent QA](../../hq-qa/20261210-group-b/study-v42-oracle01/RESULT.json)
· [Complete source/text/graph witnesses](../../hq-qa/20261210-group-b/study-v42-oracle01/)

## Closed raw evidence

All 204 payloads plus their exact inventory are preserved, including native01–04, sources, binaries, stdout/stderr and complete raw text observations. Only regenerable module caches are excluded. Gzip and xz containers were independently checked to contain identical payloads and metadata.

The encrypted archive was uploaded and independently restored to a distinct local file with matching full SHA-256:

- Object: `dev_archive_crypt:evidence/Otzaria/study-v42-native04-990ffdbc-20261210/reader-study-v42-native04-990ffdbc-20261210.tar.xz`
- Size: 2,863,232 bytes.
- SHA-256: `3007babc26aa9b3552732134d7e8160b5ac9aaa44d342a5cec87586fd2a4fc00`.
- Actual put/get both exit0, completed 2026-12-10T16:11:49Z.
- Raw corpus observations are in this encrypted packet; public Git witnesses contain metadata and hashes.

[Inventory and original custody receipts](../20261210-study-v42/closed01/)

The source-to-Mac transfer used the connector's explicitly supported chunked-byte path after the direct cross-account host transfer was unavailable and URL fetch was refused by the trusted-host policy. No trust/configuration setting was changed. All44 chunks were assembled and the whole archive hash verified before archival.

## Lifetime defect resolved, broader quality gates retained

Task `1221097401313307` was marked complete and read back at 2026-12-10T16:13:17Z, after data-owner and independent-QA review of the original defect definition.

The exact current published Connection/Error match the accepted `f67d8f32` lifetime repair. Statement matches the independently accepted later `0ad8867c` text/BLOB fidelity change, with no change to Connection queue/deinit ownership. The original failed-lifetime and affected close/read conditions passed in the retained Linux5,500 and Darwin5,500 receipts. No5,500-operation suite was repeated.

Whole current three-file tuple identity to the historical5,500 tuple is **false**, because of the later Statement repair. The closure is only the original self-queue deinit defect. QL03/QL23, signed app, full-current-corpus concurrency/soaks, multiwindow and physical-device gates remain open.

[Current source join](../20261210-data-intake/CURRENT-ROOT-LIFETIME-RESOLUTION.json)
· [Independent QA folder](../../hq-qa/20261210-group-b/)

The original cancellation25 ownership proof also joins the five whole current inputs and four source declarations; original12PASS/13FAIL becomes25PASS/0FAIL in its accepted execution. Its explicit host/network/storage boundaries do not accept the full current installer.

## Remaining active implementation and verification

Both original native producers have completed on the actual current corpus; their acceptance remains scoped:

- Original Zayit full v42 producer `job_1d40f77cef3e` passed in3223.22seconds, with a4,134,469,052-byte index. Its original C ABI30 checks and independent287 SQL locators are genuine. Independent QA found a canonical Unicode presentation-form mismatch; therefore this baseline is not final corrected search acceptance.
- Original Otzaria Swift/C/Rust d5 producer `job_a1f438c3bfb8` passed in2933.257seconds, indexed and reopened all8,300 books and8,002,738 documents, with zero quarantines and four original search checks. The closed index is5,605,040,035bytes. Independent QA verified original production sources, lock projection, binaries and all8,300 raw book-addition log records. The six large segment hashes remain original supervisor observations; no redundant5.6GB rehash was claimed. Linux remains explicitly lexical-only.
- The Zayit canonical fix passed six coherent controls over two unchanged real source rows, including original-byte snippet highlighting. A matching original index version3 producer/consumer/manual-import/cache contract is being completed before its single full corrected rebuild. No old index is accepted as version3 and no user database is deleted on mismatch.
- The first baseline package attempt reached its unchanged3300-second bound and failed. Its partial frames and failure remain intact; a separate continuation validates source ranges and reuses only complete matching frames. No partial package is accepted. This custody continuation is separate from the corrected Unicode package.
- Original independent full-source occurrence scanning on v42 is active. Current Action occurrence admission stays open until that complete proof and exact original producer identity are bound. No old v40/JVM result is substituted.
- The original full-pair Darwin publication/recovery/cancellation gate remains prepared and NOT_RUN, awaiting the corrected closed package and fresh capacity admission. A tiny real APFS/Foundation probe confirmed distinct inodes and independent writes for original FileManager copies; it does not accept the full corpus, rollback or app. No original gate was rewritten. Linux thread locks are not counted as Darwin interprocess locking.

The backend regression raw packet was also uploaded through the existing encrypted archive and restored to a distinct file:1,746,273bytes, SHA2564618d57c96e819d2236cc16c5119faa3aae852f59208c609bfc8ba2defa5c41f. Both actual put/get succeeded at17:31:55UTC after one bounded retry; the earlier quota403 and setup details are retained. [Original custody](../20261210-backend-session-selection/CUSTODY.json).
The original native product manifest has136 cases plus its two original release prototype oracles. The separate Study embedded observer `StudyLayoutEmbeddedOracleTests/testOriginalEmbeddedTextAndRelationshipsOracle` also remains required; it is not replaced by either prototype oracle. The [full original native matrix](../../hq-qa/20261210-group-b/NATIVE-ACCEPTANCE-MATRIX.json) retains VoiceOver, actual HID acknowledgement and all selector/device/provider requirements. Dedicated Study22 has16 selector-name overlaps, but13 of the overlapping iPad selections previously run on11inch do not establish the required13inch route. Reuse requires the same source, bundle, device, configuration, provider and oracle. The user's iPad/iPhone, HE/EN, RTL/LTR, Light/Dark, Dynamic Type, multiwindow and Split View requirements remain explicit.

One approved, bounded original Bootstrap18 component pair on Mac1 completed and is retained in the Data evidence. No full-app, simulator or release build was allocated by this lane. Draft PR creation can itself trigger original self-hosted search workflows, so source intake is coordinated with PRO-01 before consuming that lane. The published branch is available for review and coordinated merge.

## Complete task inventory

[TASK-MATRIX.json](TASK-MATRIX.json) contains73 unique task records: the37 direct GroupB records, their descendants, and the five explicitly requested BATCH-B tasks. Four tasks were already complete at intake; the scoped lifetime defect is the one newly closed task;68 records remain open at this checkpoint. Study13/14 are explicitly owned by PRO-01. BATCH-B and rendering PERF retain PRO-02 product implementation ownership with separate independent QA review; QA is not their sole product owner. A component pass never changes a broader task to PASS automatically.

The matrix is a frozen observation, not a blanket test result. Current native UI, physical device and original long-soak requirements are not replaced by source checks, Linux components, older datasets or JVM/Lucene results.
