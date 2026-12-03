# Guided tour navigation timing — OTZ-FINAL-05

Product commit: 21844d02054ff19d7c06727c177986d08074ffdf.
Local parent: 3f11867810f54ed6a8fdbbc7fc836b66ac6af9e4 (MiniApps evidence only).
Product ownership stays in the existing Otzaria UIGuideRun. No original SDK, renderer, navigation registry, UI, package pin or project membership changes.

## Observed regression and correction

The previous controller started a 15-second step deadline before the practice user pressed Open. Waiting one minute to read the instruction prevented any native action. Reading coaching text or using Explore for four minutes exhausted a 180-second whole-run wall clock and prevented Next or Resume.

The controller now starts each original native action's deadline at dispatch. It allows at most 15 seconds for that action and at most 180 cumulative seconds of active navigation over the run. Suspended actions and cancelled children count until they actually complete or join. Reading, preparation for practice and Explore do not consume that action budget. The existing 24-operation bound remains; pauses do not reset it.

The short observation window for externally supplied receipts is unchanged. A fresh user tap re-observes the current scene and invokes the original action port; it does not extend an old receipt or restore old authority. Scene identity, backend generation, scene revisions, visible presentation, intent matching, cancellation and child joining checks remain in the original code paths.

## Actual execution

On Google development-server, Swift 6.4.3 x86_64 Linux compiled the original UIRouting and Actions packages with -j 1 and no external package resolution. The deterministic test clock is the existing DiscoveryClock conforming to the original ActionClock protocol.

The baseline product controller is byte-identical to the parent. Three new behavioral regressions failed with eight assertions; nine existing tests passed. Full baseline run: 12 tests, exit 1. The candidate ran 18 tests, zero failures, exit 0. Its tests exercise:

- A manual user waits 60 seconds, then Open invokes a fresh action with a 15-second deadline.
- Reading coaching and exploring for 240 seconds preserve Next and a fresh Resume request.
- Twelve fourteen-second actions consume 168 seconds; only twelve seconds remain for the thirteenth, even with long human pauses.
- A cancelled suspended child spends time until it joins and cannot overlap a replacement action.
- An externally captured receipt is still rejected after its original 15-second window.
- A fresh action is rejected at its actual deadline.
- Twenty-four operations still exhaust the bound.
- A changed backend generation prevents a delayed practice tap from issuing an action.
- Existing scene/receipt/visibility, stop/replay and definition/RTL text checks continue to pass.

The initial background call timed out at the tool's 20-second limit during compilation before tests. baseline.log.json preserves that incomplete attempt. After confirming no process remained, compilation resumed in the same scratch cache with a 600-second background bound. baseline-resumed.log.json and baseline-result.json contain the actual RED result. candidate.log.json and candidate-result.json contain GREEN. No overlapping or duplicate native build ran.

## Limits and remaining acceptance

This is portable controller behavior with deterministic scene observations. It does not establish native SwiftUI/UIKit rendering, actual touch navigation, VoiceOver, RTL layout, real iOS background/foreground lifecycle, Simulator/Device Debug/Release or TestFlight acceptance. The current native candidate must still exercise delayed practice, coaching Next and Explore/Resume through the mounted original reader and guide UI. No historical Native116, Release114, Release136+2 or Study22 result is relabeled by this receipt.

The archived RED test source makes the baseline regression reproducible. Product source, test source, clock and package identities are in source-identity.json. MANIFEST.json hashes every payload.

Raw logs are stored losslessly as UTF-8 raw_text JSON fields with original byte hashes. XCTest emits trailing spaces in failure output; JSON encoding preserves those raw bytes without introducing whitespace errors in repository text. Readback was checked against the original run files.
