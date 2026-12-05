# Accepted Zayit validation index retirement

The release owner explicitly authorized retirement of the completed, recreatable Zayit validation indexes to free capacity for the actual application build. Only these exact Scaleway Mac2 directories were removed at 2026-12-05 19:21:24 UTC:

- /Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus/Otzaria/Zayit/zayit-search-index
- /Users/m1/validation/otz-final01-search-integration-82e3b3e5/index-owned

The managed index contained 74 regular files totaling 4,108,856,448  logical bytes. Its private APFS query clone contained the same payload plus one zero-byte Tantivy metadata lock. Both independent directory trees were idle, unpinned and owned by UID501. No source, database, lexical database, compressed part, test output, installation manifest, signing material or foreign workspace was removed.

## Measured result

Whole-volume free space changed from **11,378,745,344B to 15,488,028,672B**, an observed increase of **4,109,283,328B**. The two logical trees totaled 8,217,712,896B, but shared APFS blocks; they did not occupy twice the physical payload. RESULT.json retains separate before/after measurements for each deletion and the actual df output. Concurrent fleet activity means the whole-volume delta is reported as observed, not as an isolated filesystem accounting guarantee.

## Restoration and preservation

All 74 original compressed parts were freshly SHA-256 checked against both the original manifest and the prior successful restore receipt: **3,159,917,458B**, artifact 17cabb80e86ac8c2d1a3ce16a4e1457d4351709798f2b91a84120d4dd0c6c480. The already accepted original Library service publication proves the real 4,108,856,448-byte extraction and grouped publication; no new whole extraction was performed.

The complete canonical corpus remains at /Users/m1/validation/otz-final01-corpus-v40-20261203. All canonical file metadata remained identical before/after. The accepted managed DB at managed-corpus/Otzaria/seforim.db and all 11 remaining managed files, including lexical.db, installation records and original lock files, also remained identical.

The actual original Library 48.144s publication/rollback/fresh-process evidence (81d186e), original native Zayit 26-check production evidence (93987c3), and three-query/filter completion (d34277f) had already been pushed and accepted for their stated component scopes. Their original source, result pages, commands, hashes and logs remain preserved. Retirement does not rewrite or expand that historical acceptance.

**The two extracted Zayit validation indexes are now absent.** A later Zayit execution must restore the index through the original mechanism. A retained installation receipt is historical evidence and must not be represented as a currently available index. The separate Otzaria index was not extracted, changed or removed.

## Safeguards

The installed original mac-storage pin, active-process/open-file/lease snapshot, and no-follow ownership/inventory safeguards were used unchanged. Canonical path checks rejected symlinks, unexpected file types/owners/mounts and protected descendants. All expected filenames/sizes and the sole zero-byte query lock were verified; exact metadata fingerprints were rechecked immediately before deletion. Removal used the OS nonblocking owner lock and symlink-safe Python filesystem operation for the two explicit paths.

The automatic retirement queue supports archive files and merged worktrees under builds; it does not support these validation directories. An initial no-delete precheck stopped because mac-storage plan does not create an existing managed workspace lock. That failure is retained. The explicit, authorized non-queue validation retirement used its own nonblocking OS lock and the unchanged original inventory/pin/activity guards. No retention HOLD or actual platform-access rejection occurred, and no queue kind, policy or guard was modified.

## Raw custody

RAW-EVIDENCE.tar.gz is 20,394B, SHA-256 c95f1b23f4b9b246d65f8de44e4ce8b4660256bb4233fe294fb93e29cdab3f61. It preserves the initial stop, successful precheck, 74 source-part hashes, complete protected metadata, original helper hashes, exact inspection/removal scripts, terminal result and logs. All 12 members were verified after direct Mac2→Mac1 transfer. RESULT.json SHA-256 is 000ac3c37463dd9aedc73b031c898ccacefb016cbedda34ce95f1d045f7d1ce7. No corpus/index payload or credential is included.
