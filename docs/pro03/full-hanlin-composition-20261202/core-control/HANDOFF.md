# Focused original ActionCore appIntent contribution lifetime control

## Result and exact scope

**PASS: one new XCTest case executed once, zero failures and zero skipped selected cases.** The genuine original standalone OtzariaActionCore package compiled under the existing GCP Swift 6.4.3 x86_64 toolchain. The test took 0.097 seconds; the bounded runner took 108.59754068299662 seconds including compilation. Original stdout reports exactly one case and zero failures. There are zero compiler warning or error diagnostics.

The case is `OtzariaActionCoreTests.ReadSectionActionTests/testAppIntentContributionRetiresOnlyAfterOriginalWorkerJoins`. Sentinel job `job_b39c453395c4` completed at 2026-12-02T13:11:25.866928Z, exit 0. The test runner started at 13:09:37.184499Z and finished at 13:11:25.757196Z. No old test case was rerun.

This closes the specific untested combination identified in the independent Hanlin ownership review: native appIntent invocation ownership, original source-text contribution, cancellation that returns before its actual worker ends, explicit finishNativeInvocation, and original-worker join. It is a Linux core test with the existing synthetic port fixtures. It does not execute an Apple App Intent, app, simulator, physical device, provider, production corpus or SDK build.

## Immutable source custody

The parent owns the shared source and index. They were read only. The package was exported from the exact immutable Git tree, without relying on its mutable checkout:

- Source repository: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-hanlin-full-composition-20261202`.
- Requested source tree: `458a27babbd70f0e8b8d2716bb6e0c680180214c`.
- Original standalone package tree: `d0fbe929fa63171dc9f4a74e33193022b2b04217`.
- Original package root: `Source/Otzaria/Actions`.
- Exact original package: 70 regular files, 871094 bytes. The manifest has no external package dependency.
- Original archive: `source-original.tar`, 942080 bytes, SHA256 `23bad713f699437cc0bdb2886daf9f05a34e170e27d8bd572bc7d62040380227`.
- Owned source copy: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-actioncore-appintent-control-20261202/package`. This is a test input copy of the original package, not a replacement ActionCore implementation.
- `INPUTS.json` records every original Git blob and before/tested SHA256. All 70 tested files were rechecked unchanged after execution.

The sole difference from the immutable package is one additive test method in:

`Source/Otzaria/Actions/Tests/OtzariaActionCoreTests/Engine/ReadSectionActionTests.swift`

Its existing SectionState, ContributionProbe, MockPorts use, test helpers and original methods remain unchanged. No product code, package manifest, resources, dependency or original test method was edited. The case uses the real original ActionExecutor and ActionDeadline paths.

| Input | SHA256 |
| --- | --- |
| Original ActionExecutor.swift | `6ea67f639b923df9c7fb605dea944ab0168c59dd1f36f67cdb48f346d5a95a00` |
| Original ActionSourceTextContribution.swift | `119b75bab9183a652086aa53023029f8cbc7a7b7bb26928621912b342ec462c3` |
| Original ActionExecutionContext.swift | `aac053ac7dea75abe5eadac90f29e1605118ab20a886c9d1065f5b58d46342b9` |
| Original ActionDeadline.swift | `3cbeb8013798aba9782059e29bddf88d21a98714d6e2e342d7fc5e2257ba2c49` |
| Original Package.swift | `f3c61079df27e8b27ad08675db230b478995218f3f781993488a622390799944` |
| Original ReadSectionActionTests.swift | `4cd40023ce5dffa4b71d903e5ad6ea53f41a11769678188169f1007dc04f51ec` |
| Tested ReadSectionActionTests.swift | `9673f9dd3a99c34b4cddef4bec3f0a82dd858622bc0d16b51f4ed4356cff425b` |

The source review that motivated this case is `/mnt/development/projects/evidence/otz-pro03-debug-sdk-20261201/hanlin-541-ownership-independent-20261202/closed/REVIEW.md`, SHA256 `f0d884db0535a1ae30ec78d3a22b7cedee2823ff9903a47940554c610c708a26`. Its prior source-only findings are not relabeled as execution.

## What the case actually checks

The context uses the native `.appIntent` origin, nil foreground scene, discovery/contentRead scopes without navigation, the exact book:1 work grant and a one-action budget. The real executor has two ledger slots so a full ledger cannot hide the budget predicate.

1. The original contribution callback enters the existing actor gate. Its actual Core worker remains suspended even after cancellation; the execution result returns cancelled with no contribution data.
2. finishNativeInvocation is called while that worker remains held. Ordinary replay and a different work authority both receive request_replay_conflict. A fresh request on the same native correlation receives action_budget_exceeded while a ledger slot is still free. The ordinary source port has not been read.
3. The real waitForOriginalWorker call cannot complete before the gate is released. This uses the original existing XCTest inverted-expectation pattern, plus an explicit join-request signal.
4. After the actual gate release and original worker join, a fresh ordinary source request on the exact same correlation completes. This demonstrates budget and native ownership retirement, rather than borrowing a fresh correlation's quota.
5. While that new entry remains retained, a second ordinary request with a fresh correlation also completes. Both ledger slots are now usable; a leaked original held entry would have prevented this second admission.
6. A different work authority cannot retire the new original correlation. With both legitimate entries retained, another request still returns request_ledger_full.
7. The contribution callback ran exactly once. Only the two fresh ordinary requests read SectionState, and neither inherits the contribution field. Both legitimate invocations are explicitly finished at the end.

The method contains 13 static XCTest assertion calls and two expectation waits. The runtime reports one case; it does not report an assertion count. The hold/join checks establish the exercised scheduling boundary, not every possible concurrency schedule.

## Exact execution

```text
/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift test
  --package-path /mnt/development/projects/worktrees/Maktabah-otz-pro03-actioncore-appintent-control-20261202/package
  --scratch-path /mnt/development/projects/worktrees/Maktabah-otz-pro03-actioncore-appintent-control-20261202/execution/swift-package-build
  --jobs 2
  --filter OtzariaActionCoreTests.ReadSectionActionTests/testAppIntentContributionRetiresOnlyAfterOriginalWorkerJoins
```

Actual UID 1000 (ubuntu). The executable resolves to the existing Swift driver, ELF x86_64 (machine 62), and reports Swift 6.4.3 (swift-6.4.3-RELEASE), x86_64-unknown-linux-gnu. The package uses its original Swift 6 language mode. SwiftPM and Clang module caches are confined to the owned execution directory. No package installation, runtime replacement, external dependency resolution or Apple allocation was used.

Runner timeout 300 seconds; Sentinel wrapper bound 350 seconds. No timeout or signal was needed. The owned process group was 2190639. Free-space observations were 7235469312 bytes before and 6903201792 after; these concurrent-host observations are not exclusive build-allocation measurements.

Swift compiled the original test target in order to run the selected method. Compilation of existing test source does not constitute re-execution or renewed acceptance of those test methods.

## Reviewable deliverables and intake boundary

All paths below are relative to `/mnt/development/projects/worktrees/Maktabah-otz-pro03-actioncore-appintent-control-20261202/evidence/attempt01`:

| File | Bytes | SHA256 |
| --- | ---: | --- |
| test.diff | 5177 | `663db5aae88f27d7b4c868311a051978305a0a032b967d2bf24d628675ad04e2` |
| INPUTS.json | 41716 | `3cfe95076e61a4a5ed4a5c31bdff8fa417b3678c2be231d391ee21801d886a3d` |
| RUN.py | 4737 | `963659c82dc3dc31d9a8bf691addb3d4f71961947e89c185a232f83a99fdd7a5` |
| LAUNCH.json | 1994 | `2ed8e03359f50ef9fd71853bf4b6efd87d792556727e3712ac1a2d612ce21c09` |
| RESULT.json | 1180 | `672df9d28806543272e7b053574939c18f35755ccf3afcd064bd94d2218e4548` |
| stdout.log | 666 | `eaba05609aacc2013b7ad79079ec53c89afacd6750329b5a17b5ffbf376e6ba1` |
| stderr.log | 951 | `2b9b7a36cce227b665eb7509bd6c184f6d9937f4ed08515daef0c600e96b2504` |

No commit, merge or publication was made by this worker. The parent can review and apply the exact one-file patch only against the recorded original test preimage, while independently retaining the tested product source closure. No application source gate, Native116, Release136+2, MiniApps, Hanlin Live, System R2, App Store or signing gate is awarded by this portable case. There is no requested additional test rerun.
