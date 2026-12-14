# Firefox RTC diagnostics — Orly V4

## Executed

The original Firefox 162.0 browser established a real local WebRTC data channel between two RTCPeerConnections using default Firefox preferences and no external ICE servers. The literal fixture was delivered, both peers reached connected state, and there were zero candidate-add failures. See `peer-result.json` for selected-pair metadata and browser/process cleanup evidence.

This successful finite peer test does **not** prove the Meetings/LiveKit room join gate. It isolates the browser's basic local WebRTC path without spending a room reservation, invoking the canonical broker, opening media devices, or changing the original room cap.

The metadata collector records only bounded enum/count/statistics data, including candidate type, protocol and address class. It does not persist SDP, complete candidate strings, addresses, tokens, URLs or identifiers. Its two targeted Node tests cover this output boundary and failed peer sampling. Both passed; see `metadata-tests.txt`.

## Reproduction

From Meetings, use Node 24 and the existing exact Playwright 1.66.0 dependency harness:

```sh
node --test tests/e2e/rtc-stats-metadata.test.mjs
MEETINGS_PLAYWRIGHT_PACKAGE=/absolute/owned/harness/package.json PLAYWRIGHT_BROWSERS_PATH=/absolute/browser-cache node tests/e2e/firefox-peer-diagnostics.mjs /absolute/owned/evidence/peer-result.json
```

Read the driver for its required output/working directory. Use a fresh owned output directory and finite execution bound. The recorded result is the completed run, not a promise of continued activity.

## Remaining diagnosis

The earlier original LiveKit room tests failed during Firefox ICE/connection establishment. This direct peer result narrows that observation but does not identify the LiveKit failure cause. A full room run must preserve the original canonical database, 16-room/86400-second admission cap, exact build/source binding and cleanup; no issuer/cap/reset substitute is authorized.
