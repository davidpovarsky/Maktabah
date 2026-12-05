# Original full-v40 Library runtime acceptance

## Result and scope

**FULL_V40_ORIGINAL_SERVICE_PASS**, executed once on Scaleway Mac2 on 2026-12-05, 18:04:46–18:05:34 UTC. The original FINAL01 gate had previously reached compile-only. This continuation compiled the gate against the integrated source and completed its original runtime checks. No product code changed.

Source: `5a207a7daabf9fe69b1fa9fc657f30819540d450` (integration release branch). Parent reported Source/Vendor/project equivalence to its later `363ecb9` release head. The exact source inputs, bytes and hashes are in INPUTS.json. There are 31 repository inputs: 30 application source files, including the original background module source, and the existing Vendor/OtzariaDataProfileTests/AppConfigShim.swift. Two unchanged original acceptance boundary/driver files complete the compiler closure.

Compared with original FINAL01 source `1642d47a25b9ea34d6743b71fad3f046654dcbc4`, five inputs changed and the original ITorahAppGroupIdentifiers.swift was added because the current shared container refers to it. SOURCE-CLOSURE.json records every before/after hash. The prior compiled background module was admitted only after its source and retained artifact hashes matched; the original runner independently checks this admission. No constants, engines, SDKs or installer implementation were recreated.

## Actual checks

- Real canonical v40 database: 4,355,063,808 bytes, SHA-256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`. The prepared copy was hashed again by the original gate. The existing verified restoration/quick_check receipt was reused.
- All 74 original Zayit package parts had their compressed size and SHA-256 checked, then were expanded by the original streaming extractor into 4,108,856,448 bytes. The original index/database identity validators checked the pair.
- Original grouped publication completed. An unrelated process was rejected while publication was pending. A retained publication admission was rejected after its callback expired.
- A second complete prepared pair triggered the gate's original injected activation error. The original rollback reactivated the previous pair: both previous inodes and both sidecar contents were restored, and the incomplete-generation fence was removed.
- A separate fresh process, run under `sandbox-exec` with network access denied, restored the managed database through the original access controller. Original offline Zayit artifact status was ready. SQLite was opened read-only and returned 8,259 books and first line ID 1.
- Canonical source corpus inode, size, mtime and link count remained unchanged for the DB, lexical DB, manifests and restoration receipts. Runtime checks read its package parts. All mutation was under the expressly isolated managed root.

Publication took 44.543 seconds; the network-denied fresh process took 3.376 seconds. Supervisor wall time was 48.144 seconds. All child processes exited. Raw command logs and the original RESULT/COMPILE-RESULT are retained.

## Capacity and retained paths

Runtime root:
`/Users/m1/validation/otz-final01-library-integration-82e3b3e5`

Canonical source, preserved:
`/Users/m1/validation/otz-final01-corpus-v40-20261203`

Managed pair, preserved for subsequent read-only application/search consumption:
`/Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus`

RETENTION.json records 85 retained managed files and 8,521,070,620 logical bytes. This is not a unique physical-block count. A preflight using the same Foundation FileManager.copyItem API and the actual 4.355GB DB measured a file copy in 0.000888 seconds with a 4KiB free-space delta, followed by a directory copy in 0.000374 seconds with no free-space delta. Source metadata was unchanged and copies had independent inodes. Only these newly created capacity probes were removed. No canonical or runtime corpus was cleaned up.

Admission used this observed APFS copy-on-write behavior, 4.109GB of new extracted index data plus lexical/metadata margin, and the concurrently coordinated SDK reservation of 20GiB. Whole-volume free-space changes cannot be attributed solely to this run because Apple runtime download activity was concurrent.

## Exact runtime command

On Mac2, from the runtime root:

```sh
python3 /Users/m1/validation/otz-final01-library-integration-82e3b3e5/run-full-v40.py --run-only
```

The unchanged runner launched:

```sh
/Users/m1/validation/otz-final01-library-integration-82e3b3e5/FullV40PublicationAcceptance publish /Users/m1/validation/otz-final01-corpus-v40-20261203 /Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus /Users/m1/validation/otz-final01-library-integration-82e3b3e5
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' /Users/m1/validation/otz-final01-library-integration-82e3b3e5/FullV40PublicationAcceptance verify /Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus /Users/m1/validation/otz-final01-library-integration-82e3b3e5
```

Both use `OTZARIA_DATA_PROFILE=production`. The original publish timeout is 1,800 seconds; fresh-process timeout is 120 seconds. The run completed normally without timeout. Mac1 compiled the source in 12.098 seconds using the original Swift 5 mode and the exact command retained in COMPILE-RESULT. Both hosts run macOS27.0. Linked zstd was 1.5.7 at compilation and compatible ABI 1.0.0 / zstd1.6.0 at runtime; RUNTIME-ADMISSION records the actual runtime dylib hash.

## Custody and reproducibility

- Runtime binary: 4,084,704 bytes, SHA-256 `5f276733556fe20700041d3d08ddd02c9c7269237fa8c5e38185be580225f632`.
- Original gate SHA-256: `9fb92b6a9f77ee4a9a96e896fb8a32958b1212d5b8c52eb1dc594e4f75a373c7`.
- Original runner SHA-256: `1ceac6a80794d52f538cd6b38dd1cb3cfa1421232143bde130c645a3b2e7aff5`.
- RESULT.json SHA-256: `0112f84a838fe287b67386e4a486d467aac95d401023489e48eef909c0a645d0`.
- RAW-EVIDENCE.tar.gz: 21,274 bytes, SHA-256 `366caf1532804479d784da03ae43ddceb201f57b23c034b0378f2732d3839f94`.

EVIDENCE-MANIFEST.json indexes the untouched original raw receipts. The original unmodified gate, fail-fast application boundary and runner are retained in original-gate/. The complete small native packet remains on Mac1 at `/Users/m1/builds/otz-integration-library-82e3b3e5/build/Library-current-original-native.tar.gz`. Direct Mac-to-Mac Sentinel POST transfer verified packet and binary hashes before extraction. No Google staging or full corpus transfer occurred.

To prepare a new run, export the pinned repository files listed in INPUTS.json into a fresh packet's source/ tree; add the two original Swift gate files there, put the original runner and INPUTS.json at its root, and use the original compile-only mode. Preserve that result as COMPILE-RESULT.json before run-only. Check actual corpus receipts, source hashes, fresh isolated root and live capacity first. Do not rerun this accepted gate merely to regenerate a receipt.

## Limits and next gate

This is original native Library service acceptance, not signed-app, App Group entitlement, UI, network download/resume, native search-engine query, cross-version user-data migration, arbitrary power-loss recovery or full-project acceptance. The rollback case uses another prepared copy of the same canonical release and proves inodes/sidecars are restored after an actual activation failure. The original application/UI entry points fail if invoked in this component boundary. Existing SQLite lifetime and fixture-native search suites were not replayed.

The preserved paired production index is now suitable for a separate, source-qualified native production-search gate. That follow-up must use the original Rust/Swift mechanisms and may not relabel this service readiness result as search-query or application acceptance.
