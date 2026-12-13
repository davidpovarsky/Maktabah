# Engine room acceptance — 13 December 2026

## Acceptance outcome

**Room acceptance across all supported browser engines is incomplete.** The existing Chromium study-sync evidence is retained and reused. The two Firefox attempts failed to establish a connected room. WebKit established two real RTC connections and passed source/tab presentation, pointer display, and quiet sequence/echo checks, but two scroll gates failed. The chat/source-card gate was not reached.

A subsequent, separately authorized DOM-only WebKit isolation reproduced interruption of native wheel scrolling when the current scroll position was written back by a local echo effect. This is a measured mechanism in a small DOM model, not a repaired-app acceptance result. The product and driver sources used for the room attempts were not changed during those attempts.

## Exact scope and counting

| Engine / attempt | Executed result | Gates not executed | Scope |
|---|---|---|---|
| Chromium 160.0.8195.19, original driver 3318d975 | Existing 5/5 study-sync PASS, reused | New engine-driver RTC and chat gates were not part of this earlier five-gate run | No Chromium rerun in this wave |
| Firefox 162.0, driver 6ef714f9 | One join gate FAIL | Five study-sync gates and chat/source-card gate | Original attempt, no loopback preference override |
| Firefox 162.0, driver edefd645 | One join gate FAIL | Five study-sync gates and chat/source-card gate | Explicit temporary-profile loopback fixture override |
| WebKit 27.2, driver edefd645 | Six gates executed: 4 PASS, 2 FAIL | Chat/source-card gate | One room, two contexts, no browser profile preference override |
| WebKit DOM isolation | Four observations completed; mechanism supported | No application, React, room, RTC, chat or content-sharing acceptance claimed | No broker/API/RTC/media use; no room or capacity consumption |

These are overlapping acceptance scenarios, not additive independent feature counts. In particular, the Chromium five-gate result was reused and must not be counted as a fresh five-test execution. DOM observations must not be added to application PASS counts. The earlier 108-layout baseline is not being relabeled as 108/108 PASS by this report.

The room attempts used the same two explicitly selected, unchanged source files:

- LiveKit Meet LICENSE: 11,358 bytes, SHA-256 cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30.
- LiveKit Client LICENSE: 10,142 bytes, SHA-256 09e8a9bcec8067104652c168685ab0931e7868f9c8284b66f5ae6edae5f1130b.

Both were identified as Apache-2.0 content. No sample books or fabricated source content were used.

## Source, build and backend binding

All application room attempts refer to the frozen product source from commit **46df31dbb738a7fd2bafabb385d1a755e51ba41b** and build **358653**, BUILD_ID **MjVIBoNvwi3t5QJLTngEJ**. Later repository heads contained evidence/packaging work; HEAD was explicitly not treated as the product build binding.

- Build source receipt: [build-source.json](../build/final358653/build-source.json), SHA-256 a5ff29154f6c52430a16871d6b0960730d0535799ed5f55328417e23d472aa7f.
- Artifact receipt: [build-artifact.json](../build/final358653/build-artifact.json), SHA-256 9c8dce0895e692c7f077e92844bb06776ac6365d87d812091c58819652f9196a.
- Served compiled page: 897,265 bytes; SHA-256 7f8d6dc4ac55606479e401a8a9f8d0a6a3388e64f30a8e9573a2f99679fd3063.
- Each new engine run verified all 38 product input hashes against the build receipt and verified the compiled page against the captured standalone inventory before execution. The ending source/build checks remained true.
- Original Chromium driver SHA-256: 3318d975d1720e6e921c4383ebc68c491405a88f2793d63be4bb59eb1d1db047.
- Original engine driver SHA-256: 6ef714f9a2eb6da3c73847a08ee83bb042a8d06693f39126cebb167d7542b63b.
- Reviewed corrected engine driver SHA-256: edefd645f43ce2d2f20cef78ee791bac4cdbd014f44d18aabb7d9441923e1395.
- The five original study gate bodies and their thresholds stayed byte-for-byte unchanged through the reviewed engine-driver revision.

For the second Firefox attempt and the WebKit attempt, the bounded runner also linked the loaded broker to [broker-restart.json](../backend/end-before-rtc-1797131536557811862/broker-restart.json), SHA-256 4dde32067eed37cf5e4d0f9f1113b86db7d05edb905de431d4cc414bf5554334. That receipt identifies broker PID 395441, process start 2088234, and source:

- server/broker.py: 536c76b92d8bf9d8d367ab9cb95f11fce7fbb048c2e8c5429f7766245c4b17fd.
- server/store.py: a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e.

Both source hashes remained unchanged during those runs, and the loaded broker identity remained unchanged. This loaded-broker binding must not be retroactively assigned to the first Firefox attempt, whose driver did not capture it.

## Firefox findings and limits

### Original 6ef714f9 attempt

The host redeemed a valid invitation but did not reach the unchanged visible Connected assertion. One peer connection was later observed closed. The original WebSocket observer counted only the /rtc path, although the installed LiveKit SDK uses /rtc/v1 by default. Consequently, the original zero-WebSocket count is a measurement defect and is not evidence that TLS or signaling failed.

The ordinary end request returned 503. That raw result remains intact. No claim is made that the later Moderator change proves the cause of this original 503.

### Corrected edefd645 attempt with temporary Firefox loopback setting

The explicit command-line option supplied media.peerconnection.ice.loopback=true through Playwright's temporary Firefox profile. The receipt records the option and explicitly disclaims default-browser acceptance. No global preference, service configuration, SFU policy, TLS rule, permission policy or capacity limit was changed.

The corrected observer recorded:

- One /rtc/v1 WebSocket opening.
- A local offer followed by stable signaling, consistent with the remote answer being applied.
- Completed candidate gathering, then ICE changing from new to failed about five seconds later.
- mDNS host-candidate metadata and server-reflexive candidate metadata.
- A browser console error categorized as ICE failure.
- Preserved peer-connection and WebSocket constructor prototypes/static capabilities.

The host still did not reach Connected within the original 20 second assertion. The guest was never created. The raw result remains FAIL; no second retry followed this attempt.

These observations locate this attempt's failure at ICE establishment. They do not establish that mDNS, a browser preference, the observer, TLS, or application code caused it. Candidate text, complete addresses, SDP, WebSocket frames, raw console content, tokens and query strings were not recorded.

### Mozilla and installed-binary evidence

The [Mozilla source review](study-sync-firefox-1797130261574/mozilla-loopback-162.json), SHA-256 18736a42f27e9ce3d236f93be51279debcd8ee21e44e20fc8e9f4dc17645e824, pins the official Mozilla main snapshot to commit a032356c115b51a4e98c62fa6dbb313abd4700f5. It traces the preference into MediaTransportHandler configuration, then into the ICE allow-loopback flag and local-address/STUN filtering.

Independently, the exact installed Firefox 162.0 build 20261208141603 contained a false default in omni.ja / greprefs.js. The archive hash is 8b9baff5725dfed9c13b1795aaf5266929dd027f26a025155ece7f6abbda55ee; the member hash is 90f900c327b02f9bafd0a102ad598bdc099bf50fd13408006a9b26c85949d7ea. The official comment describes the preference as testing-only.

A separate [Playwright preference-layer review](study-sync-firefox-1797130261574/playwright-preference-review.json), SHA-256 7cd378fa20771c6f1f4e00fdb95f10919a81e66e3ebf93174d44f02ba099086b, found no explicit override of this preference in the inspected installed launch/configuration layers. This was source inspection, not a runtime query of effective preference state.

Official pinned source files:

- [all.js](https://raw.githubusercontent.com/mozilla-firefox/firefox/a032356c115b51a4e98c62fa6dbb313abd4700f5/modules/libpref/init/all.js) — SHA-256 2a741303f85bbafcc927a3202c8513a1fc44bcf5cf4083ecd72b8fd2b876ab23
- [MediaTransportHandler.cpp](https://raw.githubusercontent.com/mozilla-firefox/firefox/a032356c115b51a4e98c62fa6dbb313abd4700f5/dom/media/webrtc/jsapi/MediaTransportHandler.cpp) — SHA-256 2b886c57ba792d11cae174f6cfd49985757d67c24ee57ef1e445fd59e2438704
- [nricectx.cpp](https://raw.githubusercontent.com/mozilla-firefox/firefox/a032356c115b51a4e98c62fa6dbb313abd4700f5/dom/media/webrtc/transport/nricectx.cpp) — SHA-256 e827218758ba7099cb295bc8a0d47d8ef2e032707c34a5e167682d62e9069b15
- [ice_ctx.cpp](https://raw.githubusercontent.com/mozilla-firefox/firefox/a032356c115b51a4e98c62fa6dbb313abd4700f5/dom/media/webrtc/transport/third_party/nICEr/src/ice/ice_ctx.cpp) — SHA-256 d633a977e7cf451abfa340d1f051c5afa579f31d6db741ed95b369b4366caa04
- [ice_candidate.cpp](https://raw.githubusercontent.com/mozilla-firefox/firefox/a032356c115b51a4e98c62fa6dbb313abd4700f5/dom/media/webrtc/transport/third_party/nICEr/src/ice/ice_candidate.cpp) — SHA-256 6d98104b7bcb9d68dad41a981af80acc632422562f59c5b9505d4424ea4277ac

## WebKit findings

The following observations belong to the single WebKit 27.2 attempt, not physical Safari:

| Gate | Result | Exact observation |
|---|---|---|
| Authorized two-client RTC join, devices off | PASS | Both peer connections connected, both /rtc/v1 signals open, two admitted members, zero getUserMedia calls |
| Selected sources and explicitly presented tabs | PASS | Both complete file texts/hashes verified; private tab navigation added no study POST; explicit Present switched the follower's active source |
| Presenter scroll / no receiver echo | FAIL | One 800 wheel input moved the presenter 35 px; the original movement assertion requires more than 100 px |
| Shared study pointer | PASS | Canonical and painted positions matched; pointer was in the follower viewport |
| Opt-out, private scroll and return | FAIL | Independent guest 550 wheel input moved 25 px; the unchanged movement assertion failed before the return-to-presenter portion |
| Quiet polling / sequence runaway | PASS | Three quiet samples spanning nominal 7.8 seconds held sequence 6; six unique host events, monotonically 1–6, all 200; zero receiver study POSTs |
| Chat round-trip / source card | NOT EXECUTED | Guard intentionally skipped it after earlier study failures |

At the presenter-scroll failure, the host and follower DOMs both showed 35 px and the canonical fraction matched that location. This proves that this small observed position propagated; it does not pass the complete unchanged scroll gate. At the independent-scroll failure, the guest moved from 35 px to 60 px while the canonical shared position stayed 35 px. The remainder of the opt-out/return gate was not executed.

The [shared-pointer screenshot](study-sync-webkit-1797131904292/03-shared-study-pointer.png), SHA-256 f5ef4fe5eb17d897e8c8901c22806c1c660d1be573d5892b271bab39a395b7a7, was visually read. It shows the selected actual source, the shared pointer, two camera-off participants and Connected state. It also shows a separate visual concern: the line-height and chat-audience select controls have dark backgrounds and very dark text in the light theme. This is a real screenshot finding pending computed-style/contrast measurement; it is not yet a measured contrast PASS or a quantified contrast failure. No CSS was changed in response during this wave.

## DOM-only scroll mechanism isolation

Source inspection found this path in the frozen application:

1. SourceReader's scroll handler emits onAnchor with the current fraction.
2. MeetingsApp changeAnchor immediately stores that anchor as the local visible anchor.
3. SourceReader's scroll effect writes scrollTop back for the resulting fraction, including locally produced anchors.
4. The scroll handler also uses a leading 350 ms throttle with no trailing flush.

The installed Playwright WebKit wheel implementation forwards the specified delta directly; no scaling factor was found in that input adapter. Root therefore authorized one separate DOM-only control experiment, with no broker, room, RTC, media, React or actual app invocation.

| Input | Native control, settled displacement | Local echo setter, settled displacement |
|---|---:|---:|
| 800 | 800 px | 38 px |
| 550 | 550 px | 34 px |

Each case had 20 samples at 100 ms intervals, and all of the last five samples were stable within 1 px. The echo case used the same fraction calculation, queued scrollTop assignment, 350 ms leading limit and 200 ms remote-suppression pattern. The entire bounded run completed in approximately 11.3 seconds within the 45 second limit, with zero document network requests and verified context/browser cleanup.

This supports the proposed interruption mechanism and rules out the explanation that the model merely sampled an early animation frame. It is still a DOM model: it does not replace an actual rebuilt-app regression or assert that every line of React scheduling is reproduced.

The model bound these frozen source hashes before/after:

- SourceReader.tsx: 7bbdf19a97da55ba0fcbe45f9b15f6cb346c080fb5cc3ef522179e796b7cdc1e.
- MeetingsApp.tsx: 529638eff62d550a7c3986f538ccc94f21c2945cc909c7e897cb260a48c2a00a.
- globals.css: 0e32614140f463e626fd4ec5cfaa150194b3b7718215eb7ea790ab6cddac6ad7.

The DOM driver hash is 9c97ee4d9b3446270b7e87d7f20ff6731af6c1993fe54940af343e252c6306e3. A future fix must preserve local wheel movement and deliver its final position through a bounded trailing update; simply allowing the wheel animation to continue would still leave a leading-only canonical position stale. The existing movement, max-three-publisher-POST and zero-receiver-echo criteria remain unchanged.

## Cleanup, capacity and interpretation

| Attempt | Canonical room end | Actual created browser resources | Full two-context cleanup gate |
|---|---|---|---|
| Original Firefox 6ef714f9 |503; canonical end not accepted in that raw result | The created context closed; browser disconnected; bounded runner reported no owned descendants | False: only one of two expected contexts was created |
| Firefox edefd645 |200 and ended=true | One actual context closed; browser disconnected; runner 397173 and driver 397174 absent on separate readback; no descendants | False remains unchanged in raw FAIL because the guest was never created |
| WebKit edefd645 |200 and ended=true | Both contexts closed; browser disconnected; runner 398776 and driver 398777 absent; no descendants | True |
| DOM isolation |No room | One context closed; browser disconnected; runner 400751 and driver 400752 absent; no descendants | Not a room/two-client gate |

The distinction between actual-resource cleanup and the full test gate is intentional. Cleanup of resources that existed does not turn an incomplete two-client scenario into PASS.

Original Firefox's absent guest device measurement remains unknown, never zero. Firefox edefd645 has zero host device requests and an unknown absent-guest measurement. WebKit completed both device measurements at zero.

The unchanged cap was 16 reservations per 86,400 seconds. Readbacks observed 13 used after Firefox edefd645 and 14 used after WebKit, leaving 2 at that observation. The DOM isolation created no reservation. Root reserved those two eventual rooms for the actual rebuilt WebKit check and the Chromium five-gate regression. No cap reset, cap increase, authority reset or automatic retry occurred.

## Evidence index

| Evidence | Raw file | SHA-256 |
|---|---|---|
| chromium | [study-sync-ui-1797129062529/result.json](study-sync-ui-1797129062529/result.json) | e1e49964c7f821716e858c4afc392a7c3e0fe689e1a349aaa42f7997fffa6d18 |
| firefox original | [study-sync-firefox-1797130261574/result.json](study-sync-firefox-1797130261574/result.json) | a6212c7a86abc3c7762bf9ff67409217e667d70a2654e5c7b66a063c6985e8d9 |
| firefox fixture | [study-sync-firefox-1797131719058/result.json](study-sync-firefox-1797131719058/result.json) | 5228f39ac630703a0077b1d7b8d9883d4a97d8138338413a6c9037fd15557786 |
| webkit | [study-sync-webkit-1797131904292/result.json](study-sync-webkit-1797131904292/result.json) | 56bbbfed550f47585d637d99e4703802071ed6e4bea61be9a91abbfef8c92d03 |
| dom | [webkit-wheel-dom-1797132162542/result.json](webkit-wheel-dom-1797132162542/result.json) | 7d36fa5d71f219388ef6ab0ced3fddc44ec47af0a77d63874d2d30d51e0007dc |

Each new attempt directory also contains its exact attempted driver, bounded runner, stdout log, runner start/result receipts and screenshots when applicable. The Firefox edefd645, WebKit and DOM directories contain separate cleanup-readback receipts. Earlier raw FAIL files were preserved rather than replaced.

## Remaining acceptance work

- Firefox room establishment remains unresolved; no successful Firefox room claim is supported by these attempts.
- The WebKit scrolling/opt-out gates require a scoped product correction and actual-app regression; chat/source-card remains unexecuted in this engine run.
- The light-theme select-control screenshot concern needs a measured, scoped check.
- No physical Safari, iPhone, iPad, Android, branded Edge, hardware media, assistive-technology or public-internet acceptance is provided by this report.
- No deployment, TestFlight, native-app release, production configuration or upstream edit was performed in this engine-acceptance wave.

This report is a snapshot of the frozen failed attempts and mechanism isolation. Later correction evidence should be additive and must preserve these raw outcomes.


---

## Addendum — actual application acceptance on final build 410485

**The seven room/study/chat gates now pass on WebKit 27.2 and Chromium 160.0.8195.19.** Each engine ran once in one fresh authorized room with two browser contexts and both media devices off. This closes the measured WebKit scroll/opt-out failures for the new artifact and adds the previously unexecuted chat/source-card check. Firefox room establishment remains unresolved; no further Firefox run was performed.

The earlier snapshot above is preserved byte-for-byte as the first 17,686 bytes of this file, SHA-256 9bc47ac244141e3e2551c01d47936899fae46ca9cbcff98b582434758e1c7983. All earlier raw FAIL receipts and screenshots were read back and retained unchanged.

### New build and approved driver

- Product source commit: **a789ec61873b3dd610510779d64c23de2fc6526f**.
- Build invocation: **410485**; BUILD_ID **1FesgjSldpo35fyoQir3y**.
- Build source receipt: [final410485/build-source.json](../build/final410485/build-source.json), SHA-256 9604ddd8f1afe128130112213354936f9967a2a6a8ab3f3188360213424a6851.
- Artifact receipt: [final410485/build-artifact.json](../build/final410485/build-artifact.json), SHA-256 4e59b040e45b75d40e2c485ffd93a1e234fe311806314ad100b7b6458e3b0b72.
- Served compiled page: SHA-256 836d9aca7c873120ff5ea198da1eadf954cd0499a497806dfda42fc8c1cbccf1.
- Loaded web receipt: [loaded-web.json](../build/final410485/loaded-web.json), SHA-256 5b0012b8678163b25f23be2077cf8780be10c9510c1466b221bb6a24b4ac47d7; web PID 412298/start 2271237.
- Exact explicit binding: [scroll-final-binding.json](../build/final410485/scroll-final-binding.json), SHA-256 b9d5ba5152c188a804a338389065d906e8e80ed70c6850de852bb1fa557d29a6.
- Approved driver: tests/e2e/study-sync-scroll-final.mjs, SHA-256 1ed432675114685d415161c4032990bff44f941006e0e8a8e465c6718587a9af.

Independent readback verified 39 product input hashes and 20 dependency metadata hashes/versions, before/after equality, the new navigation module, the PDF worker, captured artifact and loaded process identities. The navigation module is packages/communication-web/studyNavigation.ts, SHA-256 9486bd93172ad7f0879eedd3e8c3b6177366ecaa1dd1ba8f8cd66ecb7e22b5f5.

The same loaded broker PID 395441/start 2088234 and source 536c76b92d8bf9d8d367ab9cb95f11fce7fbb048c2e8c5429f7766245c4b17fd were retained. Store source remained a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e. Both runs verified source/build/backend unchanged at completion and loaded web/broker identities unchanged.

### Test changes were stricter settling helpers, not relaxed acceptance

All seven test bodies and their control flow remained byte-for-byte identical to the reviewed edefd645 parent driver. The derivative allows only WebKit or Chromium and requires an explicit new-build binding; it refuses the pre-fix build.

The wheel helper still requires more than 100 px movement within the original five-second bound. It additionally requires a plateau within 0.5 px for at least 500 ms, within a second five-second bound, and checks that the final displacement still exceeds 100 px. The stable interval starts after the first position measurement.

The canonical-scroll helper retains the positive-fraction condition and now waits for a canonical position within 2 px of the host's settled position, within the original ten seconds. This prevents accepting the first animation frame as the final state. Other criteria, including 1–3 host study POSTs for the tested wheel gesture, at most 2 px source-position mismatch and zero receiver echo, were unchanged. Input remained native mouse.wheel; the driver did not assign the desired scroll position.

The new code and binding were independently reviewed before execution. Chromium used the full Chromium channel and the same isolated local-certificate launch setting as the original 3318 driver. WebKit used no added browser preference. Both contexts retained the established private-fixture certificate handling; no global setting, production TLS rule or SFU policy changed.

### Seven final gates

| Gate | WebKit 27.2 | Chromium 160.0.8195.19 |
|---|---|---|
| Authorized two-client RTC join, devices off | PASS | PASS |
| Exact selected source files and explicit presentation of source tabs | PASS | PASS |
| Presenter scroll applied without receiver echo | PASS | PASS |
| Canonical shared pointer displayed at the follower | PASS | PASS |
| Independent scrolling preserved, then return to the shared source and place | PASS | PASS |
| Quiet polling preserves sequence and adds no duplicate/echo events | PASS | PASS |
| Public chat round-trip, linked reply and source card opened through UI | PASS | PASS |

These are seven scenarios exercised in each of two engines, not 14 different product features. The earlier Chromium five-gate evidence remains a separate historical run and is not counted again as fresh execution here.

### Measured scroll, state and chat observations

| Observation | WebKit | Chromium |
|---|---:|---:|
| Host position after 800 wheel input | 800 px | 800 px |
| Following reader position | 800 px | 800 px |
| Observed settled window | 540 ms | 526 ms |
| Host study POSTs for that gesture | 2 | 1 |
| Independent guest position preserved | 1350 px | 1350 px |
| Position after return to the shared source | 1200 px | 1200 px |
| Unique monotonic study events across scenario | 12 | 9 |
| Receiver echo POSTs | 0 | 0 |
| Canonical sequence during three quiet samples | 12 unchanged | 9 unchanged |
| Durable chat messages after linked reply | 2 | 2 |
| Media-device requests | 0 | 0 |
| Page errors | 0 | 0 |

Both quiet observations used the original nominal 7.8 second window. All recorded study POSTs returned 200. The sent message and its linked reply each returned 200, were present once in canonical history, and the exact shared source hash opened through the source-card UI. Opening the card added no study POST.

The source files were the same unchanged Apache license files used in the original evidence. The test did not substitute fabricated content or modify the file bytes.

### Actual light-theme visual readback

The final room screenshots were opened and visually read:

- [WebKit chat and source card](study-sync-scroll-final-webkit-1797133549988/06-chat-source-card.png), SHA-256 ae031bea1b52c79c0b66f271c7f826bd6895c589b9c6b43041ec407f2c4458a3.
- [Chromium chat and source card](study-sync-scroll-final-chromium-1797133678964/06-chat-source-card.png), SHA-256 42e3682a8045d08c5fdb9f1695ee02863f87056b582e9fd94469a9f3917a7276.

The light-theme audience and line-height select text is visibly readable on light backgrounds in the actual new rooms. The earlier dark-on-dark screenshot concern is therefore no longer present in these inspected states. This visual readback does not invent a new numerical contrast measurement or imply that all themes, controls and devices were rerun.

### Cleanup and unchanged room limit

WebKit completed within its 180 second bound, without timeout. Its two contexts closed all pages; browser close resolved and browserDisconnected was true. The normal canonical end returned 200 and the following state confirmed ended=true. Runner 414280 and driver 414283 were absent on independent readback, with no remaining owned descendants.

After this verified cleanup, a fresh read-only count showed 15 of 16 reservations used. Only then did the already-authorized Chromium attempt start. Chromium also completed within 180 seconds without timeout, closed both contexts and the browser, and confirmed ordinary canonical end 200/ended=true. Runner 416114 and driver 416115 were absent, with no remaining owned descendants.

The final readback showed 16 of 16 reservations used in the unchanged 86,400 second window. This counts reservations, not active participants or an asserted server-load limit. No further room was opened. No automatic retry, reset, limit increase or ownership transfer occurred. The persistent staging services remain under the root integration owner's control.

### Final evidence and scope

| Engine | Raw result | SHA-256 |
|---|---|---|
| WebKit | [result.json](study-sync-scroll-final-webkit-1797133549988/result.json) | a5c505924a4fb67fe5b474535304a89e4918f57f909f89cba79c3aed474ad298 |
| Chromium | [result.json](study-sync-scroll-final-chromium-1797133678964/result.json) | a6cdc9452108721ba9743a12a31686d7f8f548d087ab9fce1fcf7bbe11f0d729 |

Each directory also preserves the exact attempted driver, explicit binding, bounded runner, stdout, runner start/result receipts, screenshots and cleanup-and-visual-readback.json.

- WebKit cleanup/visual receipt SHA-256: 81d0a165f9ebf4101ef73cb08ec60ca5a049e37bcd6c1efb4da97c1acc7fcd14.
- Chromium cleanup/visual receipt SHA-256: a2bd37da483991b715c20fd47fdb9734699278489d1c952e369cf7537bbb5903.

The corrected WebKit scroll and opt-out acceptance, both engines' seven specified room scenarios, and the inspected light-theme select controls are closed for this artifact. Firefox room establishment, physical Safari/iOS/iPadOS/Android devices, branded Edge, hardware media, assistive-technology and public-internet acceptance remain outside the successful claims of this addendum. No native-app release, public deployment or TestFlight claim is added.
