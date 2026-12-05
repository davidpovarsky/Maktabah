# STUDY-10: retained host commentary selection

## Result

The original host commentary Toggle now rejects a retained callback after the source request changes, while the original current-source predicate is false, or after its commentary group disappears. The correction is inside the existing Binding setter; there is no new UI component or model API.

The same 12 native SwiftUI.Binding XCTest methods ran against the original and candidate source on Mac2 with Xcode 27.0 / Apple Swift 6.4 (swiftlang-6.4.0.34.1), macOS arm64. The corrected baseline passed 8 methods and failed 4 (15 failed assertions). The candidate passed all 12, with no skipped cases.

These are focused component results. The Binding, original group descriptor, original selectedGroupIDs method and host getters are copied verbatim by the exporter. Reader preference storage/write counting and current-source readiness are explicit test boundaries. No rendered Menu, iOS simulator, full Reader, provider, session persistence, cold restart, multiwindow or application acceptance is claimed. The original STUDY-10 gates remain open.

## Exact product delta

Base: d4595a7ed552ac662747860b52c726134eee2c48.
Branch: otz/integration-study-menu-82e3b3e5.
Sole product path: Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift.

Before SHA256: 224cd286e4617367e4d3a12ff5bbcc699ff365007fd84763869b4f56eb0f049c.
After SHA256: 8862e3f57c36bf645a4c65348837f25117005ec47da908b80ab40a423df3f589.

The setter captures model.requestKey in its existing Swift closure capture list. Before any mutation it checks that key, model.isCurrent(viewModel), and membership of group.id in the current model.groups. The existing getter and six mutation statements remain unchanged. Inverting only this capture/guard reproduces the entire original file byte-for-byte. LibraryStudyLayoutController remains 4d1d0b45f3e1edc8bc4887eb46ccd8940f74759a869eca62b316cb8d9bb61108.

Selection is deliberately read live after the guard. Valid repeated use of one Binding and selections made through other current-source Bindings still preserve the latest preference/order. The 8 original-behavior controls cover enable, disable-to-empty, first-three commentary defaults, deduplication/order, repeated changes, another current selection, a fresh binding after navigation and a read-only getter. The 4 rejecting families exercise changed request, unavailable current source, removed group and foreign ID.

The change is in the existing downstream Study host. The earlier source ownership/provenance review is preserved in docs/hq-integration/20261205-study-commentary-selection/HANDOFF.md. No upstream-owned UI, shared SDK, project, lockfile, persistence schema, provider or renderer is modified.

## Reproduction

Run the committed exporter in an owned isolated package, using this directory's Package.swift:

```sh
python3 Tests/HQ/study-layout/export_study_host_selection_tests.py --source Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift --controller Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift --output <package>/Tests/StudyHostSelectionBindingTests.swift
```

Use baseline02/COMMAND.json or candidate/COMMAND.json for the actual invocation and environment. It is xcrun swift test with --jobs 1, --filter StudyHostSelectionBindingTests, an explicit owned package/scratch path and DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer. There are no external package dependencies, simulators or full application builds. Both executions used the same exporter, test methods, package, controller input and compiler. Test bodies SHA256: 0c68d09218a9dcb12e73288d266dbbb8cd108e2973fbee85542425214c5d6ff5.

Baseline02 raw log SHA256: 4fd064b9488ebd60b436432d5968b931da9927b7861911b03853d8b66c5ae5c5.
Candidate raw log SHA256: 617047e407b6896274f2bb4deac545029c1d76e3ccf485c2d43d2e19f09f5575.

## Execution and retained failures

The initial baseline fixture incorrectly used a class for the host boundary. The compiler rejected implicit property captures before any test method ran. The actual SwiftUI host is a struct; only that test declaration was corrected to match it. All 12 test method bodies stayed identical. The first raw compiler log, generated source, original exporter and command are retained under baseline01. A reporting-regex escape was also corrected before the genuine baseline; it did not change any assertion or product byte.

Mac1 rejected one short source probe with EAGAIN before process creation. This isolated Mac2 source borrowed only Git objects from the root source. Original mac-storage plan/lock/lease admitted 64 MiB for source preparation, then 512 MiB for each native component phase, including peer reservations and the 4 GiB OS margin. The corrected baseline process took 44.679 seconds; the warm candidate took 7.886 seconds. These process durations/RSS describe this test compilation/execution, not application performance. Every lease finished; no compiler or simulator remains active in this lane.

## Independent review and next boundary

Core performed a read-only review of the exact candidate source and its context and returned SOURCE_REVIEW_CLEAR. It confirmed that all guards precede writes, the getters remain live and no stale selection snapshot discards an intervening valid choice. This review did not rerun tests or grant additional native/UI credit.

Core also identified a separate follow-up for the original plan: Move Earlier/Later captures an index, and Default/Clear actions currently have no source guard. Those actions are outside this frozen Toggle correction and require their own demonstrated callback regression before any product change.

## Intake

Root owns normal integration and final source admission. Bind the new host leaf in the original source review before current application acceptance. The shared source freeze and original full application gates remain required. Rollback is a normal revert with no data migration. Preserve the raw evidence and owned workspace until root's retention handoff.
