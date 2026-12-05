# Original FINAL01 Zayit validation phase close

At **2026-12-05 20:56:14 UTC**, only the following completed, reproducible Scaleway Mac2 validation output was retired:

`/Users/m1/validation/otz-final01-library-20261203/managed-corpus/Otzaria/Zayit/zayit-search-index`

The directory contained **74 files / 4,108,856,448 logical bytes**. Whole-volume free space changed from **9,140,609,024 to 13,250,056,192 bytes**, an observed gain of **4,109,447,168 bytes**. The measurement includes concurrent fleet activity; it is not an isolated block-accounting guarantee.

## Ownership and custody

The original FINAL01 producer completed its service campaign on 2026-12-03 with `FULL_V40_ORIGINAL_SERVICE_PASS`, source `1642d47a25b9ea34d6743b71fad3f046654dcbc4`. Its RESULT SHA-256 is `6ab50df2016325490800ce2766f230f8ae5225b75d4e605c88afd6a632e62f76`. Root, the user-assigned integration/release owner, explicitly transferred ownership of this exact obsolete output to the Core worker after the completed handoff and a fresh idle/pin/handle assessment. OWNER-TRANSFER.json preserves the exact scope and rationale; its SHA-256 is `75c6ef96712993f3f593782c47d5479ece8cbda6872f356a3405d4489838bf90`.

Before removal, the PRECHECK, ownership transfer, original RESULT, original installation manifest, index metadata and preserved-file inventory were stored in the existing encrypted archive and read back successfully. The original Mac1 helper returned **VERIFIED_OFFLOAD_OK at 20:54:35 UTC**:

`dev_archive_crypt:evidence/Maktabah/20261205-final01-zayit-phase-close/Otzaria-final01-old-zayit-phase-close-custody.tar.gz`

The plaintext archive is **30,553 bytes**, SHA-256 `ec6456dda0d0a484030497ae83a67547a543f744cf896acf50f69e19f956e5da`. Two prior Mac2 attempts failed with Drive 403 quota errors before verification. Their raw failures remain preserved. The existing Mac1 archive route succeeded after a small direct Mac2 transfer; no archive credentials, configuration, guards or policy were changed. The original archive helper appends the source basename; the second attempt corrected the initial redundant filename in the subpath, and the final verified key above is authoritative.

## Unchanged safeguards and preservation

The original mac-storage canonical-path, protected-path, pin, process/open-file/lease and no-follow inventory guards passed again immediately before deletion. The original helper hashes matched the read-only assessment. An actual nonblocking OS owner lock covered the mutation, the exact 74-file inventory matched, and Python's symlink-safe filesystem deletion was required. No pin, retention HOLD or access control was overridden.

All **199 canonical files** retained identical metadata, including the DB, lexical DB, compressed parts and source restore receipts. All **143 other files** in the original FINAL01 workspace also retained identical metadata, including the managed DB, installation records, sidecars, original source packets, binaries and raw test receipts.

Restoration is source-qualified by artifact `17cabb80e86ac8c2d1a3ce16a4e1457d4351709798f2b91a84120d4dd0c6c480`: **74 canonical compressed parts / 3,159,917,458 bytes**, original manifest SHA-256 `577176375f735af240d8a1e84f0a1ad23bf18018ae4c0f716e8acb142d8d8691`. All canonical metadata was still identical to the earlier fresh SHA verification preserved in commit `c567bfdd151fe05d3e6acba4447e735e7c582995`; the old installation manifest matched the canonical manifest exactly. No repeated full extraction or search test was needed for this phase close.

**This old extracted Zayit index is now absent.** Any future use must restore it through the original mechanism. Historical installation records and successful test receipts remain historical evidence; they do not assert a currently present index. No application, native engine or SQL acceptance was backfilled.

## Durable evidence

RESULT.json SHA-256: `e7c07ac6b82340ae7b04ab8a502bad475b13fe4d198f76ae8496d2ed5c4235e3`.

The final raw evidence packet is **36,947 bytes / 22 regular files**, SHA-256 `74f90a0d31421172f8677cfb9d0b25c858697670d0d56e0bdb566116a74ad95c`. It preserves the original records, both archive failures, successful original encrypted readback, exact assessment/apply scripts, owner transfer, fresh admission, preservation inventories and terminal measurements. Its file manifest was verified after direct Mac2-to-Mac1 transfer. No DB or index payload is included.
