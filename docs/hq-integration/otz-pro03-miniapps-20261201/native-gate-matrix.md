# OTZ-PRO-03 native acceptance matrix — 2026-12-01

## Source and evidence boundary

Current integration source reviewed: **1f7d95ee3137284dadfcae9976417673739445e9**.
The MiniApps product fix is **4becc6149abb64f0bbc4e5766d5c44659e0910e0**; its additional native test is **fdd03be5399cba04464910391181cd28ef815447**.
Both changed files are checked against the current integration source in audit-custody.json.

This is a source and retained-evidence review. It grants **zero new native passes**, no physical-device acceptance and no release qualification. A requirement for current native success is satisfied by a later, exact matching successful receipt when one exists; otherwise the affected case must run. Historical passing cases must not be repeated solely because a larger branch changed.

The private full audit contains all 116 case rows, named failures, source hashes, original manifests and a full reading of nine upstream tasks and eight comments. Its exact digest and custody are recorded separately. Full task notes and operational records are retained privately.

## Native116 reconciliation

Original application: **f2e3fecbd3e6f36d8a8b7edd7c95e6015acb48fb**.
Original control checkout: **ec14460748dc79818b1a7a3f269a54e3a1ddfaa9**.

The exact selection in docs/hq-integration/runtime27/R27_CASES.json is unchanged between that control checkout, cfda7f57, d1da43eb, e4982e89 and the current integration source. The retained failure authority is docs/release-preflight/wave3-20261127/NATIVE116_BASELINE_FAILURES.json. Historical PASS rows are reconciled from its complete named failure list, group counts and exact selection.

| Original group | Historical PASS | Historical FAIL | SKIP |
|---|---:|---:|---:|
| 11 | 7 | 5 | 0 |
| 11-search | 19 | 3 | 0 |
| 11-index | 5 | 0 | 0 |
| 11-reader | 33 | 8 | 0 |
| 11-sidebar | 5 | 0 | 0 |
| 11-window | 0 | 2 | 0 |
| phone | 13 | 16 | 0 |
| **Total** | **82** | **34** | **0** |

Disposition is **34 historical failures requiring current successful evidence, 2 affected Hanlin historical passes, and 80 historical passes pending reuse qualification**. The two additional affected passes are:

- HanlinConsumerAcceptanceTests/testOriginalChatDraftReopensAcrossNativeDismissAndAppRestart.
- HanlinReaderConsumerAcceptanceTests/testOriginalReaderChatReturnsToSameNativeWorkspace.

The iPad and iPhone CurrentWorkReadConsentReopensAndRevokesWithoutSending selectors are already among the 34 failures. Current grants, catalog Source gating and the real Source route must be included in their integration review and native acceptance.

BookHistoryScopeAcceptanceTests.swift, HanlinConsumerAcceptanceTests.swift and Sidebar11201AcceptanceTests.swift retain exact historical test-file bytes. That establishes test-source continuity; relevant application, dependencies, corpus, runtime and configuration must also match before reusing a native result.

## Gate decisions

| Gate | Evidence retained | Required next qualification |
|---|---|---|
| Native116 | Original 82 PASS / 34 FAIL / 0 SKIP; exact case partition retained | Resolve the 34 failures with matching successful receipts or affected native runs. Review the 80 reuse candidates against final source and dependency impact. |
| Hanlin consent and Source | Two historical consent failures; two affected chat/reader passes | Current iPad/phone consent, revoke/reopen and actual Source action. Live-provider/tool/error/cancellation evidence remains separate. |
| MiniApps recovery | Actual old resume failure reproduced; production state 10/10 and extracted coordinator 3/3 portable checks passed; new XCTest source parsed | Compile the actual UI target and run the new focused case on the original two applications. |
| Original MiniApps three-case gate | Source-scoped native TextStudio, File Workshop and Hebrew phone picker receipts exist | Preserve the original three selectors and collector. Qualify changed coordinator/editor/SDK routes and current producer; reuse picker evidence only after exact relevant-source/configuration equivalence. |
| Release134+2 | Current cfda manifest includes 134 UI cases and 2 oracle cases | Preserve all 20 additions absent from d1da/e498. Bind current source, SDK, runtime, data profile and actual images. |
| Study22 | Separate original-provider 19 iPad + 3 iPhone selection; 16 cases overlap Release | Six further iPad cases remain: three independent-tab cold restores and three actual VoiceOver/hardware-keyboard returns. Reuse overlap only with identical qualifying inputs and receipts. |
| Library, Search, Inspector and reader | Original engine/fixture identity witnesses retained | Production-library and three-engine behavior require current consumer evidence. Reader/workspace/routing/Inspector changes require explicit impact qualification. |
| Three editors and shared storage | Original editor SDK admissions and source-ownership records | Admit the exact current original Debug SDK for focused simulator work; Release requires its original variants and accepted editor/storage/exchange gates. The passed Debug producer job does not yet establish admission in the current consumer. |
| Upstream MiniApps system features | Bounded SDK/package/gallery and runtime receipts, with separate unresolved OS cases | Receive exact original producer and source handoffs from their owner. No duplicate engine or producer. |
| Physical devices and release | No new qualification from this review | Preserve explicit physical, account-bound and processing requirements under the coordinated release owner. |

### Release manifest preservation

Path: **Scripts/CI/runtime27-release-manifest.json**.

Current/cfda SHA256: **15c750a5029f329c680eaf0ce8c07970ef1b432601a23b1f063a972b82dde3b1**.
Older d1da/e498 SHA256: **efc17b2c9514f12cd55b787128d6f7c30c0acdbe37335cae87ff11caa4b11a5f**.

| Configuration | UI cases | Oracle cases | Data |
|---|---:|---:|---|
| ipad11-native | 80 | 1 | miniTest10 |
| ipad13-native | 34 | 1 | miniTest10 |
| ipad13-largest-text | 1 | 0 | miniTest10 |
| iphone-native | 18 | 0 | miniTest10 |
| ipad13-production-release | 1 | 0 | production, Release |
| **Total** | **134** | **2** | |

The 20 preserved additions are four SystemMenuBar iPad cases, thirteen StudyLayout iPad cases and three StudyLayout iPhone cases. The new MiniApps recovery selector is an additional focused gate; it does not alter this manifest or the original MiniApps three-case admission.

## Source/dependency reuse

- Vendor/OtzariaSearchEngine tree **424e157913f36db2b5cc4c6204056f56c3194dd9**, original miniTest10 fixture producer/manifest bytes, and Sefaria upstream gitlink **2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c** are unchanged in the compared snapshots. Reuse those source witnesses and independently qualified artifacts within their exact toolchain/ABI boundaries.
- ZayitSearchViewModel.swift changed by 21 additions and one deletion, adding real page-ledger begin/accept/fail/invalidation calls. This is runtime source impact, not a documentation-only difference.
- Hanlin changed from historical **9565a9e4775901a4cee6f0402d7fd2978fab6612** to consumer **9bcdecfc829d446a773a78b249e894e204b1bcaa**. The separately admitted producer remains an independently bound input.
- TorahInspectorKit changed from **23db0f84e88d9ee9c7053c49de86903fc7bb5785** to **414e0d3e95d53509381d233a23fcdd28ef24167a**. ReaderHost, StudyWorkspace, UIRoutingHost and Hanlin host integration also changed.
- A matching test-file hash, source package pass or compiler pass alone does not qualify current application runtime behavior. Do not silently replace a source pin with an upstream branch head.

## Focused MiniApps recovery case

Selector: **MiniAppsAnnotationAcceptanceTests/testPendingTextStudioResultResumesAfterOriginalAnnotationFolderReturns**.

The test uses the original Settings → Choose Annotations Folder → Files flow, a real saved annotation and the original TextStudio bridge. Two UUID-owned empty folders are created; all database migration and annotation/result writes are performed by the application.

1. Select annotation folder A and create a real note; launch TextStudio and type a real return value.
2. Before the callback, use the original settings migration to move the annotation database to B.
3. Return the actual result. Require the original different-library error, unchanged annotation content, no acknowledgement and zero result receipts in B.
4. Foreground the same process again. Require the same PID and suppression of the repeated failure.
5. Return through the original Files workflow to A. Foreground the same process; require the expected insertion, acknowledgement and exactly one durable receipt.
6. Repeat foreground. Require unchanged content/result/receipt and exactly one actual request.

Migration moves the existing SQLite/WAL/SHM files. The expected negative condition in B is unchanged data and zero new result receipts; the annotation is present there.

Unverified runtime assumptions remain explicit: actual app-label/Files-folder correspondence, the native folder picker's Open button and labels, unique visible Settings form, exact published path and accepted security-scoped selection of the application's Documents folder. Apple typechecking and actual UI execution must resolve these; Linux parsing cannot.

### Minimum runnable products and admission

Require one matching original miniTest10 Debug Maktabah.app, Maktabah-iOSUITests-Runner.app with its actual XCTest plugin, and the .xctestrun from that build. The build/hq-stage2/result.json receipt must be SIMULATOR_BUILD_FOR_REAL_UI_PASS with exact checkout/application trees, built Info hash/data profile, generated project/workspace and original SDK input audits.

Require the admitted original HanlinMiniApps.app, shared App Group and exact producer/source/resource manifest. Retain actual image-origin PID/UUID/hash evidence for both applications. The new XCTest input is MINIAPPS_RECOVERY_SOURCE_CONTAINER, forwarded as TEST_RUNNER_MINIAPPS_RECOVERY_SOURCE_CONTAINER from the observed simctl consumer data container; the existing shared-group, producer, corpus-group and corpus-hash inputs remain.

Use one owned supported iPad simulator and test-without-building after the current original target build. Source preparation or a standalone UI typecheck is not application acceptance.

### Existing source-bound helpers

- Scripts/CI/verify-faithful-xctest.py: validate_selections([selector], source_directory) checks actual declared ownership only.
- tools/verify_xcresult_zero_skips.py: verify(summary, tree, log, required_cases, min_tests, target='Maktabah-iOSUITests', min_total_tests=1, required_executed_cases=(), expected_device=None, expected_os_major=None).
- Its CLI accepts --scope focused-ui, --required-case, --min-tests 1, --min-total-tests 1, --expected-device and --expected-os-major 27. The focused caller must additionally require executed_total == 1 and exact case-set equality, because the generic collector permits additional passing cases.
- Runtime counts do not establish database effects. Preserve actual request/result/acknowledgement, SQLite assertions, screenshots and image-origin evidence.
- Scripts/CI/otzaria-miniapps-native.py requires its exact original three-case selection. Scripts/CI/run-current-miniapps-native.py additionally requires an actual hosted Apple ARM64 context and its immutable input files. Preserve those contracts; prepare a separate reviewed focused entry.

## Full reading of nine upstream tasks

All notes and all eight comments were read, rather than only leading status summaries. Exact snapshot hashes, sizes and comment counts are in audit-custody.json. Findings below are attributed to the upstream retained reports; this review did not rerun or redownload their raw native artifacts.

| Asana task | Derived accepted evidence | Remaining acceptance boundary |
|---|---|---|
| 1220917858139776 — Toggle | Original Platform 621 methods / 316 parameter inputs and focused WidgetExtension controls | Actual WidgetKit two-instance state, repeated actions, cold restore, rollback/disabled and VoiceOver |
| 1220917858139353 — Recovery | Original package and producer controls; exact-input Host reuse | Actual last-good content/recovery/timeline refresh and system state; historical OS failures remain |
| 1220917858139541 — Concurrency | InvocationQueue 19 / MiniAppCore 3; separately qualified Session/Presentation results | Original three-action overlap, reverse completion, cancellation, window ownership and engine/device matrix |
| 1220917894278244 — Studio/gallery | Gallery 5/5 at de7758a9/run46109307098, with actual effective SDK and preparation overlay; original full-ICU runtime production | Current Editor5, TypeScript/Files/reopen/conflicts, drawing pixels and account-bound provider behavior |
| 1220917943178136 — Components | Original import10 and Platform package gates | Actual Progress/Gauge/Chart/Link rendering/actions, families, RTL and accessibility |
| 1220917858139672 — Appearance | Existing public renderer route, source review and actual UI typecheck | Real wallpaper/light/dark/tinted/Clear/contrast and restore evidence |
| 1220917943204408 — SDK | Original SDK13, source-qualified Host188, original iOS85 and separate Session/Presentation gates | Current effective prepared-source closure, ABI and actual external-consumer acceptance |
| 1220918048685221 — Activities | Original queue helper and two-engine authoring validate/build | Actual ActivityKit IDs/lifecycle/system regions, restore/deep links/buttons and physical/APNs coverage |
| 1220917894260371 — Final matrix | Historical original Release Shell/MCP and unsigned device IPA evidence | Current original54→26, system cases, migration/editor outcomes, consumer acceptance and signed release |

The latest recorded upstream source deliveries **ed55e2d5d9936a52b00b4ee95aadd4cab892bb88** and **c562bf756d37101b997cdabe7f6df8c5091c16a8** are source deliveries, not new native acceptance.

SDK receipts are scoped to effective prepared inputs. For example, Gallery5's effective SDK had 378 of 396 inputs equal to its Git source and 18 different; later preparation changed Expo/Widget resources. An unchanged consumer branch label is insufficient to transfer those results.

## Ownership and next action

OTZ-PRO-03 owns intermediate Maktabah integration and this focused consumer gate. Upstream Hanlin/MiniApps owners retain their original producer and engine work. Unified Documents' agreed final publisher owns coordinated three-application publication.

Next: prepare the actual Apple XCTest source-typecheck input set from the original Study37 recipe, then obtain one coordinated execution slot from the root manager. Actual original-app acceptance remains required afterward.
