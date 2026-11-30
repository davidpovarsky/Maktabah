# Background system actions

Source baseline: `914ac2e359a9430999638235dc99e74f4fd951ff`.

## Ownership recorded before implementation

- `Source/ChavrusaText/SystemIntegration/Background/**`: new downstream system integration, portable action policy and stable identities, original-engine process composition, thin App Intents.
- `Source/LibraryBackend/BackendCoordinator.swift`: existing downstream coordinator. Add an explicit initial backend for isolated process services; preserve the original initializer defaults and all foreground switching behavior.
- `Source/LibraryBackend/BackendComposition.swift`: existing downstream composition. Reuse its exact registrations for an injected coordinator; no additional engine or source store.
- `Source/SefariaEmbedded/Runtime/SefariaExpoLifecycleAdapter.swift`: existing downstream host adapter. A retained nonvisible original React root is required for an extension-safe bootstrap; no replacement runtime or scene.
- Project membership, entitlements, app launch hooks, extension targets and central localization are owned by the root integration agent.

The portable module depends on OtzariaActionCore. It grants read/discovery scopes only, always requests headless execution and supplies no UI command sink. The production composition uses the original source providers, data-profile identity, resource witnesses, resolver, and installed search preparation. A failed or unavailable source is reported as such; it is never replaced by another backend.

Complete catalog reads are reserved for indexing/reconciliation. A truncated result must never authorize deletion of indexed items. Shortcut lists and text output are explicitly bounded.

## Verification

Implementation and acceptance evidence will be recorded after the corresponding checks. A portable test is not evidence that an Apple extension, native App Intent, or cold embedded runtime has executed.
## Additional original storage seams authorized for R2

- `Source/Otzaria/Core/OtzariaSecurityScopedBookmarkStore.swift`: original selection owner publishes its opaque bookmark and clear tombstone to the app group, without a second selected source.
- `Source/Otzaria/Core/OtzariaDatabaseAccessController.swift` and its original `OtzariaAppContainer.swift` bridge: observe cross-process selection revisions; do not publish a managed selection or clear the original view before its shared tombstone commits.
- `Source/Sefaria/Offline/SefariaOfflinePaths.swift` and `Source/Sefaria/App/SefariaBackend.swift`: preserve existing complete downloads and atomically move the original directory into shared storage; blocked migration cannot be exposed as an empty successful extension library.

`textPreview(at:maximumSegments:)` exposes the original section plus `isTruncated` and `totalSegments`. The convenience `text` is a bounded preview. Over-64-KiB source+translation payloads throw instead of cutting a segment. Original previous/next locators remain intact. The Get Passage Text intent separately returns the original Core truncation dialog.

## Extension source and target requirements

The original engine closure includes LibraryBackend models/protocols/coordinator/composition, all Otzaria Action integration files, the original Otzaria bridge/storage/SQLite/read/search providers, and the original Sefaria source directories (App, Network, Domain, Reading, Offline, Downloads, Cache). Embedded additionally requires its App/Adapters/Bridge/Runtime and the real Vendor/SefariaMobile/Integration/iOS bridge Swift and Objective-C registration files.

Link OtzariaActionCore, MaktabahBackgroundCore, ZIPFoundation, TorahInspectorCore, and the real OtzariaSearchEngine.xcframework. Embedded must link React/Expo/Hermes through the existing Pod setup and include the same main.jsbundle/assets. Each host needs dictionary.json, Acronyms.json, and the same OtzariaDefaultDataProfile/active profile resource as the app. Merely making canImport branches false is not an implemented engine.

Set MAKTABAH_EXTENSION on extension Swift compilation. This excludes the original coordinator's app-navigation adapters and Expo app-window branch. The headless bootstrap never calls ExpoKVCSupport (that helper belongs to MaktabahApp and accesses UIApplication). The extension calls the same original factory and runtime handshake.

After shared Legacy Sefaria migration, extensions keep canonical installed packages/state in the shared root. Original on-demand expanded-book cache and staging use the extension's disposable Caches directory, with archive file-identity witnesses. Extensions validate but do not repair installed-state.json or clean the app's staging.

## Verified and remaining

Fourteen tests passed on Windows Swift 6.3.3 and on actual Mac Swift 6.4/Darwin. They exercise original ActionExecutor policy/outputs through controlled source ports, and real file moves/receipt recovery/tombstones. They do not claim a live corpus read.

Actual iPhoneOS 27 SDK checking passed for the new intent APIs, source models, identity adapter, service, bookmark owner and offline paths with an explicit provider type boundary. This found and fixed the nested session's MainActor isolation. Use Verification/verify_sdk.py to reproduce on an integrated source; its receipt identifies every source hash and explicitly reports that providers were not executed.

Full original-provider extension linking, cold engine execution, shared Embedded JS data paths, device behavior and TestFlight acceptance remain integration gates. They are not replaced by these tests.

## 2026-11-30 Embedded storage follow-up ownership (before edits)

| Path | Ownership and origin | Authorized minimal edit | Verification |
| --- | --- | --- | --- |
| Background/Core/BackgroundSharedStorage.swift | Downstream, c6086d0 | Reject symbolic link leaves while accepting OS container ancestor aliases | Actual Darwin migration tests |
| SefariaEmbedded/Runtime/SefariaExpoLifecycleAdapter.swift | Downstream composition, c6086d0 / pinned914ac2 | Remove main-app KVC dependency in headless host; prepare original shared corpus before JS imports | Actual extension compiler required |
| SefariaEmbedded/Runtime/SefariaEmbeddedSharedStorage.swift | New downstream original-source path owner | Atomically migrate only original Documents/library; preserve app expansion/history/auth defaults | Same migration helper plus SDK/path tests |
| Vendor/SefariaMobile/Integration/iOS/ChavrusaSefariaBridgeModule.swift | Existing downstream native bridge from pinned914ac2 | Export immutable original-library path constants before JS facade imports | Original React/Expo host gate required |
| Vendor/SefariaMobile/Integration/metro.config.embedded.js | Existing downstream build composition from pinned914ac2 | Apply explicit hash-bound path-only patch through original transformer | Original Metro bundle, input/output hashes |
| Vendor/SefariaMobile/Integration/JS/ChavrusaStoragePaths.js; Integration/Patches; Integration/Transformers | New downstream path adapter and reviewed patch input | Inject paths only; retain original readers, downloader, archive schema and upstream gitlink2fd173a5 | Exact pinned-input drift rejection and native publication gate |

The existing reviewed-vendor contracts bind historical Git blobs, patches and source trees. They are retained unchanged. The new source inputs require a new current-source admission profile; their hashes and actual rebuilt bundle cannot inherit the historical bundle acceptance. No upstream sync, global filesystem alias, history/auth migration or runtime-method replacement is introduced.
Follow-up correction evidence: actual Mac Swift6.4 SDK host job job_07e3a419421c executed all16 package tests successfully, including OS ancestor alias acceptance and symbolic source leaf rejection. This is source migration behavior evidence, not an Expo link/runtime claim. The headless constructor no longer calls the main-app-only ExpoKVCSupport helper.
