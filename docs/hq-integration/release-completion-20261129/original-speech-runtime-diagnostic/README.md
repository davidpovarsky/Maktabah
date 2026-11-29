# Original Apple VoiceOver diagnostic: current result

Observed 2026-11-29. The unchanged original Apple fixture at source 151060023534e3ce81bd3e54566359ceb35c851c was compiled and executed on actual Xcode 27.0 / iOS Simulator 27.0 (24A434), iPad Pro 11-inch (M5).

Run: https://github.com/davidpovarsky/Maktabah/actions/runs/46264697965
Diagnostic source: 5baed21aa74ad2deb523b7c81145277afe6bccf4.
Job: 141351946926.
Hash-verified complete xcresult artifact: 15312196475, 33,887,558 bytes, SHA-256 af731d13410b02a9349a629ffb4abfdb6c0a542f4ec27709edcb485b38ba30a1.

Actual result: zero passed, one failed, zero skipped, zero expected failures. Apple reports AXVoiceOverAutomationErrorDomain Code 3: Failed to send moveForward command. The original five fixture inputs are unchanged before and after execution. Only the diagnostic-owned simulator was removed after retention.

The independent original 27.2 observation, run 45805582119, artifact 15110381066 (SHA-256 28c6c87a3dd63d5307e920c74deb9e7e0f21ac7ca19617476e624ab968408e07), reports the same actual service error. The available 27.0 runtime has therefore not established a working alternative. This does not prove a failure in the application's accessibility semantics.

These results carry no application-native, SDK, Release114, physical-device, or TestFlight acceptance. Original application assertions and release gates remain unchanged.

Apple's current accessibility testing guidance directs actual VoiceOver testing to physical devices:
https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app
The API reference documents the real VoiceOver service but does not establish that this failed environment supports the required speech:
https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice
