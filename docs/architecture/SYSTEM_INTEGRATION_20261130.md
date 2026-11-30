# System integration: staged delivery (2026-11-30)

## Owner request and scope

The owner authorized implementation, isolated parallel ChatGPT agents, integration, native validation, signed TestFlight delivery after each accepted stage, and deletion only of confirmed inactive reproducible or backed-up data when capacity requires it. No additional approval pause is introduced. Existing source and release acceptance checks remain required.

The product is אוצריא (Maktabah / ChavrusaText). Preserve the current native interface, Hebrew/RTL and existing English strings, original engines, profile/data owners, and source-qualified identities. Otzaria, legacy Sefaria, and embedded Sefaria are distinct providers. Do not silently substitute them.

## Exact starting point

- Fork: davidpovarsky/Maktabah.
- Starting branch: codex/unified-study-layouts-20261129.
- Clean starting HEAD: 914ac2e359a9430999638235dc99e74f4fd951ff.
- Latest original upstream observed: bismillah-100/Maktabah @4203de5fd77beb119e5826e039be1a61325f7be0.
- Verified local merge base: a0ed0df908a6cb38bc459d4baaeb400f447b2fc4.
- Product source recorded by preceding Study work: 1372dd51dcd86e87ca2cbbae2b49ede0f26e520d; Source tree fb2029be363196850e524c50c686245ce74eac01.
- Four portable suites and focused Apple typechecks are useful prior evidence, not full application or release qualification.
- Existing Study release producer has separate ownership. Do not modify its active worktree, terminate its processes, duplicate its run watchers, or claim its pending tests passed.

## Delivery sequence

| Stage | Increment | Required observable acceptance |
| --- | --- | --- |
| SYS-00 | Verified buildable baseline, ownership, signing/targets/capacity | Exact source and dependencies; honest native/release state; no missing gates |
| R1 | Native live menu hierarchy | Active-scene book/category/TOC content inside menus; lazy population; original reader opens exact selection; keyboard, RTL, cancellation and provider errors |
| R2 | Background App Intents and entities | Cold Shortcuts execution without main-app foreground; real data from all three original providers; stable entities, bounded results, offline and cancellation |
| R3 | Native Share and Action extensions | Safari/Notes supplied content enters compact original search/source UI over host; result returned through extension context; no main-app launch needed |
| R4 | Core Spotlight and Quick Look | Stable deduplicated work/category indexing; incremental update/delete/reindex; real Spotlight invocation and compact original source preview |
| R5 | Background notes/bookmarks writes | Existing typed original store/profile transaction; cross-process consistency and idempotence; actual original editor reuse where editing UI is needed |
| R6 | Hanlin/snippets/completion | Original approved engine integration, useful result snippets, complete system-surface regression and final signed distribution |

Each accepted increment gets its own commit/source identity and TestFlight build. Archive/export/upload and App Store Connect processing VALID must be observed before calling a release delivered. Physical-device acceptance is recorded separately from simulator acceptance. Later source changes invalidate earlier source-bound qualification where relevant.

## Architecture

All surfaces call the existing action/provider contracts. A process-local headless composition selects an explicit backend without changing a foreground scene or a global preferred backend. Shared App Group containers are the cross-process data boundary; singletons are not shared between processes. Only requested, bounded content is loaded for an extension.

Screen navigation remains the existing deep-link/router path. Business actions return typed data in the background. Existing published foreground intent identities stay compatible.

Share/Action extension UI is compact composition of original presentation/renderer and original services. System extension lifecycle, supplied item-provider input, cancellation and returned output are owned by a thin downstream adapter. Do not embed a second search engine, reader, note store, or arbitrary host-screen access.

Spotlight work identity is distinct from catalog occurrence identity: one canonical indexed work per backend-qualified source; categories use full path identity. Index changes reconcile a durable manifest. Native Quick Look searchable-item preview is a real iOS API; the installed OS's presentation gesture and invocation must be validated rather than inferred from compiling a preview host.

## Ownership matrix (before edits)

All existing paths below are evaluated against upstream merge base a0ed0df9 and starting downstream HEAD 914ac2. New SystemIntegration files are downstream-owned and have no upstream equivalent.

| Path / scope | Owner | Change and reason | Alternative considered | Scope / required verification |
| --- | --- | --- | --- | --- |
| Source/ChavrusaText/SystemIntegration/Menus/** | menu agent | Native deferred menu adapters and active-scene state | Opening library screen only does not meet requested live menus | Isolated downstream module; SDK + active scene/UI |
| Source/ChavrusaText/SystemIntegration/Background/** | background agent | Cold explicit-backend runtime, typed data intents and entities | Main app scene singleton cannot satisfy background/process isolation | Original action/provider contracts; cold real engine tests |
| Source/LibraryBackend/BackendCoordinator.swift | background agent | Optional nonbroadcast initial backend injection | Calling global select mutates app preference and scene behavior | Narrow dependency injection only; default behavior unchanged |
| Source/LibraryBackend/BackendComposition.swift | background agent | Reuse original registrations with injected coordinator | Duplicate provider registrations would fork composition | Narrow factory overload; default singleton guard remains |
| Embedded lifecycle adapter, exact path recorded by agent | background agent | Original no-window runtime bootstrap | Creating application window in extension is invalid | Narrow compile/lifecycle path, real embedded runtime test |
| Source/ChavrusaText/SystemIntegration/Share/** | root | Host item input, compact extension coordinator, native lifecycle/output | Opening main app violates requested background/overlay flow | Original shared renderer/services, cancel and item-provider tests |
| Source/ChavrusaText/SystemIntegration/Spotlight/** | Spotlight agent | Canonical projection, durable reconciliation, Quick Look adapter | Separate duplicate AppEntity index would duplicate search results | Identity/update/delete/cold preview; actual system test |
| Source/ChavrusaText/SystemIntegration/Presentation/** | Spotlight agent coordinated with root | Compact reuse of LibraryStudyTextBlock | Copying native renderer or alternate reader loses original behavior | Shared by Share and Quick Look; Hebrew/RTL/Dynamic Type |
| Source/UI/iOS/MaktabahApp.swift | root | Minimal menu/index lifecycle registration only when integration requires | Moving feature logic into app entrypoint violates isolation | Small hooks; existing app startup and scene tests |
| Source/UI/iOS/Views/iOSMainView.swift | root | Active-scene registration hook for menu actions | Global first-window routing is incorrect with multiple scenes | No replacement layout; exact scene targeting |
| Existing original presentation files, if required | root | Minimal extraction/injection seam with preserved appearance | Copying app row/editor is prohibited | Record exact path and diff before editing; regression check |
| Maktabah.xcodeproj/project.pbxproj | root | Explicit source membership, new extension targets, embedding and dependencies | Unreferenced Swift files are not a shipped feature | Project parse, target build, archive plugin inspection |
| New extension Info/entitlement/resources | root (Spotlight Info template by agent) | Correct extension points, original App Groups, localization | Widget's stale groups must not be copied | Native discovery, entitlements/profile matching |
| Tests/HQ/system-integration/** | matching owner | Focused source-bound regression evidence | Portable tests do not replace native integration | Keep implementation evidence separate from acceptance |

Root is the only writer to the integration worktree and shared PBX/hooks/entitlements. Each agent owns its isolated branch/worktree. Integrate reviewed commits in stage order. Do not concurrently mutate common caches or source checkouts.

## Operational tracking

- Asana parent: https://app.asana.com/0/1219602719070493/1221006210489998
- SYS-00:1221006210942453; R1:1220996313512546; R2:1220996313511361; R3:1220994970590239; R4:1220996313512450; R5:1221006210944604; R6:1221006210943541.
- Heartbeat root: chat-5b7b5ed32e2f48e0a5f55fb92d804811, project Maktabah / Otzaria.
- Real Apple work uses dedicated Scaleway Mac first, reuses exact existing dependencies, and keeps any hosted fallback evidence explicitly identified.
- Cleanup requires current inactivity and reconstructibility evidence for each selected target. Do not delete credentials, signing material, unique source, data or retained acceptance evidence.

## Current verified limits

At plan creation no stage in this wave is released. Baseline full app/archive acceptance is pending. Existing SDK producer 46322771839 completed with failure and skipped Release; its final console status is FAIL_PACKET_RETENTION. Root is inspecting retained diagnostic evidence and preserving the other release owner's work. This is not a new-feature compile result.

## R2 root integration ownership recorded before original-source edits

- Source/UI/iOS/MaktabahApp.swift: gate normal catalog/database setup on the original shared user-data bootstrap, retry a recoverable failure, refresh the original annotation owner on activation, and publish only presentation preferences.
- Source/UI/iOS/MaktabahAppTheme.swift: move the existing theme extensions unchanged from MaktabahApp.swift so compact system UI can reuse them without the app entry point.
- Source/Core/TextProcessing/TextViewState.swift: reload its existing stored display fields for a reused extension process, preserving the same defaults and notifications.
- Source/UI/iOS/Views/iOSMainView.swift: propagate the original identity owner's now-throwing allocation in the diagnostic Genesis opener.
- SystemIntegration/Common: downstream process presentation projection and native retry view. Data locations and credentials stay with their original owners.
- Maktabah.xcodeproj/project.pbxproj and Podfile: actual native extension targets, explicit original source/resource membership, App Intents ExtensionKit embedding and complete React/Expo dependency integration.


The existing MaktabahNativeIntents package association and navigation intent
identities remain intact. Its one AppShortcutsProvider moves to the owned
Background/Intents module and now offers seven actual background operations.
The original navigation capabilities remain available through their existing
deep links and intent types. All new tiles use the central localized system
catalog; spoken phrases use Apple's AppShortcuts table.
## R3 original row reuse: exact pre-edit ownership

- Source/Features/Search/iOS/SearchResultsListView.swift exists in original upstream merge base a0ed0df9. The unchanged native SearchResultRow presentation is moved into a separate file so extension targets can compile it without the main app's routing/search screen. Its only dependency seam is an optional injected snippet resolver; the main app passes its existing SearchHitResolver cache/async implementation. Already resolved extension hits come from the same original headless engine service.
- Source/Features/Search/iOS/SearchResultRow.swift is an extraction of that upstream-owned view, not a redesigned or copied alternate row. Its Arabic fonts retain the exact original ArabicFont face and 16/18 point sizes.
- Source/Otzaria/Search/OtzariaTextSearchView.swift receives only the same original resolver argument at its existing row call.
- An alternative duplicate compact result row was rejected. Verification must compare the extracted body and exercise the main app's lazy snippet path as well as resolved rows in the extension.
- Root's R3 implementation uses isolated branch codex/system-share-20261130, leaving R1/R2 release integration free of later feature commits.

## R3 renderer extraction and host integration ownership

- Source/UI/iOS/Wrappers/iOSIbarotTextView.swift: move only the original iOSCustomIbarotTextView class unchanged into its own adjacent source file. Original scrolling, TextKit mapping, selection and annotation rendering stay identical; the app's view-model wrapper remains in its original file.
- Original LibraryStudyTextBlock, ReaderSelectionRangeMapper, TextStorage and ReaderSearchContextCoordinator compile directly in compact native targets. No alternate text renderer or replacement theme is introduced.
- The Share action extracts the exact mapped source range before copying, and rejects stale selections. A user-triggered Copy Source action writes the plain excerpt and its original reference, then completes the extension; returned extension items alone are not assumed to modify the host.
- R3 exposes one Action extension for search and reading. The later Share extension belongs to the R5 original note-save flow.

## R4 root integration ownership

- Source/UI/iOS/MaktabahApp.swift: start the downstream Spotlight observer only after original shared storage setup; cancel pending index work on background and refresh after activation. The original diagnostic launch paths remain isolated.
- Source/iOS-Info.plist: export only the app's specific library-item UTI. No generic file type is claimed.
- SystemIntegration/Spotlight: real Quick Look target, cold original-service preparation, original reader display preferences, system RTL layout and localized metadata/error presentation.
- Original catalog change notifications trigger a complete source-qualified reconciliation. A failed/offline source does not cause deletions.
- App Intents definitions belong only to the app and the App Intents host. UI extension targets compile the shared providers without advertising duplicate intents.
- Spotlight tap routing remains a separate exact-source/category owner integration; a generic library screen is not accepted as a category result.
