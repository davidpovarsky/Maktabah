# Zayit QL-23 — qualification of the restored original 24-hour engine evidence

Reviewer: Maya (/root/maya_sdk), Ariel V5 conversation conv-7f1757a35c5a4a8eb58c62eff20d30ae. Review date: 14 December 2026 UTC.

## Decision

The original **standalone JVM/Lucene SeforimLibrary 2h/8h/24h component result can be reused as historical engine evidence at the unchanged SeforimLibrary gitlink**. This review restored and rechecked the original acceptance receipt, all available Zayit runtime payloads and their counters. It ran no workload, compiler, application or soak.

The current Zayit application revision differs from the application revision recorded by the campaign. This packet does not contain the original source/fixture, compiler receipt, JVM binaries or complete process observations. This review therefore does not independently requalify the original executable from source, and does not accept the current Zayit application, desktop package, reader UI, Maktabah native consumer or the whole QL-23 campaign.

No source, branch, task completion state or release gate was changed.

## Original receipt and restored object

- Restored object: engines-24h-r1.tar.gz, 7,328,696 bytes, SHA-256 9b32f0e8cbb1a63f2e7234cb97df48924ba31e3cc2a973ac677524ebb9d5b330.
- Original accepted-24h-5.json: 15,402 bytes, SHA-256 384236b71f15da697f41ced0349dfc29039b6bd0e25259b7fc37211a11a825b2.
- This exactly matches the digest in the [original QL-23-STRESS acceptance](https://app.asana.com/0/0/1221095976698929/f), story 1221151093004994, 3 December 2026 22:46:54 UTC. The parent task records the same result in story 1221151093013975.
- The archive has 91 regular-file members. Seven are the Zayit campaign runtime files. Other campaigns were not qualified by this review.
- The archive and sidecar receipt match their recorded digests. RESTORE.json describes the original authorized archive helper's VERIFIED_RESTORE_OK result; this review also rehashed the GCP copy.
- MAYA-QL23-ARCHIVE-AUDIT.json contains the machine-readable checks. MAYA-QL23-VALIDATE.py is read-only verification code and does not invoke the historical campaign scripts.

## Source binding and engine boundary

The campaign records SeforimLibrary source **1e503013039fe96e21b122aa7930a1a5a7d0b1f5**, under historical Zayit application **6f5781891621107c5db1e9c4a4a7eb22a10e8142**.

The reviewed current Zayit worktree is /mnt/development/projects/zayit-ariel-v5-jewel-7f1757a3 at **b5c27e030a9714b95c39e0e793bc62e19190326f**. Its HEAD tree directly records mode 160000, commit **1e503013039fe96e21b122aa7930a1a5a7d0b1f5**, path SeforimLibrary.

This proves that the application still declares the same submodule commit. The submodule directory is not a populated checkout; git invoked inside it resolves to the parent repository. No new checkout, build, binary or changed dependency graph is inferred from the matching gitlink.

Current Maktabah was observed at **2967e776b7f5843110169d3c7b70e0da08fadc68**. Its original search source includes OtzariaTantivySearchRepository and the Rust ZayitSearchPort. The JVM/Lucene campaign is a distinct engine/runtime boundary, as the original QL-23 task and prior intake state. No Rust/Tantivy, native iOS or Search-to-Reader credit is transferred.

The compiler and supervisor identities recorded in start/terminal are:

- Compiler receipt: d96b1db61b6c17787adffc1131c984a167896e46ee912d0e5797044e0074039f.
- Supervisor source: 087d81b9462f1a7a83f1f5a85728caa1b57b00feccc57e5cdfcefdad978f8370.

Neither digest has a corresponding payload in this archive. Their source semantics and build provenance remain attributed to the original accepted producer; they were not reconstructed or regenerated here.

## Runtime and raw results

The original run began **2 December 2026 22:45:05.156341 UTC** and completed **3 December 2026 22:45:31.745039 UTC**. Terminal monotonic elapsed time is **86,426.58818293602 seconds**. Subtracting the recorded UTC endpoints gives **86,426.588698 seconds**, consistent within 0.01 seconds and above 24 hours.

The fixture contains **4,098 synthetic indexed documents**, with a declared 15-second cycle interval. This is an endurance campaign with periodic updates and searches; it is not a current production-corpus or saturated-throughput benchmark.

| Original checkpoint | Measured elapsed seconds | Update cycles | Cancellation records | Result pages |
| --- | ---: | ---: | ---: | ---: |
| 2 hours | 7,214.612169 | 481 | 962 | 3,848 |
| 8 hours | 28,812.120224 | 1,921 | 3,842 | 15,368 |
| 24 hours | 86,426.429087 | 5,761 | 11,522 | 46,088 |

All 5,761 raw JSONL rows were parsed. The following invariants hold for every row:

- Sequences are contiguous from 1 through 5,761. Writer generation equals sequence; commit equals sequence plus one.
- Each writer update records one deletion and two upserts; indexed document count remains 4,098.
- Each cycle contains two reader records, each with the expected prior IDs and new IDs. The stable ID is 999000; the generation-dependent ID advances from 1000000 to 1005761.
- Both readers record cancelled=true and four result pages per cycle.
- Cycle timestamps increase, occur between the recorded start and completion, and recorded durations are nonnegative.

Recomputed totals match terminal.json and the original acceptance verification: **5,761 delta patches; 5,761 deleted rows; 11,522 upserts; 11,522 prior snapshots; 11,522 fresh snapshots; 11,522 cancellation records; 46,088 pages**. Each checkpoint also matches its corresponding raw prefix.

The raw reader rows expose cancelled=true. The stronger label cancellationsAfterProviderEntry, and the assertion that the original snippet provider had suspended, come from the original campaign qualification. The source enforcing that boundary is absent here. A boolean log field is not a new independent proof of service cancellation semantics.

The original terminal reports status pass and failed 0. This audit separately reports zero validation failures; it is not a fresh execution result.

## Snapshot continuity and restart evidence

At each 2h, 8h and 24h checkpoint, the packet records replacement of three process identities and reopening of two reader snapshots at the expected generation. Each old-PID set matches the preceding new-PID set, starting from the baseline. The final replacement identities match the terminal verifier's worker keys.

The terminal embeds each checkpoint object exactly as stored in its mark file. Checkpoints record eight Lucene segment-file digests each. Actual segment files are absent, so this review verifies recorded digests and receipt linkage, not historical disk bytes.

The original verifier records the supervisor and final workers as stopped. A later original review at 23:16:30 UTC reports the same stopped states, counters, checkpoint digests and terminal digest. No current process termination or lifecycle action was performed.

These are three checkpoint reopens with three replacement processes each. They are not evidence of hundreds of app lifecycles, forced-kill recovery, kill-during-save, reconnect recovery or simultaneous user windows.

## Exact payload coverage and missing inputs

All seven available runtime files match the hashes in accepted-24h-5.json:

- cycles.jsonl — 2,845,108 bytes, SHA-256 333418783db72ad206728e71982ab13f03a0a86ba7dd304c7094e3cac8a96067.
- terminal.json — 9,921 bytes, SHA-256 9523fef3992cd65a18379a27d0fbd897c513c8b46ce39c35f7a322b6dd9e34c3.
- mark-7200.json, mark-28800.json, mark-86400.json, baseline.json and start.json — all exact; full digests are in the audit.

Two files listed in the receipt are absent: processes.json and latest-proc-samples.json. Full process/RAM/descriptor time-series analysis cannot be reconstructed from this object.

The acceptance points to terminal-review-20261203T224609188520Z.json, digest e2ce230d48288f2f6ebc1f6dfd18e0e78494d6ee56b7b412d615bcf2e5ac0eab. That file is absent. The archive instead contains the distinct later original terminal-review-20261203T231631797762Z.json, digest 1d520d7ed17b2a5b86e222da915a51952f2fd4deba108218fd00e7ccb97aa302. The later review is not substituted for the missing linked object. Its Zayit verification equals the accepted verification except its observation timestamp; its handoff digest matches the included original handoff.

The original engine-proof.py and verify_terminal_r1.py were read as source only. The latter depends on inspect-engine-soaks.py and the original campaign directory, which are absent here. Neither script was run or amended.

The compiler command, JDK/Kotlin/dependency version evidence, compiled JVM classes, fixture/supervisor source and segment bytes are not present. Earlier 86 Kotlin tests, 5,000 synthetic search queries and 10 Rust checks belong to separate historical evidence and were not reaccepted from this packet.

## Applicability to QL-23

- **STRESS:** Reuse the exact historical synthetic JVM/Lucene 2h/8h/24h result and counts at source 1e503013. The terminal/raw-evidence availability gap is repaired for this bounded component. Broader fault/recovery, sanitizer, app lifecycle and UI requirements remain separate.
- **PARALLEL:** Retain the original one-writer/two-reader engine campaign scope, backed by historical qualification and two-reader raw records. Do not translate these into multiple application windows or a current shared-storage consumer acceptance.
- **PERF:** Preserve recorded historical timing summaries and sample counts. Missing toolchain/host/build inputs and a different application revision prevent treating them as a fresh current-app baseline.
- **MAP/FLOW/ACCEPT:** Record this source-bound restoration in the coverage matrix. App packaging, native consumers, reader/navigation integration, production corpus, physical devices and final acceptance remain independent.

The parent and STRESS tasks remain open. Broad NOT_RUN registration notes do not erase an accepted historical component, and a component receipt does not complete the whole task. No duplicate soak or task was created.

## Review artifacts

All files are beside the restored archive under /mnt/development/projects/evidence/otz-ariel-v5-zayit-archive-7f1757a3:

- MAYA-QL23-ARCHIVE-AUDIT.json — checks, source binding, present/absent links and qualification.
- MAYA-QL23-VALIDATE.py — read-only archive validator.
- MAYA-QL23-QUALIFICATION.md — this interpretation.
- MAYA-QL23-STRESS-ASANA.json and MAYA-QL23-PARENT-ASANA.json — original task/comment reads.
- MAYA-QL23-CURRENT-SOURCE-READ.json — current source observation.
- MAYA-QL23-CUSTODY.json — byte counts and SHA-256 of the review files.

The qualification is based on archived raw results, original acceptance and the current gitlink observation. Missing payloads and external gates remain explicit.
