# OTZ-FINAL-03 — Apple system integration

This changes the existing Maktabah product graph and original system integrations. It does not establish acceptance of the full current signed application. Native operating-system gates below remain open until the existing producer and release owners supply a matching admitted product.

## Source and ownership

The isolated implementation branch is `otz/final03-native-20261203`. Initial source was verified at `1642d47a25b9ea34d6743b71fad3f046654dcbc4`; subsequent shared source was normally merged at `579a5fdcf65159ad582c9a50974de32f471efbe7` and `4b6f8f32d7b5d5364d7c3752c27e3268b3fef7af`. The 4b6 intake is local merge `abd91539380898d0fdd33044912d0d05a125edb3`. The final source also normally incorporates shared `949ad5addedcffbe8f559be71644dc9ad77524d5`, including FINAL02 Reader/Study and FINAL05 focused Guide admission; original phone selector compatibility is repaired. Its only conflict was two independently appended PROJECT_BOARD entries; both were retained. Imported compiler logs keep their original bytes, including whitespace.

Original donor families are Menu `8a7db9c91a7b1766dea1f69b75353683fbd6f6a8`, Spotlight `1797f7d5`, and R6 `cf1557d2e4a6a5509a0b5ad17c324709058ea6b2`. Old files were not substituted wholesale for current Reader, Study, editor or Hanlin files. Original contracts and conditional boundaries were restored around current implementations.

The existing G7 release owner remains responsible for one upload per admitted candidate/stage. Maintenance build 11301 from `6d26b28f007765abc369e8f8664328c3a45226e1` is a separate line and does not contain this integrated source. FINAL05 is the sole observer of original Hanlin producer run 47184938636 attempt 3; this contribution dispatched no replacement producer, full-app workflow or competing upload.

## Product changes

| Area | Change in the original product | Remaining acceptance |
| --- | --- | --- |
| SYS-00 / target graph | Restore all four original targets, profile variables, entitlements and current engine dependencies through the original generator. All six Hanlin products refer to the existing Vendor/HanlinSDK package identifier. The engine manifest now contains 156 paths after the exact original helper extraction and canonical App Group identifier registration, including current Array+Chunked and String+ArabicDigits. | Current whole-target Apple compilation and signed product inspection. |
| SYS-R1 / Menu and Scene | Retain original hierarchical catalog, menu callers and original window-observation contracts. Existing 18 portable controls were retained after exact source/dependency checks. | Real Menu6 and system-menu UI6, window selection and gestures. |
| SYS-R2 / background actions | Integrate original background library service, entities, shortcuts and App Intents using existing ActionCore. | Cold-process reading/search and Siri/Shortcuts with the main app closed. |
| SYS-R3 / Action and Share | Restore original compact product rendering and source links. Search row uses an injected original snippet provider; the app keeps current request identity, query cache, cancellation/debounce and original resolution. Extension rows consume resolved hits without the foreground singleton. | Full extension compilation and actual system Action/Share presentation. |
| SYS-R4 / Spotlight and Quick Look | Restore original preview/controller and text rendering. Real UI harness waits for exact book/category projection acknowledgement before terminating the app. Eight actual SQLite readiness controls cover uncommitted/committed WAL visibility. | SpringBoard indexing, rich long-press preview, exact cold opening and correct scene. |
| SYS-R5 / user-data writes | Restore captured original annotation repository connection, original write policy, transaction/cancellation/idempotency contract, shared refresh and original editor save hooks. Rich or unknown documents fail closed instead of being flattened. | Signed App Group operation, background Share authoring, original rich-editor lifetime and OS invocation. |
| SYS-R6 / Hanlin | Restore default-off background connection opt-in, original credential/configuration flow, compact Hanlin view and interactive snippet consumers. Reconnect the existing lifecycle after workspace attachment. | Original qualified SDK, background transport, native interactive snippet and signed keychain/App Group behaviour. |
| UI navigation / guided tours | Fix VoiceOver focus on current instructions and blocked state; keep one guide panel in the actual visible same-scene Inspector. Move the unchanged iPhone journey to the class selected by the original runner. Preserve RouteSpec, ActionCore, public links and existing navigation contracts. | Guide6 runtime, VoiceOver speech/tap/doubleTap, real screens and original Native116/Release/Study gates. |

### Important source corrections

The R6 observer protocol was already present. The whole original `StudyWorkspaceStore.swift` matches donor SHA256 `22d20126a623b7593080a8a1f17b59a1003c821ecf0c25426df2ffc476a20aea`. Only 10 original post-attach lines were missing in `StudyWorkspaceNavigationAdapter.swift`; current focusLocator and selected text-version behaviour were retained.

Annotation.swift was a false positive in the broad textual guard scan after an upstream extraction. It was not changed. The actual repairs restore 9 original CloudKit regions in AnnotationStore and 4 Anytype conditions in AnnotationLocalEditorModels. Removing those guard changes reproduces the main-body source; the actual changed iOS extension branch still requires native qualification.

The Search SDK attempt used 17 real production inputs and failed because that bounded input closure omitted original dependencies. Its full raw diagnostics are retained. No primary-file retry was run and no Search target PASS is claimed.

## Actual evidence and precise scope

| Evidence | Result | Source and limit |
| --- | --- | --- |
| Original ActionCore UserDataMutationTests | 14 executed, 0 failures on real Mac1 Swift6.4 | Source `2be4349e9a8a7e4b3db1363627afe34509fc4c00`; all 41 recorded production/package/resource and 25 test inputs match the integrated cohort. |
| Original native note transaction harness | 10 groups passed | Harness `11e1fa2cc7d7de61ddfdf63a994c770e6d3139ff`, original SQLite/repository/sync-pending, actual separate child-process replay, cancellation and rollback. This is a disposable macOS component database, not a signed extension. |
| Notes source binding |19/20 direct production inputs and all 3 boundary/assertion inputs byte-identical | The sole difference is 4 iOS conditional guards already excluded by the actual arm64-apple-macos15.0 command. All 12 indexed evidence artifacts match. ReusableFunc is not part of the executed final harness; original Array+Chunked is. |
| Spotlight projection readiness |8/8 SQLite controls passed | Real Foundation/CryptoKit/SQLite3 and actual WAL visibility. Not OS indexing/preview acceptance. |
| Original whole UITest source cohort | 46 source files SDK typechecked, 0 errors | Real Xcode27A266a / Swift6.4 / iOS27 Simulator SDK / XCTest. 1,599 existing warnings. Final job `job_f024bb11548f`, exact original cohort f568b9b5. No application or UI journey was executed. |
| Guide selection | 5 iPad +1 iPhone selectors match the original declarations | Original runner/validator retained; no Native116 or Release136+2 count changed. |
| Original Menu/Spotlight portable evidence | 18/18 retained, 0 reruns | Original callers, three host contracts, two helper bodies and receiver signature verified. Not UIKit/OS acceptance. |
| Original Xcode string gate 81 | Existing 79-key evidence inspected and retained | No identical rerun. |
| Restored 184-key string catalog | Source-bound generated Swift artifact observed; independent generator exit/argv not retained | Catalog SHA256 `c5af0e3575ec37973fa8354cb97ed2b8d38694467ba766afc01fe1d167d50f3c`; generated Swift SHA256 `840ec0d11656ff288cc8f08bc219cad6f0f87f29e17c4554d2416958409c290e`. Optional standalone typecheck timed out 90s; not a compile PASS. |
| Original target generator, before final helper extraction |154-source generation exit 0 in 48.041s | PBX SHA256 `01e0591be03b2d737f67cfe0d9bb66e0d69143d550cac1578990a22b76cc4faa`. Project generation is not native compilation. |
| Actual Mac project validation, 154-source snapshot | plutil exit 0 and all four target maps passed | Exact published abd91539 PBX bytes verified. Both Debug/Release IDs, profile variables, entitlements path and extension-only flag were checked; original StringExt/ArabicDigits/Array dependencies are present. Source counts185/182/204/167. This is project-format/configuration validation, not native compilation. |
| Final target generator |155 engine entries, exit 0 in 47.816s | Exact original enum body SHA256111ed6922e47fa197859bbcdea5efae19a95185d5772737920ab50f11b23f079; final PBX SHA2565c8098cc019d8a1919bffe43b2efe60116201804ed12c15c3b7abea2bf98d90d. Current full UI/app compilation remains open. |
| Focused Guide admission | All eight original controls covered in disjoint4+4 results | Real Windows Swift6.3.3 parser,320 exact-source files. Only four environment-failed methods were repeated with process-scoped UTF8/autocrlf; four prior passes were reused. Test bytes unchanged. Focused Guide4 differs from native Guide6, which remains NOT_RUN. |
| Universal Link transport |Origin and Apple CDN both returned 200 and identical 318-byte AASA JSON | Correct team/app identifier and /chavrusatext/action/v2/* route. No Safari/device/window claim. |

The source-binding receipt is in `../20261203-final03-source-binding/SOURCE_BINDING.json`. Raw failures and final passes are retained alongside each test cohort, rather than discarded. Menu/UI evidence was also archived in dev_archive_crypt with verified readback; archive identity and receipt are in `../20261203-final03-menu-nav/ARCHIVE-RECEIPT.json`.

## Existing signing configuration

Team `NA6HPWARQ2` and distribution identity `644940FCF25D1730DBD1BF7596AEBA7229E2B8FD` were observed through the existing signing keychain. No new credential, key, account, certificate or bundle ID was created.

| Original suffix | Existing provisioning profile UUID |
| --- | --- |
| SystemIntents |004aecc9-e4d7-4eb3-a95a-102fa94cd909 |
| Action |e21aa14f-0d07-4400-a2d3-4ab817ac1faf |
| Share |87eac224-5fdd-4b7d-8b4d-8e44cd39fbcf |
| SpotlightPreview |e6ae4a65-9f19-4411-8760-0bedae689df3 |

All suffixes retain prefix `com.davidpovarsky.chavrusatext`. The original main profile is `4e665d33-3317-4924-85d5-7e786f6bbd07`. Existing profile contents carry the original three groups and get-task-allow=false. CMS content signatures were checked on Mac1; the CA trust chain was not independently revalidated. The same profile file hashes were verified on Mac2. See SIGNING.json for exact bytes, expiry and scope.

The existing ios-testflight workflow already derives all four profile variables and the main-plus-four export mapping from the original target manifest, then verifies the archive and exported IPA. The source audit is in ../20261203-final03-source-binding/EXTENSION_EXPORT_MAPPING.json. No owner workflow change was necessary.

These checks do not inspect the final signed .app/.appex products. That gate must verify effective entitlements, embedded profiles, App Group/keychain access and all four embedded products from the actual admitted candidate.

## Open gates and next owned action

1. Original producer/release owners must admit a matching Hanlin SDK artifact/catalog and full current source before the original full-app and four-extension build.
2. Inspect actual signed products and effective entitlements, then install the matched candidate/corpus.
3. Execute the original Menu6, system-menu UI6, Guide6, Spotlight2, cold Siri/Shortcuts, Action/Share/notes and interactive Snippet journeys. Preserve original assertions, windows, real engine, source identity and lifecycle observations.
4. Use the canonical Native116 owner/impact manifest, Release114, Release136+2 and Study22 ownership. The current owner packet contains 58 known retests plus 58 unresolved reuse decisions; this work does not blindly credit 80 old cases or restart 116. Unchanged evidence is reusable only with its source and dependency identities.
5. Complete physical-device/Safari gates and the existing staged release; no test component receipt is a substitute.

The FINAL02 PR12 helper dependency is now resolved in the integrated source. Its exact SourceTextIdentity enum body was mechanically moved from StringExt.swift to Source/Core/TextProcessing/SourceTextIdentity.swift. The original generator includes the single production file in every original StringExt target through inherited membership, the app, all four extension engines and the original UITest target (155 engine entries). All existing APIs/callers and control assertions remain unchanged; control scripts already accept an explicit --identity-source path; use --identity-source Source/Core/TextProcessing/SourceTextIdentity.swift for the current source. SOURCE-IDENTITY-155.json records byte identity. The earlier UI46 SDK result is retained for its exact f568 cohort only: final peer StudyContext delegation changes the final closure, so current full-target compilation remains open.

No active 24-hour reader directory, production service, user database, unique signing asset or foreign process was deleted or stopped. A bounded Mac2 reconciliation found no remaining process with this work's exact strings184 path.

## Final fresh owner intake

Shared1f969b83477f00941702e995ff82ffd66324a069 adds original guarded UnifiedDocuments memberships for Maktabah, Maktabah-Direct and iOS, plus the original seven Hebrew/English model labels (main catalog815). The manifest union preserves every original four-extension source, the exact pure helper and UITest membership, and the incoming nine original app memberships. The original generator projects this union into PBX; UNIFIED9-PROJECTION.json records the final hash and actual result. No original module/product/dependency pin or canImport guard changed. Main815 resource generation remains separate from the separate observed SystemIntegration184 artifact. MAC-PROJECT-155.json retains the actual pre-Unified9 source-format/membership result.

The final source also preserves f6502ed0e84851fd391e6636837bdebf018b570b original MiniApps final/checkpoint admission and Torah source evidence. These changes do not alter the projected PBX or Swift product cohort. A bounded Main815 xcstringstool help preflight timed out before generation; its gate remains open and is not covered by the separate observed SystemIntegration184 artifact.

## String receipt qualification correction

A bounded read-only audit recovered original job_c76c47c6d6cb: its combined exit is1 at the following90s Swift typecheck timeout. The original temporary controller has been cleaned up; generator.log is empty and no standalone generation argv/exit receipt was retained. STRINGS.json now records GENERATED_ARTIFACT_OBSERVED rather than categorical generator exit0. All original failure/readback evidence and the separate79-key gate81 are retained. No generation or typecheck was repeated.

## Current source projection and evidence boundary

PROJECT-156.json records the existing original generator projection: canonical ITorahAppGroupIdentifiers in all seven actual consumer targets, SourceTextIdentity in those targets plus UITests, and the two original FirstSave files only in iOS. The package-owned SharedCorpus/SharedZayit facade files are not duplicated into app Sources. The sparse-worktree input failure, exact406-file/7.33MB blob materialization, completed generator controller and later View-read failure are retained; the generator was not repeated after it completed. FINAL-HOST-VIEW-SYNTAX.json records the first parser invocation for the final combined View. No Apple target compilation is inferred.

The shared d7bf source includes original storage identifiers and actual historical AnnotationFirstSave9 plus UnifiedLedger13 evidence. ANNOTATION22-INTAKE.json finds82/86 recorded hashes equal, four different and two additional ActionCore files. The changed active addAnnotation/ActionCore entrypoints are not exercised by those22; the original packet and tests are untouched. Its22PASS remains attributed to its original frozen source/provider, not this final whole component. No redundant22 rerun was performed.

Incoming521 and d7bf original model catalog/capability/consent/live Reader host styling are preserved. R6 background persistence stays explicit, manual-only and default-off; SDK catalog credentials remain owned by the original SDK. R6-CATALOG-MERGE.json retains the independent review and earlier merged two-file syntax result. Main Localizable now has818 keys; original gate81 and the separate184 observed generated artifact do not establish current main-catalog resource or localized native UI acceptance.

## Final native project-format result and remaining source verifier

MAC-PROJECT-156.json records actual Mac1 native plutil exit0 on published db4ca50916da4d2221e937d8a6221179898cb6ce project bytes, SHA256388f6c2a321fc9217f3197b19ba8071cdb0383d4e28198346c2575b2581e31e6. All seven canonical-leaf consumers, all eight identity-helper targets, iOS-only FirstSave2 and original four Debug/Release Bundle IDs/team/profile variables/extension-only settings passed. Exact explicit source-phase counts are recorded; synchronized test-group files are not counted as explicit entries. No Xcode build, signed-product or OS interaction acceptance is inferred.

ORIGINAL-PROJECT-VERIFIER.json retains the unchanged current verifier exit1 on the complete196-file Otzaria scan plus131 physically present UIRoutingHost files. It reports exactly the four previously identified package-owned SharedCorpus/SharedZayit facades and no other failure. Their original Package.swift ownership was independently verified; they were not incorrectly registered in app Sources. PRO03 owns the separate PR28 verifier correction. GitHub comparison confirms df5309fbbc6c5404344db6deeaee065c1340b5ff is not an ancestor of d7bf despite earlier peer shorthand; the two actual FirstSave memberships are supplied by this original generator. The verifier is not bypassed or markedPASS.

## Final PR28 intake closes the source ownership verifier gate

The original owner delivered public PR28 head1da3c237daba07f62e9e2f7e1cc4254fa7df6de9 for final integration. Its complete guard is preserved. Independent complete review found that current Package3602e7af22324addee21157dc5b8d3915e181aa946e093c9b11d0f68a0a21f24 differs from the original reviewed package only by nine original storage source-list additions; all four SPM facade assignments and every graph/pin/condition rule remain unchanged. MANIFEST-OWNERSHIP-REVIEW.json records the exact diff and explicit one-literal admission.

ORIGINAL-PROJECT-VERIFIER-ACCEPTED.json records the retained successful original updated verifier run after the explicitly retained evidence-directory controller failure on this complete current input. The earlier exact four failures remain in ORIGINAL-PROJECT-VERIFIER.json. Existing FirstSave2 memberships are preserved from the original generator; redundant incoming PBX references are not added. PBX bytes remain exactly388f6c2a321fc9217f3197b19ba8071cdb0383d4e28198346c2575b2581e31e6, so the actual Mac156 format/configuration receipt is reused without rerunning it. This closes source membership/ownership verification only, not full Apple compilation, signing or native OS acceptance.

## Original PR35 reader adoption

Original owner head4b40fe0a8b6d795bc501d2b0270b6ff4f3cba128 is normally merged with its history. Its one-file per-call chapter ancestry memoization is byte-identical to the original native-tested service. PR35-INTAKE.json records independent semantic review and exact13/13 compiler-input equality against the original packet after this intake. Cancellation, ordering, immutable index, fallbacks and source-generation checks are retained; no cross-call cache or engine is added.

The original receipt records36 distinct content cases (including12 chapter cases) and18 separate navigation assertion groups across six books. These are not54 XCTest methods, and no new test was run. Its recorded compile/execute exit fields are retained with the qualification that no separate standalone native terminal-job receipt locator is supplied. UI/device/app/extension/AppGroup/scene/gesture and performance acceptance remain outside that receipt. PBX, Package.swift and source-verifier inputs are unchanged, so no generator, Mac format or source-verifier repeat is needed for this one-file adoption.

## Original PR37 two-manifest successor

The original owner successor8a11b5a6509c1150ff943e498d2c333a33726fc8 is normally merged. PR37-INTAKE.json proves that only comments and the reviewed two-manifest admission predicate differ from this integration's existing verifier; every other source-ownership assertion is byte-identical. Both original8f9 and current3602 manifest identities retain the exact four SPM-only owners. The canonical helper stays in the application scan, and an unreviewed fc4 manifest is not admitted. The original owner's new missing-helper negative-control receipt was hash-verified and retained without rerun. One current source-verifier invocation on the new verifier and complete196+131 input set exited0. No generator, native format, compiler or test was repeated.
