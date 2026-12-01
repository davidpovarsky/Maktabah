# Sefaria catalog completeness: preserve offline discovery, reject partial deletion

## Failure and additive provider contract

The first independent empty-Otzaria fix is commit
`bf7438ee00f49220e0dd4d0baf6852abc21987ce`, based on R4
`989b22117c736f58b8fd28ce3a335a8e1e965901`.

The original registered `SefariaHybridCatalogStore` returns the available
installed work indexes when the source load fails and no valid retained catalog
snapshot exists. Its result previously had the same array shape as a complete
catalog. A nonempty installed subset therefore passed the background service's
COMPLETE catalog contract. Missing or corrupt catalog caches with a retained
Spotlight index could turn undownloaded works into deletion candidates.

The additive `LibraryCatalogSnapshotProviding` contract returns nodes together
with their actual origin:

| Original provider branch | Origin | Complete reconciliation allowed |
| --- | --- | --- |
| Source provider returns its full catalog, including its own cache | sourceCatalog | Yes |
| Original retained complete JSON snapshot | retainedSnapshot | Yes |
| Only available installed indexes | installedSubset | No |

This witness is attached to the specific returned value. It is not a mutable
last-result flag and is not inferred from counts, titles or installed packages.

The original `catalog(forceRefresh:)` continues to return nodes using precisely
the same source/cache/fallback control flow. Existing refresh scheduling,
serialization, file paths and snapshot-write behavior are preserved.
`MaktabahBackgroundLibraryService.catalog(for:)` asks the same original
`SefariaBackend.shared.catalog` instance for the complete result. It checks the
original cancellation/generation invocation before rejecting a partial snapshot.
The ordinary `books` / `sourceWorks` path still uses the coordinator and can
discover available installed works.

No index/manifest mutation logic, source provider client, shared storage, editor,
PBX membership, workflow or native target is changed. The two existing SDK-only
verification files gain only the original protocol input and a nonexecuted
provider declaration; no acceptance condition is removed.

## Actual original-provider regression

The original Hybrid provider, Sefaria model/DTO/identity code, JSON snapshot store,
background service/projection, and original Action/Background Core execute.
Remote HTTP, installed-package lookup, offline-index delivery, App Group and
engine composition are explicit fixtures. JSON snapshot reads/writes use owned
temporary directories through the real original snapshot implementation.

| Check | Original | Candidate |
| --- | --- | --- |
| Installed subset rejected by COMPLETE catalog service | FAIL | PASS |
| One installed index missing: partial result rejected | FAIL | PASS |
| Corrupt retained snapshot: fallback is discovery only | FAIL | PASS |
| Full source and retained full cache | PASS | PASS |
| Forced refresh failure retains identical full cache bytes | PASS | PASS |
| Ordinary installed-work catalog and background books | PASS | PASS |
| Missing source/cache/installed data throws | PASS | PASS |
| Original JSON schema/keys unchanged | PASS | PASS |
| Stale generation and cancellation rejected | PASS | PASS |

RED: `job_39f1aebc7ccf`, compile 0 / runtime 1, **8 passed / 3 failed**.
The provider, protocol and service were still the original first-commit source.
GREEN: `job_aedb5c39ae17`, compile 0 / runtime 0, **11 passed / 0 failed**.
Final service regression: `job_8c47f4239c6e`, compile 0 / runtime 0,
**17 passed / 0 failed**, including the first empty-Otzaria cases.

RED/GREEN Hybrid test fixtures, original Core source dependencies, linked objects
and resource-bundle hashes are identical. Exactly the three intended production
files differ. Both final suites capture identical production input hashes and
these bytes match the working tree at commit preparation. Validation occurs
before commit creation; the receipt's base HEAD is retained accurately.

| Candidate production file | SHA-256 |
| --- | --- |
| Source/ChavrusaText/SystemIntegration/Background/Integration/MaktabahBackgroundLibraryService.swift | `2d245fb402f3398739ff2d1fab8fa0519c5e7ac2e880dd8ffdf73cc6f836ea8e` |
| Source/LibraryBackend/LibraryBackendProtocols.swift | `c44d8268c1dfb60ebb2570639ae7b4fc9f8667153cdc6816f77d62e5213b9582` |
| Source/Sefaria/Reading/SefariaHybridCatalogStore.swift | `b84d5813a083aa056957dde38145219dac22e724e5f72ef902d6a7d7abd8d690` |

The existing original `await clearRefreshTask()` warning appears in both builds;
no unrelated refactor was made.

## Receipts and reproduction

- `hybrid-red-raw.json`: original immutable RED receipt, including raw provider output.
- `hybrid-red-summary.json`: strict extraction of the final JSON object from the
  original log, bound by the original receipt/log hashes. Original provider
  diagnostic lines precede the JSON. No behavior was rerun to create this summary.
- `hybrid-green.json`: candidate provider/service result.
- `service-green-complete.json`: final 17-case service result.
- The earlier `portable-red.json` / `portable-green.json` remain the separate
  first-commit empty-Otzaria evidence.

The committed portable runner now decodes the final JSON report after retaining
all original diagnostics. It also supports the actual original Hybrid provider:

```sh
python3 Tests/HQ/system-integration/spotlight/verify_background_catalog.py --suite hybrid --swift /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift --output /absolute/new/hybrid-receipt --scratch-path /absolute/shared-core-build
python3 Tests/HQ/system-integration/spotlight/verify_background_catalog.py --suite service --swift /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift --output /absolute/new/service-receipt --scratch-path /absolute/shared-core-build
```

A prior preparation attempt `hybrid-red-original` is retained separately: it
identified the original display-policy file needed by the actual Sefaria DTO
module. That compile failure is not counted as a behavioral RED result.

Evidence root: `/mnt/development/projects/otzaria-portable-source-stage-20261201/OTZ-PRO01-Spotlight-evidence`.
Toolchain: Swift 6.4.3, x86_64 Linux.
No network/Sefaria engine, Apple SDK, native app/extension, physical device,
Core Spotlight OS activation, signing or TestFlight acceptance is claimed.
The unchanged Spotlight index/routing component suites were not rerun.

## Remaining acceptance

R4 remains open for the coordinated composed native and real OS/runtime gates.
Full-cache freshness retains the original provider semantics; the new origin
witness establishes full versus installed-subset coverage, not a server revision.
Root OTZ-PRO-01 coordinates the same source into OTZ-PRO-03 and native validation.
