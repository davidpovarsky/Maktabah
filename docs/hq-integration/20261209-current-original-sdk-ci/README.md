# Normal CI consumes the current original Hanlin application contract

## Problem and correction

The normal iOS workflow at addc3826ea3087b3b31c01644bb746de52bb8baf still pinned e00498e33f106cc43be0476ffa2e09329c8ca300 and invoked the legacy four-package route. The actual host gitlink and current original SDK15 contract pin 284b54803ab9708526cb19afcd5b89f36b72b141. Historical PR36 expressed the full-application intent but used an older source pin/contract and did not supply prerequisites now enforced by the original installer.

Only the three existing SDK consumers (swiftpm, simulator-build, device-build) change:
- Select the existing installed Xcode/runtime before SDK materialization.
- Check out the immutable original Hanlin source separately, without persisting checkout credentials.
- Preserve the host gitlink equality check and additionally check the original source HEAD.
- Remove only the empty regular Git-created Vendor/HanlinSDK placeholder, using rmdir. Reject linked parent/destination and preserve any occupied directory or file.
- Invoke the unchanged original application-v1 route with the exact package-graph-sdk15-v1 selector, current pin, explicit original source repository/cache and a separate absolute native cache per GitHub run/attempt/job.

Triggers, permissions, workflow inputs, concurrency, runner labels, other jobs, notification steps, conditions, timeouts and all original build/acceptance steps are preserved. No SDK/admission driver or source profile is changed. This isolated branch is based on addc; it is not the first-release carrier and does not merge next-wave product pins.

## Actual verification

Job job_340835422348 ran 2026-12-09 13:39:45.776–13:39:49.720 UTC and exited 0.
- The original WorkflowContract is updated for the current original contract and run by itself. On the unchanged workflow, 4/8 methods pass and four methods fail (six failure records including three job subcases), with no errors. The candidate passes 8/8 methods.
- Structural comparisons preserve every unrelated original workflow step/setting. The actual small inline placeholder program runs on temporary directories: absent and empty placeholders succeed, while nonempty directory, regular file, symlink, dangling symlink and linked parent fail with their data unchanged.
- The actual unchanged original CLI, in contract-only mode, verifies the genuine Hanlin284 source: exact tree f7c708e596465c387c654a63b8a31ade3d83c01a, 38 original contract/source files and 26 manifest inputs, 15 original products. It reports SOURCE_CONTRACT_VERIFIED, originalAppAdmission=false, nativeAcceptance=false, materializationExecuted=false.
- The old e004 pin is rejected by the real original contract selector before any output/materialization.
- All non-WorkflowContract test bodies are byte-identical to addc and were not redundantly rerun.

RESULT.json SHA-256: cd32205a89019a262bcbd26d636b8a0babdcc21ad94bf4d8b068e06a62ed752c.
GREEN.json SHA-256: 654234b34ee70a17dacdd8d0ad8ac5561794ca0ca74caea0dfa0825a6c766e21.
Workflow SHA-256: 64becb50ee8f5c146cebd58752f29a83e65f9ac4351b235424a106454143825b.
Test SHA-256: a226d13da74767ca6e12f5643f86bc3688a9a5da70064bc5ff9d4234b1d66224.

Controls use an isolated Python3.12 environment with PyYAML6.0.3, whose official downloaded wheel SHA-256 is fc09d0aa354569bc501d4e787133afc08552722d3ab34836a80547331bb5d4a0. The earlier environment setup job installed it successfully, then failed a read-only lookup of a missing historical runner blob; that result is preserved and is not a passing test. The actual control job uses the original current WorkflowContract class.

## Remaining acceptance

These are source/workflow contracts and a real original source-only admission. No GitHub workflow was dispatched, SDK was installed, native dependency was downloaded, Swift app was compiled, or new native/UI/release acceptance established. An authorized coordinated future CI run must test actual installation and the existing native gates. First-release original local build ownership remains with BUILD; current admitted SDK/cache roots are untouched.

Worktree: /Users/m1/builds/otz-normal-sdk-ci-05536079/source
Branch: otz/current-original-sdk-ci-05536079


## Independent source review

ROOT reviewed the exact source and original executed evidence and accepted only the isolated source/component scope. The immutable decision and explicit remaining native/product limitations are retained in INDEPENDENT-ROOT-REVIEW.json (SHA-256 6aeff436f90231da468588352c0c75377dfac9d791d9a7548a3b925ad8b18bc1). No implementation or test bytes changed for this evidence-only checkpoint.
