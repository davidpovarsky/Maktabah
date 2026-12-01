# Explicit original Debug consumer

This is orchestration for the original successful Debug SDK job from the failed workflow, with separate actual app/native outcomes. It grants no Native116, Study22, Release, device, archive or TestFlight acceptance. The default all-three route and the dedicated Study22 producer remain unchanged.

The implementation starts from `2ded7016f2b04d04ccfb81eb788ed7757931e20c`. Its changes are downstream CI composition: the new dispatcher, three explicit source-aware selections, focused portable controls, and two reserved optional `--debug-admission` hooks. No SDK engine, source admission, private mirror transport, application source, project file, test selector implementation or lockfile is changed.

## Prerequisites

The single queue owner must allocate actual Apple execution. This change launches no native job during development. The execution checkout must contain the complete committed source and original historical objects, current committed Debug admission/provenance, original restored SDK and app dependencies, exact source manifest and compatible original toolchain. A portable check, an SDK job success or a previous app result cannot substitute for these.

Use the original SDK restore operation with the root-reviewed input:

```sh
python3 Scripts/CI/restore-original-editor-hosted-distribution.py --admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json
```

Set `EXPECTED_CHECKOUT_SHA` to the full immutable checkout and `FAITHFUL_RUNTIME27_IDENTIFIER` to the actually available SDK-matched OS27 runtime. No `GITHUB_RUN_ID`, run attempt or other GitHub identity is generated for local execution. Do not set Release, transferred-xctestrun, baseline or matrix-selection environment overrides. The current original successful-job marker is mandatory; unmarked/full-three/Release/device inputs fail closed.

The app is built at the original `build/DerivedData` path with its actual `miniTest10` build-time profile, required for cold MiniApps callbacks. This profile does not substitute for the full production database installation required by the original hosted or production UI paths.

## Operations

```sh
python3 Scripts/CI/runtime27-debug-consumer.py build --debug-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json

python3 Scripts/CI/runtime27-debug-consumer.py hosted --debug-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json

python3 Scripts/CI/runtime27-debug-consumer.py matrix --debug-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json --selection Scripts/CI/runtime27-debug-hanlin-ipad.inputs.json

python3 Scripts/CI/runtime27-debug-consumer.py miniapps --debug-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json --miniapps-inputs Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-final-completion.inputs.json
```

These are separate operations, not an instruction to execute unrelated passed tests again. Choose the relevant accepted source and queue allocation. `build` delegates the unchanged real app build command; the original prepared-input capture/digest and measured compiler-capacity options may be passed through explicitly. It produces only app/UI build credit. An existing matching build is consumed by the other operations without rebuilding it.

`hosted` delegates the original real hosted build, six menu methods, production v40 installation and original Embedded source observation/sealing. All original signatures, entitlements, immutable app inputs, XCTest assertions, zero-skip checks, original provider inputs and owned-device cleanup remain required. Its only new branch selects a verified single Debug admission and an explicitly local actual runtime context. The real hosted build may add its original native-test plug-in and change signature storage; the existing `immutable_app_inputs()` rule is reused, with full before/after inventories also retained.

`matrix` delegates `run-faithful-ipad-matrix.py`. The selection file is committed JSON containing only the schema, device and exact case IDs. Case IDs must exist in the current original native/device contract and pass the unchanged Swift frontend declaration verifier. No newer source test is inferred from a task or another branch. One original cohort is selected per attempt; its interaction label and HID requirements are retained. The corresponding original Safari oracle is added for iPad cohorts. Build that unchanged original oracle through `build-faithful-prototype-reference.py` in the agreed queue before an iPad attempt. Study selections retain the original source-oracle staging, which requires real compatible provider/Embedded capture inputs; the original hosted operation supplies those inputs.

| Committed selection | Requested UI | Required separate oracle | Scope |
|---|---:|---:|---|
| `runtime27-debug-hanlin-ipad.inputs.json` | 1 | 1 | Original iPad current-work consent/revoke, without Send |
| `runtime27-debug-hanlin-phone.inputs.json` | 1 | 0 | Original phone current-work consent/revoke, without Send |
| `runtime27-debug-study-ipad.inputs.json` | 3 | 1 | Original Otzaria, Sefaria and Embedded four-mode methods |

These are preparations, not executed native passes. Hanlin Live still uses its original provider/credential driver. The focused matrix rejects MiniApps, live Hanlin and original-editor receipt-sensitive suites that require a dedicated original driver.

`miniapps` invokes the existing original prepare/export/restore-producer/run/collect functions. It requires the committed original producer input and its actual compatible producer archive, source objects, shared bridge, signatures, App Group, native image origins, actual callbacks, durable SQLite receipts and all three original methods. It does not reconstruct a producer or substitute UI. The current wrong-library recovery selector remains separate: it is not one of those three methods and cannot inherit their receipt shape. Its additional original-provider enrollment needs a separately reserved reviewed change.

## Evidence and refusal boundaries

Every consuming operation requires the genuine same-checkout app build, actual app/UI runner and unfiltered generated xctestrun. The SDK check re-enters original `admit()` against immutable committed configuration, authenticated producer/mirror provenance, full original distribution bytes and actual signatures. It cross-checks the original build's single distribution receipt and app-target plan before the unchanged `require_unchanged()` and `verify_built_app()` guards. A locally supplied success JSON does not grant SDK admission. Toolchain/source/runtime and relevant product fingerprints are required before and after.

SDK rechecks retain their output in separate owned evidence directories. Original build admission and embedding receipts are read; a byte-exact embedding receipt is carried into each new verification directory, preserving prior logs. Original matrix/hosted/MiniApps raw results remain authoritative. Every selected method and original oracle must pass with zero skipped or not-run methods, and actual owned simulator cleanup must pass. Interrupted or partially completed operations are failures.

Wrapper results are under `build/artifacts/runtime27-debug-consumer/<operation>/RESULT.json`. Exact original producer logs/results keep their existing paths. Existing attempt directories, original matrix results, per-cohort result bundles and command logs are refused rather than overwritten. Archive completed evidence through the existing development archive workflow before reusing those original fixed output locations; this script performs no foreign cleanup.

## Portable verification

The new `test-runtime27-debug-consumer.py` exercises refusal, explicit selector, original Swift declaration, actual runtime/result-shape, default projection dispatch and original SDK/signature delegation boundaries. Hermetic fixtures/stubs are used only for portable call-boundary controls; they are never app, SDK or UI evidence. The current original full suites are not replayed.

Google requires its existing x86_64 Swift 6.4.3 bin directory in PATH so the unchanged original declaration verifier can parse its small portable Swift fixtures. The initial default-PATH failure is retained beside the successful follow-up; no verifier fallback or regex was added. `CONTROLS.json` records exact attempts, source/log hashes and limits. Actual app/native execution remains pending the coordinated Apple runner and current admitted source inputs.
