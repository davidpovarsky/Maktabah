# Real v40 storage source compatibility

## Accepted scope

On 2026-12-01 the complete changed `ITorahSharedContainer.swift` and the original supporting files compiled and executed against the original full v40 SQLite corpus on Google Cloud: **2 PASS / 0 FAIL / 0 SKIP**.

The tested storage source is byte-identical to commit `9c0ca95609a7b0f77baa5d3188eca91bf97f4232`, SHA256 `c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313`. The 4,355,063,808-byte database was restored and verified as SHA256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`.

This accepts the original full corpus through the legacy, absent-installation-manifest validation path. There was no genuine `seforim-installation.json` beside the retained source, and none was manufactured. It does not accept native installation/update, an installed-manifest writer round trip, application opening time, search-engine/index compatibility, Darwin cross-process locking, or native UI behavior.

Primary evidence: [validator result](validator-run/RESULT.json), [case output](validator-run/execution.stdout.log), [restore result](public-recovery/RESULT.json), and [custody handoff](CUSTODY.md). The historical component report remains unchanged in the parent directory.

## New executable checks

| Complete production API | Corpus | Outcome | Observed elapsed seconds |
| --- | --- | --- | ---: |
| `validateTrustedInstalledDatabaseForStartup(at:profileID:)` | Original full v40; production profile; installation manifest absent | PASS | 0.002164006233215332 |
| `isDatabaseValid(at:profileID:)` | Same exact file and profile | PASS | 32.524505972862244 |

The execution used Swift 6.4.3 in Swift 6 mode, one compile job, Linux Foundation, and the real SQLite 3.45.1 library. The runner copied and hash-checked the entire product file and the original DataProfile, Registry, ArtifactStorage and existing AppConfigShim support. It did not extract validation methods or reproduce them in Python.

The existing AppConfigShim supplies the standalone test's application-support directory lookup. Consequently this is whole-file component execution, not application-target linkage or App Group entitlement validation.

Compilation took 6.993356680002762 seconds; executable execution took 32.60566654999275 seconds; the complete driver took 41.91245020100905 seconds. These are observations from this single run on a shared Google host and are not cold native opening measurements. Peak RSS was **NOT_RECORDED**. No rerun was performed to add metrics.

The database remained mode 0444. Its size, inode, device, mtime and ctime matched the completed hash proof before and after execution. Its directory contained only `seforim.db`; no SQLite sidecars or installation metadata appeared. The validator reused the completed restore hash proof and unchanged identity rather than rehashing 4.35 GB again.

## Provenance and bounded recovery

The retained Windows source was found at `C:\Users\DAVID\Code\Maktabah-unified-study-full-v40-20261129\seforim-schema7.db.zst`. Its one complete readback hash matched the original v40 combined compressed hash: 2,129,902,636 bytes, SHA256 `39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587`. Source identity remained unchanged during the later copy attempt. The source hash and transport receipts are retained byte-for-byte in gzip files under [windows-original](windows-original).

An authorized transfer over the existing pinned Windows SSH route was too slow. Only its owned SSH child was stopped. The receiver was confirmed quiescent, and its 155,639,808-byte prefix was preserved. A separate bounded Windows range read verified that this exact prefix matched the beginning of the retained original archive; the full Windows hash was not repeated.

The sole replacement restore job fetched the same official release assets directly on Google. It checked the current release ID 455390662, tag `v40-20261123094345`, asset identities and manifest hash before retrieval. The retained prefix was reused in part 000 only after the original-range proof. The server returned the exact requested range, HTTP 206, `bytes 155639808-1992294399/1992294400`. Part 001 also returned the exact requested range. Newly downloaded public payload totaled 1,974,262,828 bytes.

Both complete parts were verified individually, and their ordered combined stream was read back and verified against the original compressed SHA256 before decompression. The job streamed the parts through the original Zstandard decoder format with a 128 MB maximum window, then verified the entire decoded database. It created no assembled compressed duplicate and no index. The original Windows archive and the stopped transfer prefix remain available.

| Payload | Bytes | SHA256 |
| --- | ---: | --- |
| Part 000, asset 782942221 | 1,992,294,400 | `91a9985084e5217b661664c3b53c357aaf354498752bf9f7c55d93581dcc9c33` |
| Part 001, asset 782993890 | 137,608,236 | `a5469c776bae891d49dfcf33986474416b56ee739c4b0fba37ef7eb9ec53af1a` |
| Ordered compressed source | 2,129,902,636 | `39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587` |
| Decoded original database | 4,355,063,808 | `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01` |

The restore completed at 19:31:19.308625 UTC in 570.8973987710051 seconds. Available disk space at that instant was 14,339,911,680 bytes; this is a dated observation on a shared host, not a future reservation. Initial admission and later restore admission are separate dated receipts. In particular, the initial `public_downloads: 0` field describes the original private-transfer admission, before the separately authorized public restore.

## Exact receipts and retained failures

| Receipt | SHA256 |
| --- | --- |
| Windows original source hash | `91b06cbd051ab3aeec57204e69f566022a39fc54f5fd5df4b8b6ee6de493c035` |
| Completed public restore | `64fbc19b7463a913ce14f9ac489155591abdffa40b0813e43a64ae488380318f` |
| Completed full-source production execution | `dd5bcf2846e3f799db68e746614170d6281b8c2068346f110aad363430608365` |
| Production executable | `760fdc06c8620087811eea67435fa06b3db3a4f01277d10a451d2767040386d7` |

Sentinel jobs: Windows hash `job_24a41bab8ec4`; deliberately stopped private transfer `job_9b50fe8db66a`; original prefix proof `job_b7d1cd26f137`; completed public restore `job_ef82b0e1ec82`; completed production execution `job_36b9de24be3e`.

The stopped private transfer's failure receipt is retained. It is a transport outcome, not a failed product check. Its executed Windows sender had CRLF/no-final-newline serialization, SHA256 `615781e913b3dd08f958a63635dfadb044810ffb578017beaab8aa4b2904a196`; those exact bytes are preserved under `windows-original/send-retained.executed.py.gz`. The checked-in LF helper has a different hash, explicitly recorded in the evidence index. No claim of byte equality is made.

## Reproduction and remaining handoff

The completed new execution command was:

    python3 Tests/HQ/otz-pro02-library-20261201/production/run-production.py

The runner intentionally refuses an existing output directory. The closed results must be reused for this exact source and corpus, not overwritten or rerun for routine integration. The restoration and private-transfer helpers also retain explicit paths and preconditions for this bounded recovery; they are evidence tools, not app installer replacements.

The earlier original/candidate 84-case comparison and historical 79/79, 37/37 and 10/10 results were not rerun. This follow-up adds the two real corpus checks only. No application data, user settings, search packages, shared editor storage or source implementation changed in this evidence follow-up.

Root owns any Apple dispatch. [APPLE_TYPECHECK_INPUTS.json](APPLE_TYPECHECK_INPUTS.json) identifies the existing five-file candidate closure suitable for a new direct SDK typecheck. The frozen Apple `run.py` executes the 84 controls and must not be used for typecheck-only work. Apple typechecking, if completed separately, still does not execute Darwin locks, App Group migration, an installed production manifest, native UI or final release gates. OTZ-PRO-03 owns those acceptance and release decisions.
