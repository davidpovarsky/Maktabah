# Firefox engine attempt — preserved failure and bounded diagnosis

## Observed result

The authorized Firefox 162.0 run used driver `6ef714f9a2eb6da3c73847a08ee83bb042a8d06693f39126cebb167d7542b63b` against unchanged build358653 (`MjVIBoNvwi3t5QJLTngEJ`). All 38 recorded product input hashes and the captured compiled page remained unchanged.

The host redeemed its invitation successfully, but the UI did not reach Connected within the existing 20-second assertion. The screenshot actually shows Connection interrupted with the generic safe message. The guest context was never created. The one join/RTC gate failed; the original five study gates and the additional chat/source-card gate were not run. This is not a Firefox functional PASS and does not establish physical Firefox, Safari or hardware behavior.

The host recorded zero getUserMedia requests. The missing guest measurement is explicitly null/unknown, not zero. No unhandled page error was recorded. The runner completed with exit1 in about89seconds, before its180second limit, and observed no remaining owned descendant process.

## Cleanup

The created host context reported closeResolved=true and pagesClosed=true. browser.close resolved and browser.isConnected became false. The overall browserCleanup.verified flag remains false because the planned second context was never created; raw results are unchanged.

Canonical end returned503. The raw driver did not retain its error code. Canonical room cleanup is therefore not accepted. The integration owner is independently checking the stack and this failed end response through the normal authorized management path. No session credential was persisted by this driver, and no capacity, issuer, source, TLS or service setting was altered.

## Proven observer limitation

The new test observer counts only WebSocket URLs with pathname `/rtc`. The installed livekit-client2.25 source (`src/api/utils.ts:createRtcUrl`) defaults to `/rtc/v1`, while retaining `/rtc` as a fallback. Consequently the recorded zero signalConnections/openSignals cannot establish that zero signalling sockets were created. This is a proven harness measurement omission, not a proven cause of the interrupted UI connection.

The installed SDK's Firefox branch is deferred: `RTCEngine.join` excludes Firefox from offer-with-join, obtains the signal join response, and then configures its peer connection. A final snapshot of one closed peer connection does not identify its original construction/closure cause. The test did not preserve console errors, socket events for `/rtc/v1`, constructor call stacks or ICE transitions, so those cannot be reconstructed from the existing report.

The observer uses Proxy construct traps without get/prototype traps and forwards Reflect.construct with newTarget; static/property forwarding appears preserved in source review. That alone is not a runtime proof that the instrumentation is behavior-neutral in this engine. No unsupported-browser, TLS, ICE or constructor-wrapper cause is asserted here.

## Evidence freeze

- Original result.json SHA256: `a6212c7a86abc3c7762bf9ff67409217e667d70a2654e5c7b66a063c6985e8d9`.
- Actual failure-1-host.png SHA256: `5508b6000551132e5682b4829838a74ce1a9270096ae29bcf4c876a42e9afeaa`.
- The unmodified attempted driver, its output and the runner result are copied alongside this note for review.

No retry or WebKit launch occurred. Product and harness changes are pending explicit owner coordination; the initial raw FAIL remains preserved.
