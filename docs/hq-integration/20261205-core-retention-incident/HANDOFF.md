# Core retention response to the 2026-12-05 output disappearance

## Observed scope and conclusion

This is an incident-linked retention and metadata handoff, not a new test result or a causal attribution. The integration coordinator reported that the SDK producer's completed Debug DerivedData and a tracked workflow containing `derived` in its name were absent between 22:26 and 22:37 UTC. SDK and Reader separately investigated those paths and controller/test behavior. This lane did not repeat that investigation or claim to identify the actor.

Read-only policy inspection at 22:48:35 UTC distinguished actual storage-budget leases from retention. Targeted Core metadata inspection at 22:57:16–22:58:33 UTC found the canonical v40 database, lexical database, compressed original inputs, managed pair, prepared Otzaria index, original native executables and both release engine archives present at the expected sizes. No database, index, framework or compressed payload was rehashed or executed for this inspection.

At the coordinator's explicit instruction, the original marker mechanism was applied at 22:59:32 UTC on Mac2 and 22:59:35 UTC on Mac1. All 20 markers across ten narrowly identified existing roots were created using O_CREAT|O_EXCL; no existing marker was replaced. The original mac_storage.pinned() returned true for every protected root. Canonical v40 and the Git object donor explicitly declare shared consumers and coordinated release, not exclusive ownership.

## What exists

| Host | Existing required input/output | Metadata observation |
| --- | --- | --- |
| Mac2 | /Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db | 4,355,063,808 bytes |
| Mac2 | Same canonical root, lexical.db | 57,122,816 bytes |
| Mac2 | Same canonical root, original DB parts | Two parts, total 2,129,902,636 bytes |
| Mac2 | Same canonical root, otzaria-parts | All 15 .zst inputs, total 4,150,325,346 bytes |
| Mac2 | Same canonical root, zayit-parts | All 74 .zst inputs, total 3,159,917,458 bytes |
| Mac2 | /Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus/Otzaria | DB 4,355,063,808 bytes and SearchResources/lexical.db 57,122,816 bytes; installation sidecar present |
| Mac2 | /Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/index-owned | Original eight payload/metadata files total 5,696,232,860 bytes, plus two zero-byte original lock files; 5,696,232,697 extracted bytes was the original prepared payload declaration before the 163-byte engine metadata |
| Mac2 | /Users/m1/validation/otz-final01-search-integration-82e3b3e5/zayit-service-native | 45,486,680 bytes; original query/locator evidence retained |
| Mac2 | /Users/m1/builds/otz-integration-release-82e3b3e5/local-engine-artifacts | MaktabahZayitSearch.xcframework.tar 123,811,840 bytes; OtzariaSearchEngine.xcframework.tar 201,912,320 bytes |
| Mac1 | /Users/m1/builds/otz-integration-otzaria-host-mac1-82e3b3e5/source/Vendor/OtzariaSearchEngine/ios_bridge/target/debug/libotzaria_search_engine_ios.a | 338,793,736 bytes |
| Mac1 and Mac2 | Original three host programs at native-binaries-attempt02 and transferred production/bin respectively | Bridge 79,570,376 bytes; occurrence 79,720,680 bytes; prepare 82,509,136 bytes |
| Mac2 | /Users/m1/builds/otz-integration-otzaria-cancellation-82e3b3e5/native-library/libotzaria_search_engine_ios.a | 338,793,736 bytes |
| Mac2 | /Users/m1/builds/otz-integration-otzaria-production-82e3b3e5/dependencies/libzstd.1.dylib | Private original dependency still 635,280 bytes; not a fresh binary/hash admission |
| Mac1 | /Users/m1/builds/otz-integration-search-82e3b3e5/.git/objects | Required shared object directory exists; owner-review/source/.git resolves through its worktrees/source and commondir |

The initial Mac1 probe incorrectly treated the owner-review worktree's .git file as a directory and raised NotADirectoryError. Its failure is preserved. The corrected read used the real gitdir and commondir files and verified the existing shared object directory. It did not repair Git or change refs.

The initial Zayit probe omitted the original `build/` component and reported ENOENT at Vendor/ZayitSearchPort/MaktabahZayitSearch.xcframework. The actual existing path is Vendor/ZayitSearchPort/build/MaktabahZayitSearch.xcframework on both Macs; both release archive tar files also exist. This was a path error, not evidence of an artifact disappearance.

Earlier explicitly accepted retirement of the own Zayit extracted indexes, the separately authorized old FINAL01 Zayit index and completed Cargo compiler intermediates remains intentional phase-close history. They are not counted as new missing artifacts. This operation performs no new retirement.

## Original retention mechanisms

### mac-storage

Actual script: /Users/m1/.local/share/mac-storage/mac_storage.py.

- leases() counts only a running record with a live parent PID or child PID. A completed compiler lease is no longer a storage-budget reservation and is not persistent retention.
- pinned(path) checks the path and its ancestors up to, but not including, HOME for .storage-pin, .storage-keep or .storage-active. Presence is the original contract; contents and expiry are not interpreted.
- There is no pin CLI subcommand. Marker files are the original supported mechanism, also exercised by the existing self-test. We used .storage-pin and did not change the implementation.
- Any managed DerivedData outside a pinned workspace needs protection at its own actual output ancestor; a workspace's budget lease does not automatically preserve disjoint outputs.
- The pressure helper's non-ephemeral completed-job retention is finite: under urgent pressure it can consider known cache outputs after 1,800 seconds. ephemeral=false is not permanent retention.
- Original cache and explicit-retirement paths check pins, current workspace/process/lease state, original locks and open handles. Explicit retirement also requires original owner/retention/source/archive evidence. No guard or policy was changed.

Exact script SHA-256: 612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9. Mac1 and Mac2 readback were byte-identical.

### Separate fleet worker

Actual script: /opt/fleet-maintenance-26h/fleet26h-20261204T1425Z/worker.py, version1.1.0.

The separately configured worker recognizes .fleet-preserve and .no-cleanup ancestors. It does not share the mac-storage marker names, so we added the two original mechanisms' respective markers. The observed config protects the complete builds, caches, validation and other source roots, and only permits reviewed retirement under /Users/m1/archives or /Users/m1/fleet-retirement. Its candidate gate rejects Git ancestors, symlinks, mismatched identity, open files and unreviewed owner releases; only a single-link regular file can be retired. Its configured deadline ended at 16:25 UTC, before this incident.

Exact script SHA-256: 0542c506307cf7a3c8f6d01267dc9d70dc09d7a59784ac9668240e492b96f08f.

The observed current policy does not authorize recursive removal of the producer directory or deletion of its tracked workflow. This does not establish which actor or historical command removed anything. The markers are cooperative safeguards used by these tools, not filesystem access-control protection from arbitrary writers.

### Services observed, not changed

| launchd label | Identity / configured command | Actual sampled state |
| --- | --- | --- |
| com.scaleway.mac-storage | m1:staff; /Users/m1/.local/bin/mac-storage maintain --daemon --seconds 180; RunAtLoad; interval300s | Loaded, not running at inspection; 544 runs; last exit0 |
| com.itorah.fleet-maintenance-26h-20261204-worker | root; /usr/bin/python3 plus the exact worker/config above | Loaded, not running; two runs; last exit0; configured deadline passed |

No service was stopped, reconfigured or restarted. No process was killed. No cleanup command, broad storage scan, new compiler, simulator, engine run or index extraction was performed.

## Retention publication and limits

RETENTION-Mac1.json and RETENTION-Mac2.json give every actual marker path, original before/after pinned result, bytes, timestamp and SHA. Markers remain local and outside tracked product changes. The two markers at the original Zayit Git workspace root are intentionally untracked operational files; they must not be included in a product commit or removed by a generic clean operation.

The raw packet retains the exact inspected policy code, service observation, targeted metadata, the failed initial probe and the exact marker scripts/results. POLICY-IDENTITY.json binds policy/config source hashes and observed deadline. RAW-MANIFEST.json hashes every packet member. This handoff adds only documentation/evidence.

Payload sizes and lstat observations show presence, not new cryptographic integrity or test acceptance. Existing exact-source native/source/SQL receipts remain the acceptance evidence. All previous failures and native acceptance boundaries remain unchanged.

Packet SHA-256: 62c3f717c4bb1149be05c2004d429728d9ce1eb2e8bc726a6d58e0cbbb9336e3; 40446 bytes; 16 exact members verified by readback.

The first publication attempt stopped at ordinary Git sparse-checkout admission before a commit. Its exact failure is retained in PUBLICATION-ATTEMPT01.json; the next operation explicitly stages only this new evidence directory with git add --sparse. No product, policy or Git protection was disabled.
