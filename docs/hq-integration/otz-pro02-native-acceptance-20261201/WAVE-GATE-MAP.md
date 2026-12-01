# Wave1/2/3 Reader gate map — existing selectors only

Current reviewed source: `2cfa8b29fc877c9880954f20efeda9db8afd5a41`; product Source tree `5de0f79a8a730bfc6d73bdd990a9a5679c257c6c`. Request: [Study story 1221074125009227](https://app.asana.com/0/1219602719070493/1220992695126280), 2026-12-01 20:48 UTC. Consumer queue: [1221074135293128](https://app.asana.com/0/1219602719070493/1221074135293128). Exact per-file bytes, SHA-256 and Git blobs are in `WAVE-GATE-MAP.json`.

This maps already authored source to the requested behavior. No test or gate was added, no old evidence rerun, and no current native PASS is inferred. The new db9 code is integrated in this source. The successful original three-edition Apple oracle is preserved; the separate 37-file SDK typecheck packet has been handed to root. All new native UI and Study22 execution remain pending.

## Requested behavior and the strongest existing original journey

| Gate | Existing exact selector(s) | Independent expectation / actual witness | Remaining boundary |
|---|---|---|---|
| Actual backend switching; exact native UTF16 selection | `FullV40ReaderModeAcceptanceTests/testOriginalUIKitSelectionPersistsExactUTF16AndRestoresAcrossThreeBackends` | Real full-v40 provider hit and separate original-source catalog; complete source/display mapping, original SQL/registry identities, actual UIKit selectedRange and genuine UI-created annotation row. Fresh request/PID/UITextView/locator/render generation; original Select All→Annotation color action; read-only Annotations.sqlite exact UTF16 fields and actual rendered color; original Settings picker visits sefaria→sefariaEmbedded→sefaria→otzaria and restores original document IDs. | Remote/embedded Reader text is a bounded actual sample, not an independently sealed complete body. This does not invoke a retired menu/selection action. |
| TOC selected-node identity; paragraph/chapter gestures | `FullV40ReaderModeAcceptanceTests/testOriginalParagraphAndChapterPullCancellationAndCanonicalTOCStaySynchronized` | Navigation-enabled full-v40 catalog (readerNavigationOracle=true) supplies actual previous/next units, full SQL heading ancestry, canonical TOC anchor and tocSQLRowsSHA256. Actual original registry resolves AX surrogate. Visible row must match exact canonical ID, title, isSelected and value=selected. Real held pulls require positive sub-threshold cancel or threshold-crossing commit; exact different neighbor reached before return. | Requires an interior unit with actual neighbors. First/last-unit no-adjacent refusal is not proved. Above-threshold retreat in one contact belongs to the next selector. |
| Single-contact armed retreat and canonical state preservation | `FullV40ReaderModeAcceptanceTests/testOriginalContinuousTouchArmedRetreatPreservesParagraphAndChapterReader` | Same full-v40 original-source/navigation oracle. Original pinned idb protocol and source-qualified host receipt. One original HID contact: held overscroll >=80, return to 0<=overscroll<80, one UP; fresh passive samples retain PID/textView/locator/generation/source. Exact Reader/document/TOC checked after release. | Host component/source controls are retained but do not supply a touch/UI pass. Requires sole HID owner and actual host driver; first/last-unit refusal remains separate. |
| Pending-fetch cancellation; stale content and empty selection after backend change | `FullV40ReaderModeAcceptanceTests/testOriginalLargeChapterPendingFetchRemainsInteractiveAndRejectsSupersededContent` | Separate actual-v40 pending SQL catalog plus admitted installed image/source and explicit host observation. Actual overlapping fetch and UI action; overview, unit-supersession and tab/backend churn cohorts; request retirement, canonical new Reader, EMPTY actual UIKit selection and unchanged logical annotation rows/ranges. | Empty selection and no stale content do not prove refusal of an already captured annotation/menu callback. A retired selection-action invocation with no write remains an open native gate. |
| Wave3 exact current TOC component | `NativeRoutingAcceptanceTests/testSystemAppIntentCurrentTOCEntryFromHistoryPreservesReader`; `NativeRoutingPhoneAcceptanceTests/testPhoneSystemAppIntentCurrentTOCEntryFromBackgroundPreservesReader` | Sealed canonical-miniTest10-toc-current-selection.json from independent SQLite ancestry; actual registry resolves UI ID. Exactly one actual selected TOC Button, correct SQL-bound title/value, visible/hittable original control, real native system-intent receipt and unchanged original Reader. | This is the original miniTest10/system route, not production full-v40 gesture-driven TOC synchronization. Do not infer PASS from aggregate Native116 counts. |
| Wave3 stale semantic selection reference refusal | `NativeRoutingAcceptanceTests/testOriginalIPadCachedAnnotationRefusesOriginalSearchABAWithoutMutation`; `NativeRoutingPhoneAcceptanceTests/testOriginalIPhoneCachedAnnotationRefusesSearchABAFromBackgroundWithoutMutation` | The original real annotation record and pre-action complete database/workspace/receipt snapshots; actual system AppEntity ID from a previously successful original selection. Real successful cached selection, original filter A→B→A withdraws it and discovers a different live entity, then reusing the same old system entity must throw. Original five-second bound requires no receipt, DB/workspace/process/filter mutation. | Covers stale system semantic selection in the warm Annotation list. It does not exercise a retired TextKit selection/menu callback after Reader edition/publication replacement. |
| Study semantic boundaries and exact source/commentary annotation ranges | `StudyLayoutPadAcceptanceTests/testOtzariaBoundariesDenseTailTwoPanesDividerAndLongTextAnnotation`; `StudyLayoutPadAcceptanceTests/testSefariaBoundariesDenseTailTwoPanesDividerAndLaterFragmentAnnotation`; `StudyLayoutPadAcceptanceTests/testEmbeddedSefariaBoundariesDenseTailTwoPanesDividerAndLaterFragmentAnnotation`; `StudyLayoutPadAcceptanceTests/testOtzariaSourceAndCommentaryAnnotationsUseOriginalEditor`; `StudyLayoutPadAcceptanceTests/testSefariaSourceAndCommentaryAnnotationsUseOriginalEditor`; `StudyLayoutPadAcceptanceTests/testEmbeddedSefariaSourceAndCommentaryAnnotationsUseOriginalEditor` | Separate provider-authored source/link observations; full canonical documents, independent section order, beginning/middle/end, dense targets and unique long selection phrase. Embedded source must originate from its own actual resident provider. Original source/commentary text and panes, native selection/menu/editor, real persisted annotation locator/ranges, long whole document or later-fragment offset, exact boundary anchors and actual pane controls. | These are Study semantic boundaries, not ordinary Reader first/last-unit pull refusal. Successful current actions do not prove an obsolete held-menu callback is rejected. |

The selection/backend, pull/TOC, continuous-contact and pending-fetch cases are already separately declared by `Scripts/CI/production-study-v40-ui.py`; their original phases and admission requirements remain intact. Legacy scenario/round-trip tests which only check Reader existence or the final locator are not substitutes. The original full-v40 checks require the retained actually installed corpus, zero skips, exact current app/test source and genuine xcresult attachments.

## What the two edition selectors and corrected Inspector opener add

### `SefariaFullSearchContextAcceptanceTests/testThreeActualSefariaEditionsOpenDistinctNativeReaderBodiesAtExactFocus`

Exact editions JPS→Rashi→Koren→JPS from real search pages; all actual TextKit body bytes, independently mapped focus range, exact version/title/language, same tab/group UUID.

Expected oracle: `5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093`. Status: **AUTHORED_NATIVE_NOT_RUN**. **Not covered by this selector:** Backend switching, native user selection→annotation UTF16, selected TOC row, gesture boundaries, retired action refusal, target glyph viewport.

### `SefariaFullSearchContextAcceptanceTests/testExactSefariaEditionSurvivesNativeTextModesAndColdSessionRestore`

Exact Koren edition, full original Source/Both/Translation bodies; original mode actions clear transient focus; cold same-session restoration retains exact version/UUID and restores target highlight.

Expected oracle: `5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093`. Status: **AUTHORED_NATIVE_NOT_RUN**. No equivalence between transient highlight clearing and stale semantic menu-callback refusal. No viewport-placement proof.

### `SefariaInspectorModeAcceptanceTests/testSameTabInspectorHonorsSourceTranslationAndBothAcrossCloseAndReopen`

Original default oracle preserved. Actual new test-owned group, fresh nil-edition Genesis/Psalms tabs, primary Psalms35 TOC opening, all previous Inspector content/mode/focus assertions.

Expected oracle: `288876d0fcb903298bc0b4c9bcfe95047f4f520ea0ce9476fe008650baa3e224`. Status: **CORRECTED_SETUP_AUTHORED_NATIVE_NOT_RUN**. The opener selects the right chapter and preserves canonical source; it does not assert the current TOC node's selected trait or real user selection UTF16. No existing tabs deleted.

The independent complete-body oracle is the actual root Apple output at 20:22:58 UTC from the three retained real responses. The old preview oracle remains `759e939ff99a27b58e3ddea7505855ff18ca8b80416bf1e12f3d24440cf66890`. No expected body is derived from candidate UI. The Inspector default seal and original content/mode/focus assertions remain unchanged.

## Independent inputs and known hashes

| Input | Exact seal / availability |
|---|---|
| Original three-edition Reader body/range oracle | `5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093`; actual Apple PASS, UI not run |
| Historical default Inspector oracle | `288876d0fcb903298bc0b4c9bcfe95047f4f520ea0ce9476fe008650baa3e224`; retained |
| Original miniTest10 selected-TOC SQL oracle | `9bc6fda67bbc4dc438753d9926c2c928562482f17ba234e17f7e09d0aab54905`; DB `d3d9bfcc2320a987a0391ad23fa72abcf6fd1fa0f3cba95adc05096e05a9edef` |
| Production full-v40 database | 4,355,063,808 bytes; `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01` |
| Production navigation/body oracle | Required actual provider-hit catalog, `readerNavigationOracle=true`, oracle/service/presentation/compile hashes and `tocSQLRowsSHA256`. No qualified current output digest was supplied here; source/generator hashes are recorded, not fabricated runtime hashes. |
| Study provider oracle | Required `STUDY_LAYOUT_ORACLE_PATH/SHA256` plus each independent evidence file seal, full canonical documents and extended coverage; embedded evidence must come from its own resident provider. Final qualified packet is a separate prerequisite. |

## Stale-selection refusal is still a separate native gate

The original Wave3 annotation selectors already cover a stale **system semantic selection** reference: a real successful AppEntity is reused after original search A→B→A, must be refused, and must leave complete persistent content/workspace/receipts unchanged throughout the original five-second bound. Likewise the existing `NativeRoutingAcceptanceTests/testSystemReaderTabIntentRejectsCachedClosedTabWithoutReceipt` and `/testSystemReaderTabIntentRejectsCachedOtherGroupTabWithoutReceipt` target stale cached Reader-tab entities. Preserve those cases; they address different retained objects from the TextKit range/menu callback below.

The existing pending-fetch case requires the changed-backend native selection to be EMPTY and verifies unchanged annotation rows. The new edition cases constrain exact highlighted range/body and mode-change focus clearing. Neither invokes a captured obsolete annotation/menu callback after a real publication/edition change. The original Study43/refresh34 source controls cover their declared callback/publication ownership cases, and the historical real-UIKit selection observer has 12 component passes (including stale text, invalid mapping and split-surrogate refusal); none is that missing app UI journey. No duplicate or weaker native selector was authored to fill the label.

The internal original focused-glyph visibility checker is trustworthy, but these edition selectors do not expose its receipt. Their attachments explicitly report target viewport placement NOT_PROVEN. Ordinary Reader first/last-unit refusal also remains separate from interior-unit gestures and Study beginning/middle/end content coverage.

## Study22, ordering and enrollment

All 22 Study product cases remain required. Six are beyond the retained original16 Release cases:

- `StudyLayoutPadAcceptanceTests/testOtzariaSameBookStudyTabsRemainIndependentAfterColdRestore`
- `StudyLayoutPadAcceptanceTests/testOtzariaActualStudyVoiceOverAndHardwareKeyboardReturn`
- `StudyLayoutPadAcceptanceTests/testSefariaSameBookStudyTabsRemainIndependentAfterColdRestore`
- `StudyLayoutPadAcceptanceTests/testSefariaActualStudyVoiceOverAndHardwareKeyboardReturn`
- `StudyLayoutPadAcceptanceTests/testEmbeddedSefariaSameBookStudyTabsRemainIndependentAfterColdRestore`
- `StudyLayoutPadAcceptanceTests/testEmbeddedSefariaActualStudyVoiceOverAndHardwareKeyboardReturn`

The original one-pass VoiceOver capability receipt is retained, not rerun or converted into these three product-speech passes. Hardware Escape return is not full keyboard traversal. The genuine `FullV40InspectorSemanticAcceptanceTests/testFullV40InspectorSemanticGroupsAndLinkedContent` must run against retained full-v40 before `ManagedLibraryUpdateAcceptanceTests/testOrdinarySettingsUpdatePreservesProductionLibraryAndUserState` changes the library. The existing `inspector` / `settings-update-last` phase ordering already expresses that requirement.

PRO03 reported a current136 UI +2 oracle source contract. This document does not modify its enrollment, the original Release/Study gates, source registry or four new extension provisioning requirements. Main-only historical AppGroup proof remains insufficient for those extension assignments. Native116 historical 82/34 and all source54/43/34/79 evidence keep their original sources and scopes.

### Principal current test-source hashes

| File | SHA-256 |
|---|---|
| `Maktabah-iOSUITests/Build8401SevenDefectsAcceptanceTests.swift` | `ef11b311f8c2fbc612f9c1f9e68f0242412c14196a3fd3405dc945bc4aece3e5` |
| `Maktabah-iOSUITests/StudyLayoutAcceptanceTests.swift` | `e817e5064f9d63962a195d717f14dca81ba1c07d73515f15d0dbf3c94933814c` |
| `Maktabah-iOSUITests/GlobalSearchNativeAcceptanceTests.swift` | `3d3fcba93f808176153994d5ec2a13f6d9a149b905aa329f190b8f9a1b409922` |
| `Maktabah-iOSUITests/DeepLinkedCommentaryAcceptanceTests.swift` | `f6e71bac9dfd6499585c5bb8b9a27043d3e767494ec61ebc865ff94ef51aff0b` |
| `Maktabah-iOSUITests/NativeLibraryTOCComponentAcceptanceTests.swift` | `cbc2af8f7d48a74bcfb8e619d6bfb7be2efb7af811e2e3991acfc8c17ba41014` |
| `Maktabah-iOSUITests/canonical-miniTest10-toc-current-selection.json` | `9bc6fda67bbc4dc438753d9926c2c928562482f17ba234e17f7e09d0aab54905` |

All 27 exact source/witness pins, selector metadata, pending expectations and the untouched request excerpt are included with this map.
