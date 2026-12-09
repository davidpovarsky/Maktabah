# Original full-screen Notebook native acceptance source

Source 7cfdf118ca057baafd597c0b9577e98c4e7900a2 adds one actual UI journey and its strict read-only observation to the existing original production-annotation-native.py driver. The original b366 product bytes are unchanged.

## Exact native journey prepared

ProductionAnnotationEditorAcceptanceTests/testOriginalNotebookFullScreenHidesResumesAndRejectsChangedOwner uses the original app bootstrap, quick annotation Save, real Notebook chooser, real original editor text input, Hide and Resume controls. It creates two independent saved plain notes through the actual UI:

1. Clean saved-note opening, private original Notebook editing, hide/resume with the same private bytes, explicit original discard.
2. Dirty saved quick-note handoff to original Notebook without saving, further private editing, hide/resume, actual native profile switch and return, continued refusal to revive the former owner, explicit original unavailable-draft discard.

The second profile is created through the original profile manager before either note is captured. The test only reads the original UUID-bound workspace sidecar to verify the actual scene/profile transition. It never seeds a workspace/provider/account or invokes a synthetic ownership setter. The renderer is the original Notebook editor. All saved data reads use the existing original read-only SQLite observer.

Nine exact stages are required, in order: clean saved-plain, same-owner-resumed, discarded; dirty saved-plain, native-handoff, same-owner-resumed, owner-changed, aba-refused, discarded. Both rows must retain their original UUID, revision0 and plain preview hash, with no rich head/version. The ordinary Pinkha and backfill journeys keep their original five-stage rich-body assertions each; all four actual notes must remain distinct.

## Existing coverage and remaining gap

| Existing source/driver | Actual declared coverage | Changed-route coverage |
|---|---|---|
| runtime27-original-editor-native.py | Dedicated qualification-account original save/reopen/process restart | Does not substitute for ordinary chooser, hide or owner change |
| production-annotation-native.py before this change | Ordinary Pinkha saved-body/cold recovery and explicit backfill | Existing cases remain required; new third case covers the changed Notebook path |
| Existing Notebook sidebar/window declarations | Real original Notebook retained private-draft journeys | Neither is selected by the current original dedicated driver or standard catalogs |
| Existing ordinary Notebook save/cold-reopen declaration | Real original Notebook source/CAS journey | No full-screen hide/owner-change refusal |
| This additive source | Both full-screen callbacks, same-owner resume and real profile ABA | Prepared and typechecked; actual app execution remains pending |

This is deliberately the original dedicated production driver, not the unrelated system R2–R5 selector table. Its original source/SDK/native-image admission, original matrix, owned simulator, zero-skip result requirements and the two old rich-body verification bodies remain unchanged. The original count assertion is bound to ORIGINAL_SELECTORS, the exact same two IDs, while the additional third case verifies two separate plain notes.

## Source qualification actually executed

The read-only collector controls passed 40/40, including 35 actual refusals, on controlled ephemeral SQLite fixtures. Whole-original source/SDK/container guards and the entire two-rich-journey verification loop match the prior AST. The negative oracle contains a deliberate no-throw probe which correctly records failure, outside the expected-error handler. These controls are not an application or provider run.

The first standalone XCTest typecheck used all 44 current UI files with the retained historical command and failed on 11 diagnostics in SystemIntegrationOriginalStore: it omitted three explicit shared sources added to the actual current PBXSourcesBuildPhase. This failure is retained in native-acceptance01.

The second attempt adds those exact three original source objects from both Git and the actual prepared project: LibraryBackendModels.swift, LibraryStudyTextContext.swift and SourceTextIdentity.swift. All 47 exact inputs passed typecheck, exit 0 in 18.90seconds. The 1599 warnings in other unchanged input files are preserved; the changed test file has no diagnostics. No warning suppression was added. This is source qualification only, with zero executed native app cases.

## Sole execution and evidence

BUILD owns the original app source freeze, full application/extension build and native executor. After the composed source passes its original gates and genuinely builds, use the existing production-annotation-native.py prepare/run/matrix/collect operations and original runbook environment. The driver selects exactly three cases; it never grants full Native/Release/device acceptance from these focused results.

DELIVERY.json binds the exact Git source, product equivalence, failed and passing receipts. RAW-MEMBERS.json lists every raw input, command, log, result and mode. The archive was reopened and every member size/hash/mode was verified. The prior full-screen component packet's independent root validation is retained separately. G4/G5, physical device, durable crash-checkpoint, shared authority and broader original editor/provider acceptance remain open.

Independent root review is accepted for the exact source: ROOT-PEER-REVIEW.json binds all47 Git objects, the real command/typecheck result,40 collector controls and unchanged original predicates. It reports no protected source delta under the original owner classifier. Actual native cases remain0.
