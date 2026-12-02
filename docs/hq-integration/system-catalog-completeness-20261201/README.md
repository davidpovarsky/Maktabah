# Complete catalog service: authoritative empty Otzaria

## Change and scope

Base: `989b22117c736f58b8fd28ce3a335a8e1e965901` (R4 stage).
Branch: `otz/pro01-spotlight-empty-catalog-20261201`.
Owner: OTZ-PRO-01 / `intents_extensions`; conversation
`conv-1a4dae15883246bfa65b1511034cdcc8`.

A successfully restored Otzaria database may have no books. The original provider
reads all categories and books and throws on read failure. The service previously
converted every zero-work result to `sourceUnavailable`, blocking the complete
empty snapshot needed to remove the last old Spotlight item, and hiding valid
categories-only trees.

The narrow service change admits an empty Otzaria result only after the existing
App Group/database preparation, complete provider read, generation/cancellation
checks and original projection validation. Remote/Embedded empty results retain
their prior unavailable behavior. No index store, manifest, cache, target graph,
storage engine, editor or upstream UI file changes are included.

## Reproduced failure and verification

| Original service contract | Before | After |
| --- | --- | --- |
| Successful empty Otzaria catalog | FAIL | PASS |
| Categories-only Otzaria, including empty book enumeration | FAIL | PASS |
| Last Otzaria work removed on next provider read | FAIL | PASS |
| 14 existing-behavior negative/identity controls | PASS | PASS |

The original production service, models, projection, Action Core, Background Core
and generated Core resource bundle execute. The explicit
`BackgroundCatalogProviderBoundary.swift` supplies provider/platform composition
because Google cannot execute the Apple app. Linux localization is a diagnostic
string boundary. The suite does **not** execute original SQLite/Sefaria providers,
App Groups, Core Spotlight, an Apple SDK or a native app/extension. Native and
physical acceptance remain open; the unchanged index reconciliation suite was
not rerun.

RED: job `job_ab8062953a8f`, compile 0 / runtime 1, 14 passed / 3 failed.
GREEN: job `job_da68cb455402`, compile 0 / runtime 0, 17 passed / 0 failed.
Toolchain: Swift 6.4.3, x86_64 Linux.
The exact fixture, dependency, linked original-object and original resource-bundle
hashes are equal between these two runs.

Original service SHA-256: `b93c5812cc09fdbdd7b9c63897675021d7ee68ef7690896f71e9cd6b95970480`.
Candidate service SHA-256: `b8b227a6da317c6e6851102aadc3cba0c81e54178ddc861165792584eda058f5`.

Run the committed verifier with a fresh output directory and the existing
portable Swift toolchain. The unchanged package dependencies are cached under the
supplied scratch path:

```sh
python3 Tests/HQ/system-integration/spotlight/verify_background_catalog.py   --swift /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift   --output /absolute/new/receipt-directory   --scratch-path /absolute/shared-original-core-build-directory
```

Full exact commands, source/dependency/test hashes and result arrays are in
`portable-red.json` and `portable-green.json`. Remote evidence root:
`/mnt/development/projects/otzaria-portable-source-stage-20261201/OTZ-PRO01-Spotlight-evidence`.

Two harness preparation attempts are retained separately under `red-original`
and `red-service`: the new Swift Build output layout and original resource-bundle
placement were resolved before the actual RED/GREEN runs. Neither preparation
attempt is counted as a behavioral catalog result.

## Original-provider completeness follow-up

The source audit at this base identified another independent issue:
`SefariaHybridCatalogStore.catalog(forceRefresh:)` returns the available installed
work indexes when remote loading fails and no retained catalog snapshot exists.
That nonempty subset currently passes the service's COMPLETE-catalog admission.
If the catalog cache is absent while the prior Spotlight index survives, omitted
undownloaded works can be treated as deleted.

The existing `LibraryCatalogProviding` result contains only nodes. Internal
`StoredCatalog` has `schemaVersion`, `savedAt` and `nodes`, but no result
provenance is exposed. Nonempty counts or titles cannot authorize deletion.
Ordinary offline discovery continues. The separate additive provider snapshot
contract and its original-provider regression are documented in
[SEFARIA_COMPLETENESS.md](SEFARIA_COMPLETENESS.md). Native R4 acceptance remains open.

Source audit: `provider-completeness-audit.json` under the evidence root,
SHA-256 `59c9d28b96aa480e7fd667a9571fe9acf9588feb35957ce284cc0ce47616617b`.

## Publication and acceptance

All 40 workflows were inspected at the base. This branch matches only the generic
Zayit push event, whose two path filters are untouched. No native build, tag,
release or workflow dispatch is requested by this change. Parent OTZ-PRO-01 owns
Windows publication and composed native validation. R4 stays open.
