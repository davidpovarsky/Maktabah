# Original Hanlin Stop acceptance — 2026-12-05

PR58 source 23be8fa109855b2c65bdd5ac48f3f6752a284b95 passed all five original Stop controls on Scaleway Mac2 using unchanged original Hanlin SDK 3aeb0fd6fbe13fe101665626a38efb8191318c16. Swift and the original runner exited 0; XCTest reported five executed tests and zero failures. Execution finished at 17:14:22 UTC.

The complete consumer Stop declaration ran against complete original AgentSDK/Platform packages, original host/provider/store fixtures and all six locked dependency pins. All 705 SDK input files remained unchanged. The original verifier found no missing or failed methods. Xcode 27.2 / Swift 6.4.2 supplied the native compiler.

The controls cover same-UUID continuation and rejected late output, one joined worker and blocked early next turn, the original host barrier, explicit close during Stop, and an uncertain receipt retaining the failed Stop. Prior causal RED executed one method with the two expected assertions; its launcher timed out, so its process exit remains unknown. Its raw log, original inputs and old wrapper interpretation remain preserved.

The exact three-file PR patch applied cleanly to integration 2a2193d3d0d004499e6385fd795b111ae68e867a and ec841dbebe77aecbe44b58a64f5522afae84c14b. This documentation changes no production code.

The first two new launches ended before Swift execution: mac-storage required an internal dependency metadata path, then its build command proved xcodebuild-only. The actual SwiftPM run used its original storage plan, the exclusive standard workspace lock, an owned storage-active marker and the unchanged runner. Both failed-launch receipts remain preserved. The copied cache produced stale-path warnings; remaining package/compiler warnings are retained without a warning-free claim.

This is original component acceptance. It does not establish UIKit navigation, a remote provider, current 9438102 SDK acceptance, unified SDK ABI, full-app compilation, signing or TestFlight readiness.

ACCEPTANCE.json carries the compact original result. SOURCE-APPLICABILITY.json records applicability and hashes. RAW-TERMINALS.log retains actual native terminals. ARCHIVE.json records verified encrypted offload with independent byte/hash readback for the complete evidence, including RED, GREEN, exact declarations and full input manifests.
