# Admission required for this new Live selector

## Current runner remains unchanged

`Scripts/CI/runtime27-hanlin-live.py` remains at original Git blob `f2ef9c569379e5d86fc1ee444552593ed77347a2`, SHA256 `e3d6adb319bea4f3b9866e64eb24447cd394d615d1a044ac9065b3202b858beb`.

Its fixed selector is the existing saved-catalog/read-revocation test. Its reviewed-source constant is `d3da55417a30e9a06b0255e2d0b561955034b260`. Its explicit selector/source/image/private-input/witness guards will reject this new selector. They must not be bypassed or relabeled.

No execution was requested by this commit. Root owns future source/image admission, reviewed runner changes, shared Mac scheduling, credentials, cleanup, and evidence retention.

## Inputs for a future reviewed route

Select only:

```
HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities
```

In addition to the original R27 real-UI fixture/workspace inputs, supply:

| Test-runner environment | Requirement |
| --- | --- |
| `OTZARIA_HANLIN_LIVE_PROVIDER_CASE` | `1`, matching the original private form input route |
| `OTZARIA_HANLIN_LIVE_CONTINUATION_CASE` | `1`, explicit new-selector admission |
| `OTZARIA_HANLIN_LIVE_NONCE` | Fresh canonical uppercase UUID; same as the one-use private input |
| `OTZARIA_HANLIN_LIVE_MODEL` | Actual admitted Gemini model; agrees with the original form |
| `OTZARIA_HANLIN_LIVE_SECTION` | Original independently derived current fixture line |
| `R27_EXPECTED_OTZARIA_WORK_KEY` | Original fixture work key |
| `R27_EXPECTED_OTZARIA_BOOK_TITLE` | Original fixture book title |

The existing staging route exports test-runner variables through `TEST_RUNNER_<name>`; any reviewed selector extension must retain that original forwarding mechanism and ownership checks.

The original app receives only the existing provider-case and nonce flags from the XCTest. The extra continuation-case flag gates the test itself. `HANLIN_COMPOSER_CAPABILITY_UI_FIXTURES` must remain absent. The selected Skill comes from the actual original enabled production catalog.

Use the original private file contract unchanged:

```
Library/Application Support/OtzariaHanlinLiveProviderAcceptance/provider.json
```

Its nonce, actual API key, model and original Google-compatible endpoint are staged and consumed only by the existing original route. Do not print/read the key through XCTest or create an alternative credential path.

## Required owner review before execution

- Bind the new test/product source trees and original 9bc SDK graph to an actual Debug app and XCTest image.
- Perform an original Apple XCTest typecheck/build for this candidate; the retained Linux parse is syntax only.
- Extend the explicit Live selector and new witness collector as a separate reviewed runner change.
- Preserve single-device lease, one-use private input, source/image hashes, evidence scanning, cleanup, and failure retention.
- Preserve the existing saved-catalog/read-revocation selector and witness contract.
- Run this new selector once after admission. A provider response mismatch or missing native/SDK oracle is a failed run, not a reason to substitute output or repeat requests until it passes.
