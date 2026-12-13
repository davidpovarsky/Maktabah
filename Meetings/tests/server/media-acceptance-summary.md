# Media acceptance — 13 December 2026 (Asia/Hebron)

This is actual generated-media forwarding through the official LiveKit client and server in a private loopback environment. It is not public-network, physical-device, native-app or product-UI acceptance.

## Verified outcomes

| Gate | Result | Actual checks |
| --- | --- | --- |
| 2 participants | PASS | 2 directed video and 2 audio paths; decoded/displayed video, decoded nonzero audio waveform, late join, SDK full reconnect, RoomService removal and room end |
| 5 participants | PASS | 20 directed video and 20 audio paths; the same forwarding and control checks |
| 10 participants | FAIL | All 10 connected and published 20 tracks. All 90 video paths decoded/displayed and all 90 audio paths had received packets and samples. The required simultaneous nonzero waveform check did not pass before the bounded check deadline; 83 of 90 audio paths had nonzero waveform at the final sample. Reconnect/removal acceptance at this size was not reached. |
| Original failed 2-person attempt | FAIL, retained | Muted-element audio-energy measurement was unsuitable; real DeleteRoom also exposed an incorrect server-held API grant. Both were corrected before the passing 2/5 runs. |
| Initial 10-person wrapper attempt | INCOMPLETE, retained | Short remote wrapper expired without a completed receipt. No result was inferred. |

The failed 10-person run finished in 97.061 seconds, within its 180-second process-group deadline. Cleanup ended its room through the real broker/RoomService path. No higher load or automatic repeated 10-person run was performed.

## Measured forwarding and controls

| Measurement | 2 participants | 5 participants |
| --- | ---: | ---: |
| Full mesh verified after final publish | 671 ms | 997 ms |
| Forwarding sample duration | 5,011 ms | 5,036 ms |
| Received bytes during sample | 41,662 | 416,632 |
| Decoded video frames during sample | 51 | 504 |
| Received audio samples during sample | 483,360 | 4,849,920 |
| Full SDK reconnect plus media restoration | 2,350 ms | 2,545 ms |
| Authorized removal to disconnected observation | 390 ms | 648 ms |
| Authorized room end to all remaining disconnected | 200 ms | 554 ms |
| LiveKit process average, percent of one CPU across wave | 6.6% | 14.2% |
| LiveKit process RSS before / after | 82,660 / 99,880 KiB | 100,032 / 132,848 KiB |

For 10 participants, the slowest SDK join was 10,223 ms and slowest join-plus-publish call was 20,227 ms. These are real observations, but not a diagnosis of the bottleneck. Ten browser clients and their renderers shared the same host with the server and other project work. The failed-run CPU/RSS metrics were not collected because that instrumentation was on the success path. They are **not available** and have not been reconstructed.

The receipt's `firstAudioMs` is the first analyser-poll observation, not an exact first-audio-arrival timestamp. Early clients were not continuously polled during sequential joins. Do not use that field as an audio latency SLO. Video observations are frame callbacks but include any time spent waiting for a remote publisher.

## Test conditions and practical limits

- Official LiveKit server 1.14.0 in normal mode, without `--dev`.
- Installed official `livekit-client` 2.25.0; Playwright 1.66.0; Chromium 160.0.8195.19.
- Loopback signaling through an ephemeral local TLS relay. Only these isolated browser contexts ignore the test self-signed certificate.
- Explicit generated 160×90 video at 5 fps, VP8, 80 kbit/s encoding cap, simulcast off. Oscillator audio, 48 kHz, 16 kbit/s encoding cap. No physical camera/microphone was opened.
- Admission went through the original producer's protected owner-ticket CLI and single-use invitation exchange. Waiting guests received no RTC token. Tickets remained mode 0600 and were deleted after exchange; no credentials are in the receipts.
- Full reconnect was triggered by the official SDK's internal `full-reconnect` testing hook; actual reconnection and decoded forwarding were observed. This is not a weak-network or mobile-radio test.
- Remove/end called real LiveKit RoomService through the broker. No stub moderation adapter was used in these media waves.
- CPU/RSS observations cover the shared owned LiveKit process and may include concurrent project test traffic. They are not an exclusive per-room capacity claim.

## Corrections and remaining gates

The original wrapper incorrectly used `roomAdmin` for `DeleteRoom`. The [official RoomService contract](https://docs.livekit.io/reference/other/roomservice-api/) requires `roomCreate` for delete and room-scoped `roomAdmin` for participant removal. The corrected service grants remain server-only, expire after 30 seconds, and never change participant join-token privileges. A focused grant/signature/expiry test passes.

The [official token documentation](https://docs.livekit.io/frontends/reference/tokens-grants/) states that self-hosted removal does not invalidate already-issued participant JWTs. The tests prove current RTC disconnection and rejection of new broker token issuance after removal. Immediate durable revocation of cached RTC JWTs is **not accepted**. No production rollout should claim it.

The ten-participant waveform and latency findings remain an open acceptance gate. A future run needs a concrete, reviewed diagnosis or instrumentation correction and independent resource capture; increasing resources, costs or load was not authorized by these results.

## Evidence and provenance

- Passing two-person receipt: `media-acceptance-2-1797118609350.json`
- Passing five-person receipt: `media-acceptance-5-1797118632287.json`
- Failed ten-person receipt: `media-acceptance-10-1797118802567.json`
- Compact ten-person analysis: `media-acceptance-10-analysis.json`
- Bounded runner receipt: `media-acceptance-10-runner-1797118801621.json`
- Initial failed two-person receipt: `media-acceptance-2-1797118301927.json`
- Initial incomplete ten-person invocation: `media-acceptance-10-incomplete-first-invocation.json`

All completed 2/5/10 waves ran against:
- `broker.py` SHA-256 `999b9a09b5f56b21e1f6a89a9eb8eae520ca6df8adac68adc577f1677ecadff5`
- `store.py` SHA-256 `5fbc1e52a0a522093c920c839f2c285b8fbb0f42c9e14a9ca268954d9dd46213`
- Pristine producer broker SHA-256 `0fd5faa7b52791f1f00ec39a3ca5464c43a8b45012fef0b8632ebeb956c98f55`

The later chat-delta correction is separate: `store.py` SHA-256 `cf5f9cf19598f188a19b475453aa083054b50b6eb1c2b8635f87926a8c74d9e7`. Its four targeted tests and the combined 42-test backend regression passed. These receipts do not retrospectively claim media testing of the later source hash.
