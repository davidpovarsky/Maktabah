# Zayit readiness stamp retains subsecond file changes

The original readiness stamp converted modification Date through its display description. On real files, equal-size replacements at .125 and .875 within the same second produced different Date bit patterns but identical display strings. The original restoreIfNeeded consumer therefore reused ready state and skipped revalidation.

## Product change

Only Source/ZayitSearch/ZayitSearchSessionController.swift changes: the private configuration stamp now encodes timeIntervalSinceReferenceDate.bitPattern. Existing path, size, missing-value fallback, schema3 discriminator, selected source/profile/revision, managed installation receipt bytes, restoreIfNeeded and enqueue remain unchanged. The stamp is private process state; no persistent format migration or new engine is introduced.

## Actual native result

| Scope | Original | Candidate |
|---|---:|---:|
| Cases | 3/12 passed,9 failed | 12/12 passed |
| Assertions evaluated | 24 | 24 |
| Swift6 strict compilation | Exit0 | Exit0 |
| Fixture errors / skipped / not run | 0/0/0 | 0/0/0 |

The nine fractional cases cover selected database and lexical files, configured database and lexical files, configured Tantivy and Zayit metadata, installed manifest, and managed Tantivy and Zayit metadata. Every changed-file case checks the stamp and the original restore consumer's call count. Unchanged files, preserved-time size change, and missing-file appearance remain controls. Actual before/after Date bit patterns and lengths, case order, and expected assertions are identical across both runs.

Baseline ran on restored Mac1 M4 at19:50:13–19:50:15 UTC; candidate ran on Mac2 M2Pro at19:58:58–19:59:04 UTC after the original route selected the available host. Both use Apple Swift6.4, exact controls5928e7a6 and fixtureedc38b79, and the same original four-method extraction. This is source-qualified component red/green across different hosts, not a repeated baseline on the candidate host.

## Scope and custody

FileManager, Date, FileHandle and the four original methods execute natively. Explicit boundaries supply selected-source/storage-path configuration and replace package configuration only with a restore admission counter. Neither the whole controller nor app, engine, UI, corpus, permissions or release is accepted by these controls. Ordinary file content changes that deliberately preserve size and mtime remain outside this precision repair; the existing managed database receipt continues to participate by complete bytes.

Original1GiB aggregateRSS/256MiB allocatedNEW/240s whole/60compile/15runtime/15terminal limits are unchanged. All12 runner and2 stage guard functions remain byte-exact. M4 gate refusals before allocation are preserved separately. No foreign process or source was modified.

Independent closure observed no controller PID or recorded child PID/birth/phase group in two snapshots for each completed run, verified original inputs and runner hashes, and returned own futureRAM/NEW to0. Controller birth/PG were not sampled in these short jobs; receipts explicitly record null and require its PID absent regardless of birth instead of inventing identity.

All238 raw files were copied by the existing verified SSH routes and hash/size/readback checked. Complete raw transports and original failed admissions remain preserved in this worktree and in the private evidence package referenced by CUSTODY.json. Binaries/caches remain on their original Macs; no freed disk is claimed.

## Intake

Normal development branch otz/noam-v5-zayit-stamp-7f1757a3, based on e7857e277e1575fde9ef22b181eef5c610a4f796. Parent Ariel owns merging to PR138 and the approved development branch after exact source comparison. Do not change the release candidate or mark QL-23 complete from this component proof.

Read QUALIFICATION.json, both original RESULT.json/stdout/closure receipts, preparation manifests and exact compressed deltas. Tests/HQ/search/prepare_zayit_stamp_precision.py reproduces the extraction with an explicit expected source SHA.
