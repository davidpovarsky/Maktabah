# R3 shared-input cancellation regression — 2026-12-01

## Scope and source

Conversation: OTZ-PRO-01 — System Integration & Apple Native.
Worker: /root/intents_extensions; Heartbeat agent agent-ae9b9a53506e4a1182b6a9f63b990ef7; run chat-26f7f1f9d668428d9db30e521e1db14f.
Base: 119da35656b330d98c171520fcd3212cc034c20a.
Isolated branch: otz/pro01-share-cancellation-20261201.

Only the original shared-input token and its original contract test are changed.
The captured Progress now belongs to the same locked terminal transition that
sets finished and detaches the continuation. A concurrent Progress installation
therefore either belongs to that transition or observes finished and cancels
itself. Progress cancellation and continuation resumption run outside the lock.

## Actual red/green evidence

| Run | Exact production SHA-256 | Result |
| --- | --- | --- |
| Original | 8d57a50c4e5a9d2591cf997355e7dffde8ba1eca6e27199f2fc0e498bfc32071 | Compile 0; run -4. Fourteen uncancelled Progress instances in 20,000 concurrent cancellation/installation iterations. |
| Candidate | eb67bc34af1816529cc562c94c392ccfcb12a6514f1d5dbba2966e4a32cc4c57 | Compile 0; run 0. Zero uncancelled Progress instances in 20,000 iterations. |

The original failure was observed, not inferred from a source pattern. It is
preserved in portable-red.json. The candidate receipt is portable-green.json.
The candidate suite also retains the existing input bounds, Hebrew UTF-8,
supplied-source identity, Safari selection, synchronous completion, duplicate
completion, cancellation before continuation, late Progress and running
Progress checks. It adds success-before-cancellation and a reentrant
cancellation callback that must not deadlock or replace the cancellation result.

The red regression test SHA-256 is
20e0ae28ac609750b11e08649487b75ac75eb49650f4096448b11845e8114c1e.
The final candidate test SHA-256 is
cce254daf8511fb1a49e3b3d67ed0baee4314786853376e415746aab9f1f9582.
The final test additionally includes the callback reentrancy check; its race
loop is the same as the red test.

## Reproduction boundary

Executed on Google Cloud with the existing x86_64 Swift 6.4.3 Linux toolchain:

```sh
/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc \
  -swift-version 6 -Onone \
  Source/ChavrusaText/SystemIntegration/Share/Core/MaktabahSharedInput.swift \
  Tests/HQ/system-integration/share/ShareInputContractTests.swift \
  /path/to/SafariKey.swift -o /path/to/ShareInputContractTests
stdbuf -oL /path/to/ShareInputContractTests
```

The only external platform fixture defines the unavailable Safari dictionary-key
constant on Linux:

```swift
import Foundation
let NSExtensionJavaScriptPreprocessingResultsKey = "NSExtensionJavaScriptPreprocessingResultsKey"
```

Production token, NSLock, Progress and checked continuations are compiled and
executed without substitutes. This is portable component evidence, not
NSItemProvider, Apple SDK, Safari/Notes host, real device or release acceptance.
The existing Apple contract suite remains the native verification entry.

Full commands, input hashes, timestamps and log hashes are in the receipts.
The runner, stdout/stderr and original edit backups remain at
/mnt/development/projects/otzaria-portable-source-stage-20261201/OTZ-PRO01-Extensions-evidence.

## Publication coordination

All 40 workflow event definitions at the exact base were inspected before
publication. This branch matches no branch-scoped push workflow. The sole
unscoped branch-push workflow is zayit-search-gates.yml, whose paths are
Vendor/ZayitSearchPort/** and its own workflow file; this change touches neither.
No workflow, project, signing, App Groups, storage, editor or package metadata
was changed. No native build was dispatched by this worker. SYS-R3 remains open
until its full acceptance conditions are met.
