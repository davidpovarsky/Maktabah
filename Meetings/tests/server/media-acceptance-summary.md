# Media acceptance — 13 December 2026 (Asia/Hebron)

This is actual generated-media forwarding through the official LiveKit client and server in a private loopback environment. It is not public-network, physical-device, native-app or product-UI acceptance.

## Verified outcomes

| Gate | Result | Actual checks |
| --- | --- | --- |
| 2 participants | PASS | 2 directed video and 2 audio paths; decoded/displayed video, decoded nonzero audio waveform, late join, SDK full reconnect, RoomService removal and room end |
| 5 participants | PASS | 20 directed video and 20 audio paths; the same forwarding and control checks |
| 10 participants — original headless-shell wave | FAIL, retained | All 10 connected and published 20 tracks. All 90 video paths decoded/displayed and all 90 audio paths had received packets and samples. The required simultaneous nonzero waveform check did not pass before the bounded check deadline; 83 of 90 audio paths had nonzero waveform at the final sample. Reconnect/removal acceptance at this size was not reached. |
| 10 participants — coordinated full Chromium comparison | PASS, limited scope | All 90 directed video paths decoded/displayed and all 90 directed audio paths passed the unchanged >0.0001 waveform gate. Late join, full SDK reconnect, real RoomService removal/end and denial of new grants after removal passed. One 5.336-second forwarding sample; no sustained, public-network or physical-device claim. |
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

For the original failed 10-participant wave, the slowest SDK join was 10,223 ms and slowest join-plus-publish call was 20,227 ms. These are real observations, but not a diagnosis of the bottleneck. Ten browser clients and their renderers shared the same host with the server and other project work. The failed-run CPU/RSS metrics were not collected because that instrumentation was on the success path. They are **not available** and have not been reconstructed.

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

The original ten-participant failure remains retained. After the documented investigation and explicit resource handoff, one full Chromium comparison passed the unchanged finite engine gate. This does not establish the cause of the original failure or sustained ten-participant capacity. Public-network, physical-device, weak-network and product/native acceptance remain separate open gates. No larger load, resource increase or automatic repetition was performed.

## Evidence and provenance

- Passing two-person receipt: `media-acceptance-2-1797118609350.json`
- Passing five-person receipt: `media-acceptance-5-1797118632287.json`
- Failed ten-person receipt: `media-acceptance-10-1797118802567.json`
- Compact ten-person analysis: `media-acceptance-10-analysis.json`
- Bounded runner receipt: `media-acceptance-10-runner-1797118801621.json`
- Initial failed two-person receipt: `media-acceptance-2-1797118301927.json`
- Initial incomplete ten-person invocation: `media-acceptance-10-incomplete-first-invocation.json`

The original completed 2/5/10 waves ran against:
- `broker.py` SHA-256 `999b9a09b5f56b21e1f6a89a9eb8eae520ca6df8adac68adc577f1677ecadff5`
- `store.py` SHA-256 `5fbc1e52a0a522093c920c839f2c285b8fbb0f42c9e14a9ca268954d9dd46213`
- Pristine producer broker SHA-256 `0fd5faa7b52791f1f00ec39a3ca5464c43a8b45012fef0b8632ebeb956c98f55`

The later chat-delta correction is separate: `store.py` SHA-256 `cf5f9cf19598f188a19b475453aa083054b50b6eb1c2b8635f87926a8c74d9e7`. Its four targeted tests and the combined 42-test backend regression passed. These receipts do not retrospectively claim media testing of the later source hash.


## Coordinated full Chromium comparison — 13 December, 01:22 UTC

The single authorized comparison used `--browser-channel chromium`, the same media settings and byte-identical `complete()` predicate. Its mesh polling deadline remained 20 seconds, and amplitude had to be strictly above 0.0001 on every directed audio path. The parent released the shared GCP browser workload before execution. Four CPU cores, 14,771,576 KiB available memory at launch, no pre-existing Chrome process and the owned server process identities were checked. No service, binding, firewall, account, charge or original room-capacity guard was changed.

| Measurement | Ten participants, full Chromium |
| --- | ---: |
| Whole runner duration | 38.709 s |
| Maximum SDK join | 1,108 ms |
| Maximum join-to-publish-complete | 3,668 ms |
| Full mesh after last publish | 1,998 ms |
| Forwarding sample duration | 5,336 ms |
| Received bytes during sample | 1,694,212 |
| Decoded video frames during sample | 2,482 |
| Received audio samples during sample | 18,293,760 |
| Full SDK reconnect plus media restoration | 4,812 ms |
| Authorized removal to disconnected observation | 969 ms |
| Room end to remaining disconnected observations | 1,068 ms |
| LiveKit CPU over 37.502 s observation | 9.57 CPU-s; 25.5% of one CPU |
| LiveKit RSS before / after / observed peak | 71,972 / 213,600 / 213,600 KiB |
| Observed browser lifetime CPU lower bound | 118.76 CPU-s |
| Sum of browser-process RSS, observed peak | 4,366,516 KiB |

Browser RSS sums shared pages and is not unique physical memory. The CPU lower bound omits any unobserved tail of an exited process. Forty resource observations were retained; no browser observation failed. Initial full-mesh polls recorded 86 then 90 qualifying audio paths; after reconnect they recorded 82 then 90. The original gate also passed at the end of the forwarding interval. These observations do not prove uninterrupted audio between snapshots. The post-FAIL one-second diagnostic window did not run because the gate passed.

The new receipt reports Chromium 160.0.8195.19, Playwright 1.66.0, LiveKit client 2.25.0 and the existing normal-mode server 1.14.0. The different browser profile, added observer instrumentation, exclusive resource window and later backend source mean this is not a controlled causal proof that Chromium profile alone fixed the old failure.

Cleanup was independently checked: all 37 observed browser processes and the runner were gone, with no observed zombies. The four parent-owned services retained their PID/start identities. The documented `/healthz` returned HTTP 200 with private-staging, recording disabled and canonical issuer still unaccepted. The first cleanup observer mistakenly requested `/health`, received HTTP 401 and stopped; its raw failure is retained. Correcting that observer path did not change authorization or repeat the media run. The RTC server's existing wider private/wildcard bindings were recorded in preflight; no public reachability or network-isolation acceptance is inferred.

Evidence:

- Full run: `media-acceptance-10-1797124976283.json`, SHA-256 `c72e5c4357f30993c8966cbf79be72d70e2c3296256e5bc79bb13d6073385c34`.
- Outer runner: `evidence/media10-full-chromium-run-1797124975663106690.json`, SHA-256 `fb412eb59eae9f030a31824c9d506554b292188b77730b327ac0dde10e92cd8d`.
- Independent cleanup: `evidence/media10-full-chromium-cleanup.json`, SHA-256 `68f5a6d5a93a5d825a512cd802a4492841e78d099d6c9bc1b31cbae6aebdc05d`.
- Initial cleanup observer log: `evidence/media10-cleanup-initial-health-path.log`, SHA-256 `9763c3724573022269788fae84388f226221e83f9993be886601de680a2747cb`.
- Prepared-driver investigation and unchanged-gate proof: `media-acceptance-10-investigation.md`, `evidence/media10-driver-review.diff`, `evidence/media10-driver-review.json`.
- Preflight: `evidence/media10-full-chromium-preflight.json`, SHA-256 `63b21763c10921baf4c8b3497025e03d62a13ffd5743c44650e38d31e8616d83`.

This new wave used `store.py` SHA-256 `2c570dc1d121dfe29149d1477687193fe0e3a47ebd5ddac61a93b0c7852554d2`; broker and pristine producer hashes remained as listed above. Its driver hashes were `c5ea1de8c361981238e811a51b8774a870c985dda1b7a92a38180f6b6d4ef0e8` and `7f672ef56e02f4847470afe1ba65411b4b0727703bd53706daa21b939a5a280a`. The original failed receipt remains byte-identical at SHA-256 `c57e403ea3afbe47d87e417f043f28187f89cddab92f875376088e11ef0e6421`.
