# Six pinned SourcePackages containers: exact recovery custody

## Outcome

The existing encrypted HQ02 archive was fetched and fully read back on Mac1 on 6 December 2026 at 21:04:35 UTC. Its 392,746,519 bytes match SHA-256 b1e1da50101d880d08501e07c9591642a84affae1f7b7da93b71add1a86f1f93.

The two complete package containers were restored from their exact outer-archive members. The ZIP contains exactly the original SourcePackages.tar, whose complete payload SHA matches the separate TAR. Every regular payload in all 2,842 TAR members was read and hashed (227,285,756 regular payload bytes). No inner package checkout was extracted or changed.

The corrected metadata continuation completed at 21:09:17 UTC. It restored and compared all six original metadata variants exactly on Darwin: byte count, mode, uid/gid, birth time in nanoseconds, modification time in nanoseconds, flags, xattrs and ACL. Inode, ctime and access time are observation identities, not promised restoration attributes. The original six files and retained HQ07 reference pair remained unchanged.

**This packet does not authorize retirement, removal, renaming, source changes, native acceptance or a weaker admission gate.** The ancestor retention pin remains byte-for-byte intact. Its SHA-256 is 559a483c5fb733f0a6ce5c81d7f5ca796af7e0a16a9b896ffa99d14fb4399d0e.

## Original locations and payloads

All paths below are relative to:
/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01

| Closed original directory | Files retained |
| --- | --- |
| failed-original-hq02/inputs | SourcePackages.tar and 12763481138.zip |
| canonical-native-route-01/failed-original-hq-e4-02/inputs | SourcePackages.tar and 12763481138.zip |
| original-package-recovery-01/failed-original-hq-e4-04/inputs | SourcePackages.tar and 12763481138.zip |

| Container | Exact bytes | SHA-256 |
| --- | ---: | --- |
| SourcePackages.tar | 229,319,680 | 9326dcb5cd80169971c77abc6b063a3729927d235509bab47f4c22c5276bc8b4 |
| 12763481138.zip | 229,319,830 | 9c0eb8afe950b93d40ed78507da45a7050babc39945f7fa3ae47d29db1686fdd |

The retained reference pair is in original-package-recovery-03/failed-original-hq-e4-07/inputs. The aggregate six-file logical size is 1,375,918,530 bytes. No physical capacity gain is asserted.

The authenticated immutable recovery object is:
dev_archive_crypt:evidence/Otzaria/2026-12-06/e4c21e0a/hq02-original-68023/hq02-original-68023.tar.gz

Its original full archive has 235 members. The exact selected member names are failed-original-hq02/inputs/SourcePackages.tar and failed-original-hq02/inputs/12763481138.zip.

## Evidence correction and strict failure retained

Attempt01's original Python source observation contained exact integer nanoseconds. An intermediate JavaScript JSON.parse/JSON.stringify conversion rounded integers above Number's exact range. The first metadata restoration therefore matched that rounded transport copy, rather than the exact original source snapshot.

The subsequent strict source-identity comparison rejected it. That failure and the complete timestamp delta are retained. No source file was modified and no equality predicate was loosened.

Continuation metadata-exact02 transported the original Python stdout as opaque UTF-8 bytes, whose SHA-256 is 66d2fe915bb180d4c620990fe7792bb7f74532e0fc6ca71c1b856cef0679278f. Its source comparison passed for all eight original files. Only metadata restoration/final equality was repeated; the authentic archive download and full container/member byte evidence were reused. Attempt01's metadata-complete claim is superseded by metadata-exact02/RESULT.json.

## Execution and source scope

Mac1 execution root:
/Users/m1/builds/otz-pinned-sourcepackages-custody-e4c21e0a-01

Original readback admission retained 1 GiB own growth plus 4 GiB OS and all actual peers; 28,107,272,192 free bytes were observed. Lease 3f71f38489dd06bf1d48118c closed with exit0 and no remaining reservation at 21:04:40 UTC.

Exact metadata continuation retained 64 MiB own metadata growth plus 4 GiB OS and actual peers; 34,709,467,136 free bytes were observed. Lease c02e13e0186c6dfd89362f3b closed with exit0 and no remaining reservation at 21:09:17 UTC.

The original archive helper was /Users/m1/.local/bin/archive-object.py, SHA-256 349ddeef7939daec47d3685c2537b807cbff24de835ea2d31182d5f70b58defe. Its genuine VERIFIED_RESTORE_OK receipt, command, stdout and stderr are preserved. No credential material is included.

Mac2 application source remained prepared commit cfd745723ca6ed532b6c7b39e01c34c922bb42e1, derived from accepted product source 7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f. Current app source, Pods, DerivedData and native gates were not changed by this custody operation. HQ09 remains a separate genuine original app attempt.

## Later recovery or retention decisions

The original helper invocation is recorded in attempt01/ARCHIVE-GET-COMMAND.json. The complete source-path-to-archive-member map and exact metadata are in metadata-exact02/SOURCE.json. The Darwin metadata application and strict comparisons are preserved in metadata-exact02/restore-exact-metadata.py. Their source bytes must be transported without numeric reserialization.

Reconstruct payloads only into a new owned restore directory. Any later action on the six protected originals still requires the actual current owner/retention decision, the exact unchanged pin contract, and fresh process, handle, identity and dependency fences. This packet grants no deletion eligibility and does not alter an acceptance test.

EXACT-FILE-BINDINGS.json lists every retained evidence file's original byte count and SHA-256. Large text evidence is gzip-compressed losslessly with roundtrip verification; its original byte identity is listed separately. Original attempts remain on their Macs.
