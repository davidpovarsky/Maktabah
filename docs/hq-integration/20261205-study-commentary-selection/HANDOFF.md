# STUDY-09: retained commentary menu ownership

## Result and scope

The original commentary Picker binding now checks the source request, the original controller's current-source predicate, the current group-selection snapshot and the selected ID before writing preferences or following a source anchor.

The same 13 native SwiftUI.Binding XCTest methods produced **9 passed / 4 failed** on the original source on Mac1 (84 failed assertions), then **13 passed / 0 failed** on the candidate on Mac2. Both used Xcode 27.0 (27A266a), Apple Swift 6.4 (swiftlang-6.4.0.34.1), macOS arm64. The 8 existing methods are byte-identical and passed in both executions. The five additions test stale request identity, original readiness, changed groups, invalid IDs and a valid fresh menu after a source change.

The exporter copies the entire production selection property and original group properties verbatim. Reader state, pane lookup and the existing model's readiness/group interfaces are explicit boundary doubles. No rendered Picker, iOS simulator, full Reader/Study UI, three-engine integration or application acceptance is claimed. STUDY-09 and W5 remain open for their full original acceptance.

## Exact product delta

Only `Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift`, inside `selection`, changes: capture `model.requestKey` when constructing the Binding, then reject a callback unless the key, `model.isCurrent(reader)`, `model.selectedGroupIDs(preferences) == selectedGroups`, and empty-or-available selection all match. The original getter, side-specific mutation, automatic reset, follow flag and pane-target lookup remain byte-identical. Inverting only the new capture/guard reproduces the complete original file exactly.

`LibraryStudyReaderHost` passes the original controller's `selectedGroupIDs` directly to each commentary pane. `LibraryStudyLayoutController.isCurrent` retains its original source key and byte-exact text test. Their complete file hashes are in VALIDATION.json. No model API, renderer, persistence format, shared SDK or project/lock file changes.

A retained old menu previously wrote a preference and moved/followed the viewport after a request/readiness/group change. The four new failing method families reproduce that behavior directly. Valid current-source preference changes, fallback display, restoration of saved unavailable choices and explicit automatic reset retain the original behavior.

## Source and ownership

Base: `483885b1b40b3df03bec6737dc675bf810025520`.
Branch: `otz/integration-study-selection-wave2-82e3b3e5`.
Product SHA256: `ae078d4c989e7c474167f5a3ca343884a1c305fa92670fbf43ec271a6a03aebe`.

| Path | Ownership / original introduction | Change |
| --- | --- | --- |
| Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift | DOWNSTREAM_OWNED, d476c7d6f71a7131aabbfd6f9f3948f4d4d3e688 | Existing Binding ownership guard |
| Tests/HQ/study-layout/export_study_pane_binding_tests.py | DOWNSTREAM_OWNED, ef7bd5c63e03a96c329b3080abf4b0e9eb49cba0 | Five focused methods and explicit model-boundary fixtures |
| This evidence directory | Downstream review evidence | Actual logs, inputs, source delta and scope |

Actual upstream main readback: bismillah-100/Maktabah `4203de5fd77beb119e5826e039be1a61325f7be0`. The complete upstream tree response was not truncated and contains neither affected path. No upstream sync was performed.

## Reproduction

Use the original exporter, then this directory's unchanged Package.swift in an isolated package:

```sh
python3 Tests/HQ/study-layout/export_study_pane_binding_tests.py --source Source/LibraryBackend/StudyLayout/LibraryStudyCommentaryPane.swift --output <isolated-package>/StudyPaneBindingTests.swift
```

Use the exact command in candidate/RESULT.json, substituting only the owned package/scratch paths. It runs `xcrun swift test --jobs 1 --filter StudyPaneBindingTests` under `/Applications/Xcode.app/Contents/Developer`. There are no external package dependencies or simulators. The original 322-component suite was not replayed.

Baseline raw log SHA256: `3b2e282aee323e8fb7b7eb651285d351f213099a7db25383a1ea3967e5cf1a79`.
Candidate raw log SHA256: `7872199cc6abcac03c2dee7b13276d328816c28a203b40a329037ec6cc5742c9`.
Baseline fixture SHA256 `aa545b151f8609af1f53b4cec958789d55a97e9e8a6273e024e52c29db000cd2` was re-exported byte-identically on Mac2 before applying the correction. That re-export was not a second baseline execution.

## Execution and retention

Mac1 baseline: 16.55 seconds, peak child RSS 627,048,448 bytes. Mac2 candidate: 60.35 seconds, peak child RSS 667,926,528 bytes. The original Mac storage plan admitted 512 MiB of incremental disk under its real lock/lease. The owned source, package, build and evidence measured 122,312 KiB after execution. The lease finished before handing the compiler slot to Core. Memory measurements are separate from the disk reservation.

Mac1 later rejected commands and structured edits with EAGAIN; its original source and baseline evidence remain preserved. The first Mac2 plan attempt timed out in the original 15-second xcodebuild-version probe, before admission, clone or compilation. The second set DEVELOPER_DIR for the intended original 27.0 compiler before calling the unchanged plan. The failed attempt is retained.

The independent sparse clone inherits a partial-clone object database. Git initially reported one missing unrelated inherited Search blob during checkout. Only this clone's original `origin.promisor=true` / `blob:none` settings were restored, and that exact 26,709-byte blob was fetched and verified by Git object identity. No parent checkout, Search source, acceptance guard or product byte changed. See GIT-SOURCE-CONTINUITY.json.

## Original A2UI producer handoff

The actual SDK50b adapter at `AI_HLY/Downstream/ChatPresentation/AgentSDK/HanlinA2UIAgentPresentationAdapter.swift` is still internal and conditional on HANLIN_A2UI_POC. The original producer was asked for a coherent public export/API, immutable source and bounded native handoff in Asana W1 comment `1221196209840446` (task `1221071215513385`), linked to Otzaria W5 `1221078484608088`. No replacement adapter, renderer, catalog authority or local SDK was created.

## Intake and rollback

Review and cherry-pick this focused commit onto the root integration branch. Root must bind the new product leaf in the final source review before claiming current application acceptance. Existing app-level UI gates remain mandatory. Rollback is a normal revert; no data migration is involved.
