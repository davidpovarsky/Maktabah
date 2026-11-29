# Independent original speech check on iOS 27.0

The five original fixture files are preserved byte for byte from Maktabah source 151060023534e3ce81bd3e54566359ceb35c851c. Their Git objects and SHA-256 hashes are pinned in Scripts/CI/voiceover-runtime270.inputs.json.

The original hosted run 45805582119 failed on iOS 27.2, build 24B8117, with AXVoiceOverAutomationErrorDomain Code 3 while sending moveForward. Its original Apple result and assertions remain unchanged. A read-only inventory confirmed the distinct iOS 27.0 runtime, build 24A434, is already installed on the owner's Mac; this diagnostic checks that exact runtime and Xcode 27.0 on the existing hosted xcode-27 lane because Mac capacity is constrained.

The single original test must actually enable Apple VoiceOver, move forward and backward, and observe its spoken label. The driver creates and cleans up only its own simulator. It does not fall back to 27.2, substitute accessibility labels for speech, skip a case, change an assertion or modify an application release gate.

Even a passing result qualifies only this independent Apple fixture. The actual application still requires its original two-iPad VoiceOver cases and every applicable current-source native, production-data, owner-signing and TestFlight gate.
