# Original iTorahCommunicationKit lifecycle correction — 2026-12-10

Owner: OTZ-AI-EDITORS-SHARED-SDK-MASTER-CONTINUOUS-PRO, conv-b1d564284a25480897fa233d908265cf.
Scope: existing producer and its existing Maktabah pilot consumer; production services and the TestFlight release branch are not changed.

## Source
Original producer: 74e81d9350916b05fb13527a0f4b9a4cac8408cc.
Existing consumer API correction: Maktabah PR126, c898a700f370c2495643f57837a42dee74b7363e.
InvitationClient.swift and InvitationTests.swift are synchronized byte for byte from that accepted review input to the original producer. No additional endpoint or permissive validation is introduced.
Package.swift and Package.resolved remain pinned to the original LiveKit 2.21.0 / LiveKitComponents 0.1.7 dependencies.

## Product correction
The original session could not leave while a credential or SDK connection attempt was busy. Each join now owns a task and an attempt ID. Leave invalidates that ownership, cancels the pending attempt, drains an active SDK connect and disconnects again before allowing reuse. Old credential/catch/defer continuations cannot mutate or disconnect a replacement attempt. Cancellation is not surfaced as a failed call.
The original invitation controller cancels its own HTTP redemption and session. The original SwiftUI invitation and room panels expose Cancel while connecting; collapsing an established panel continues to preserve the call.
TokenProvider is now escaping because its lifetime is explicitly owned by the connection task. All original SDK sources and native tests compiled together. Full application consumer acceptance remains with PRO-01.

## Executed evidence
- New ConnectionLifecycleTests against unchanged producer: 3 test methods, 7 failing assertions. Baseline log SHA256 e7eca9b1ef1588384105ca3a6d961b681e997a362bfa395e4038978d1c14da3b.
- Same 3 methods against the initial lifecycle correction: 3/3 passed. Candidate log SHA256 adacd641b32d2c1cde89d3ac4b02e9419efda28e5f02822438ee586b97bca524.
- Original two-client NativeRoomTests.testNativeRoomStudyAnchorAndMedia: 1/1 passed. Real native LiveKit SDK clients, real isolated loopback server and synthetic video publisher, bidirectional Hebrew study anchors, stale sequence rejection, video subscription and disconnect. Supervisor log SHA256 1e0653db0ce4399b1651232ac96e06a8d409ecb752f0b78e94258d2eb3e5c476.
- Independent source review required a final disconnect after draining connect. That change was applied and accepted by a separate lane.
- Final exact source: NativeRoomTests.testCancelInFlightJoinDrainsOriginalRoom passed 1/1, observing the real SDK connecting state, then leave, completed cancellation, disconnected/busy/failure assertions, same-session reconnect and final leave. Supervisor log SHA256 16adfb460ab045970a657aa76241bbf79f53d49eb3f00e5b65ea4e3f59f64aea.
- Final CommunicationSession.swift SHA256 7d7b35e22b629f3f8035b979e856d924523c7e121613841588213d4db1211675; NativeRoomTests.swift SHA256 81096518f4ff377f0613c4ba0b70ce84e6b108e557c50b18b5d1204297d19064.
- Package.resolved SHA256 d598c6940468feda24ab558ab3b7e6d9cca13bfb3ac0016a50e81d4c62804832.
All local test servers/publishers stopped. No full app build, physical-device media/permissions, account invitation acceptance, screen sharing or new forced-TURN result is claimed by this patch. Previous valid forced-TURN evidence is retained rather than repeated.

## Deployment dependencies
The actual canonical /meetings/healthz endpoint returned private-staging. The existing account-services foundation explicitly uses synthetic identity inputs; a production authenticated account principal is not yet an accepted producer contract. This patch preserves that boundary and does not provision a parallel identity service.
The pilot is not present in release source fb8e280c7dc06e341b3e81e180441bb2bfef84c1. Deliver it as its existing pilot cohort after PR126; do not delay the current TestFlight candidate or promote SDK pins without owner acceptance.
