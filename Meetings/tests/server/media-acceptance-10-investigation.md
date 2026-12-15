# Ten-participant media failure investigation

Date: 13 December 2026. Scope: read-only analysis of the retained loopback evidence and a test-driver instrumentation change. **No new browser, room, SFU or media load was started for this investigation.** Static JavaScript syntax validation passed for the two changed driver files.

## Finding

The original ten-person result remains **FAIL**. One explicitly coordinated comparison using full Chromium is justified as an investigation because the original browser profile is now known to differ from the profile used successfully by the product UI, and the original failure did not capture enough observations to distinguish receiver playout gaps, browser resource pressure and observer timing. The evidence does not establish which caused the failure, nor that changing Chromium profile fixes it.

The original receipt is `media-acceptance-10-1797118802567.json`, SHA-256 `c57e403ea3afbe47d87e417f043f28187f89cddab92f875376088e11ef0e6421`. Its final state has:

- Ten connected clients and twenty published tracks.
- Ninety directed video paths with decoded and displayed frames.
- Ninety directed audio paths with received packets and samples.
- Eighty-three audio paths above the required waveform threshold in the final observation, with seven zero-amplitude observations across receivers 0, 2, 4, 5, 6 and 8.
- Maximum recorded join time 10,223 ms and publish-complete time 20,227 ms. The whole attempt finished in 97.061 seconds.
- No measured SFU or browser CPU/RSS on the failure path. The original SFU summary was populated only after all success-path controls.
- No ten-person reconnect or moderation acceptance, because the media gate was not reached. Cleanup ended the owned room.

Received sample counts alone do not establish audible media: the WebRTC statistics definition includes concealed samples in `totalSamplesReceived`. The new diagnostics therefore collect supported concealment, discard and jitter-buffer fields separately; absent fields stay absent rather than becoming invented zero measurements.

## What the old observer measured

Each track's `getRTCStatsReport()` is the installed official LiveKit client's call to that track's `RTCRtpReceiver.getStats()`. A page awaits each track report in sequence. With ten clients there are up to eighteen remote publications per page and ten page evaluations in parallel. The final amplitude of each audio track is then one `AnalyserNode` window of 1,024 frames.

At the configured 48,000 Hz, that window spans approximately 21.33 ms. The specification defines the method as copying the most recent FFT-size time-domain frames. It is not a measurement of audio continuity throughout the whole twenty-second gate. The original driver retained only the last full snapshot and did not identify its tracks by publisher in the evidence.

The generated tones were continuous 300–480 Hz sine waves, with configured gain 0.05. A 21 ms window contains multiple periods, so ordinary sine-wave zero crossings do **not** explain a completely zero window. The observations could reflect intermittent zero playout/render windows or a track that remained silent; the old evidence cannot distinguish them. A longer observation must expose these possibilities, not erase them.

The old `firstAudioMs` value was assigned when a snapshot first detected qualifying audio. In early clients, the first snapshot was delayed by sequential client creation. It must be described as **first qualifying observation**, not first packet arrival, first audible playout or measured end-to-end media latency. The revised receipt explicitly states this limitation.

## Browser-profile evidence and its limit

The web owner saved `../../docs/evidence/ui/media-environment-probe.json`, SHA-256 `751b692552c8fd6f6733a554cc453b99169d554d85a5e7b8260010facad02be5`. Their isolated native `getUserMedia` probe reports full Chromium 160.0.8195.19 with permission denial and granted fake-device capture behaving as expected, while the default headless shell reports `NotSupportedError`. Their subsequent product audio-only acceptance uses that full Chromium profile.

Playwright documents that the default headless shell and the explicit `chromium` channel use different headless implementations. However, **our old media driver used oscillator/canvas media and did not call getUserMedia**. The permission/capture probe therefore does not prove the cause of the seven silent observations, and no duplicate permission or audio-only UI run is needed here.

The comparison command must identify the profile explicitly:

```sh
node tests/server/media-acceptance.mjs --participants 10 --browser-channel chromium
```

This is a prepared command, not an executed action or permission to bypass the parent-owned resource boundary.

## Driver change and acceptance policy

The review diff and static receipt are:

- `evidence/media10-driver-review.diff`
- `evidence/media10-driver-review.json`
- Main driver SHA-256: `c5ea1de8c361981238e811a51b8774a870c985dda1b7a92a38180f6b6d4ef0e8`.
- Browser driver SHA-256: `7f672ef56e02f4847470afe1ba65411b4b0727703bd53706daa21b939a5a280a`.

The main `complete()` predicate was checked against the original source and is byte-identical. All clients must still be connected, each must publish two tracks, every directed video path must decode and display frames, and every directed audio path must have packets plus amplitude strictly above **0.0001**. No client errors are permitted. The original twenty-second mesh polling deadline and five-second forwarding interval are unchanged. Resource capture introduces diagnostic overhead that will be measured in collection times.

The new one-second waveform window runs **only after a failed gate**. It samples all current receiver audio analysers in one page at a requested 25 ms cadence, records actual observer gaps and context times, and is capped at eighty observations. The enclosing collection has a five-second deadline. It records track/publisher mapping, every sampled amplitude, context state, track state, and per-track nonzero counts. Its results cannot change FAIL to PASS. A track having one nonzero peak somewhere in the window is not proof of continuous audio.

The ordinary gate still retains its instantaneous amplitude reading. Each poll now records aggregate qualifying-path counts, which paths were zero, context state, and snapshot collection duration. Full snapshots include supported WebRTC concealment/jitter observations and the track's ready/muted/enabled state.

Resource observations run only during this explicitly invoked finite test, at a requested one-second cadence. They read the parent-owned LiveKit PID after checking its recorded process start token, plus process IDs returned by this browser instance's CDP process list. They capture both success and failure before owned-room/browser cleanup. No unrelated process arguments or credentials are read or recorded. CPU is reported as measured process ticks; browser lifetime CPU is a lower bound for observed process lifetimes, and browser RSS is a sum that may double-count shared pages. Failed or unavailable observations are identified, not interpreted as zero usage. The evidence file is periodically checkpointed in case the outer finite process wrapper must terminate a stalled run.

## Preconditions for the one comparison

The parent must provide the explicit resource boundary after the existing frontend/hover work has closed its contexts. The parent retains ownership of the SFU, TLS relay and broker. Use the currently authorized private fixture stack and preserve the original owner-ticket invitation authority, original capacity guard, media settings and bounded outer deadline. Do not increase participant count, resources or cost.

The comparison will create a separate receipt with exact driver/backend hashes and browser version. Keep the original failure and this investigation. If it fails, the new observations guide a concrete next decision; do not automatically repeat ten participants or extend thresholds/deadlines. If it passes, report the original fail and the new limited synthetic-loopback pass together, with the changed browser profile and short-duration scope. Neither result establishes physical-device, public-network, native-application or production capacity acceptance.

## Primary references

- [Playwright browser modes](https://playwright.dev/docs/browsers#chromium-new-headless-mode).
- [Web Audio time-domain analyser semantics](https://www.w3.org/TR/webaudio/#dom-analysernode-getfloattimedomaindata). Retrieved edition was the Web Audio API 1.1 Working Draft; only the stated analyser semantics are used here.
- [WebRTC received/concealed sample definitions](https://www.w3.org/TR/webrtc-stats/#dom-rtcinboundrtpstreamstats-concealedsamples). Retrieved edition was the 10 December 2026 Candidate Recommendation Draft.
- Installed official source checked locally: `node_modules/livekit-client/src/room/track/RemoteTrack.ts`, `getRTCStatsReport()`; `node_modules/.pnpm/playwright-core@1.66.0/node_modules/playwright-core/types/protocol.d.ts`, `SystemInfo.ProcessInfo` and `getProcessInfoReturnValue`.
