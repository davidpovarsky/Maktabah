# Current Reader component: actual two-method acceptance

The two existing reader integration and grant-scope XCTest methods passed on immutable Maktabah `84892328e7044f6d0dcb0ba0a9be1e161a81866e`, using original Hanlin SDK `73ff7415a09fa4884ac7dc7447e9a76a6b5c8548`, TorahInspectorKit `fc4b0aca347e6ad9f9172231b3f06d0fba184fea`, and the actual ActionCore40 source tree `eb902fc55fc7e5b7529716dda81897a4c7b9e7ec`.

## What actually ran

`tools/hq-hanlin-host-contracts.py --current-reader` uses the complete unchanged original nested AgentSDK, Platform and TorahTools packages and the original ActionCore package. Its product-only consumer harness links the actual HostAdapter, Torah installation and existing test source. The two selected methods are:

- `testCurrentWorkReaderExecutesAllSixOriginalCorePorts`
- `testCurrentWorkReaderGrantPreservesRiskAndExactOriginalScope`

Sentinel job `job_0c61af02c336` executed once on Mac2 with Xcode 27.2/27B52, Swift 6.4.2 (`swiftlang-6.4.2.1.9 clang-2100.4.1.1`), macOS 27.0/26A428, arm64, one build job, and complete strict concurrency. The original strict XCTest verifier reported `EXECUTED_PASS`; the raw suite executed 2 tests with 0 failures. The native driver exited 0, was reaped, and a subsequent custody check found no owned process. The Mac2 compiler slot was released.

All 756 watched inputs remained unchanged: 709 full nested SDK package files, 41 Core package files, 3 actual host/installation/test files, and 3 harness/driver/verifier files. The inventory includes source beyond the selected compiled targets and is not a count of executed tests. All seven actual SwiftPM checkout revisions and their tracked clean states matched the captured `Package.resolved`, including exact Kitfc4.

Before that compile, the final immutable driver refused one owned untracked Core source fixture with `Actual Core source inventory differs from the original Git tree`. No Swift log or native dispatch was produced for the refusal. Only the exact owned fixture was removed before the successful compile. The source-staging record separately preserves unchanged hashes for the original installed SDK's generated manifests and three installation markers.

## Evidence and limits

[ACCEPTANCE.json](ACCEPTANCE.json) ties the source identities, actual results, toolchain, dependency pins, process custody and scope together. [reader2-native/result.json](reader2-native/result.json) and [reader2-native/swift-test.log](reader2-native/swift-test.log) are the original output, unchanged. [PROOF-FILES.json](PROOF-FILES.json) binds all 17 raw proof files; [TRANSFER-READBACK.json](TRANSFER-READBACK.json) records the verified 18-entry archive transfer. The actual compiled XCTest bundle and its 77,303,328-byte binary remain on the owned Mac2 path, with hashes in [launch-848923/EXECUTABLE-IDENTITY.json](launch-848923/EXECUTABLE-IDENTITY.json).

The raw output contains 10 `warning:` tokens across 8 rendered lines and 7 distinct literal lines. Three semantic groups remain visible: the original OpenTelemetry watchOS v4 deprecation, HanlinAgentSDK pkg-config/sqlite3 discovery notices, and the original SDK73ff LocalTextProvider optional `.none` warning. No warning was suppressed and no source was changed during the run. The provider correction has its own original-source qualification and is not silently included in this receipt.

This closes the narrow current Reader integration/scope component gate. It does not relabel the historical Reader19 cohort, rerun binding9/TorahTools13, qualify unified-root SDK ABI, invoke a model provider, or accept the full application, live corpus/UI, Simulator/Device signing or TestFlight. Three preliminary CLI refusal checks used an earlier driver snapshot and are not counted as native evidence for this immutable revision.
