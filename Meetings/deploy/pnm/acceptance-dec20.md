# MEET-F isolated browser acceptance 20 Dec 2026 UTC

Private GCP namespace run-2603172. No external TURN/ICE, production, device or signing acceptance. This browser test uses isolated synthetic attendees, authenticated canonical session redemption and PNM cookie bootstrap from the same Origin, then interacts with original Plug-N-Meet controls. It does not cover normal invitation entry, real camera hardware or native Swift. Two clients publish synthetic A/V, further clients use listener mode. Evidence names start with millisecond run IDs. Images/logs stay private. No public deployment gate is met by these results alone.

## Candidate cohorts
* fc4b355cb0 PNM index SHA256 04075b5bbd861f425d9b8e3fe0dfe52503793903b6ee55afc6ebe12ddf106714. Chromium 160 cr-dummy.log 1797734812596 received bidirectional RTP at 2, all 5 received at 5. Chat 3475 ms, one message on rejoin. Beyond 5, page.goto failed its 16s automation timeout. Firefox 162 ff-final.log 1797734914015 both connected, only one received A/V at sample time and chat control lookup timed out at 5s. Failed earlier runs ff-matrix, cr-matrix, ff-diag, cr-diag before isolated ICE routing.
* a8cb144e0a47f037e66c5018af40877f7d12bb9a Next vBXCEvVN9LzNSQdVE4Yg0 PNM index e87288522039a28e6b54985e7ea717604cb94fbf8a6c449b8e74bf2f64b4f0bd. Firefox ff-paired.log 1797735036067 received A/V both sides, chat 7105 ms, one history item after same-session rejoin. Host removal 200, guest lost RTC, host continued, guest chat 401 and old token verification 403. Guest tab still attempts NATS reconnects and chat polling after revocation. Chromium cr-scale.log 1797735060010 sample at 2 had host receiving audio but zero video bytes initially. At 5 all had audio and video. Chat 2276 ms, one history item on rejoin. Guest myRooms 401 on rejoin.

## Method
HTML screenshots at original HE prejoin and room. Browser scripts paired.cjs and scale.cjs use Playwright 1.66 installed by integration. Original room controls in camera/mic mode plus listen-only. Each stats tuple is connected peer count, cumulative inbound audio and video bytes. DOM chat timing from Enter through first visible match. No invented acceptance thresholds. Rejoin closes browser context, obtains new PNM token with same canonical session, and launches a fresh context. p50/p95 via measure.py nearest-rank for successful setup only, including context creation, authorization, prejoin clicks, harness sleeps, one same-identity rejoin, and RTC connection. Not directly comparable across cohorts. Concurrent development, load average over 40 and 1.8 GiB available memory observed while expanding past five attendees. No external network, only loopback and non-forwarding namespace-local dummy qapnm0 (192.0.2.18/32). Firefox initially gathered zero local ICE candidates until a discard route to the dummy was present. Chromium loopback test flag and Firefox media prefs are visible in scripts. No machine-wide route or service changes.
Chromium scale stopped by QA after participant 6 connected (51 seconds setup) to preserve capacity for concurrent integration build. 1.2 GiB available and no swap. No 10-client acceptance.

## 1bba1bb8 integration retest

Next Koxx0xRN9lKBDNn07BmFd, PNM index 44d1da4fe8e0650f71a3e73981d47ef104cc1ca854acf7fbae5f6843ca16b3eb. Firefox 162 (ff-terminal) both received audio and video. Chat keypress timed out after 40s during severe host memory pressure. Chromium 160 (cr-responsive) English LTR prejoin at 390, 1024 and 1360 px matched document widths, Tab reached a button. Camera and microphone denied produced unhandled NotSupportedError and no visible permission feedback. Listener reached connected RTC without local sender tracks. No physical or assistive technology acceptance. First light revoke run stopped after removal due to QA harness variable error. Second separate authenticated listener pair used for the recheck.
Chromium cr-recheck authenticated guest removal returned 200. The guest showed the Hebrew removed message, RTC stopped for the guest and the host remained connected. One reconnect attempt at +195 ms and one 401 at +1820 ms, then no further guest retries over the 13.5 s sample. Prior credential verify returned 403.


## Measured setup times

| Local log | Successful attempts | Setup p50 (ms) | Setup p95 (ms) |
| --- | ---: | ---: | ---: |
| cr-dummy | 6 | 17527 | 41521 |
| ff-final | 2 | 17413 | 26580 |
| ff-paired | 3 | 10663 | 35159 |
| cr-scale | 7 | 23478 | 51000 |
| ff-terminal | 2 | 20224 | 27576 |
| cr-responsive | 1 | 27792 | 27792 |
| cr-light | 2 | 2740 | 3004 |
| cr-recheck | 2 | 2945 | 3375 |

## Raw evidence SHA-256

Private QA artifacts remain under qa-pnm-1220 on the development server. No session tickets or private logs are included.

```text
c37fcdac6455abec4dc6f9aacba1886f287ecd727e35871ad832f9361ee9966b  cr-dummy.log
275764095a1601475811ef8e16ff0fa85fff95d3a6b4964f0822d50ba619a1cc  1797734812596-chat.png
9ddf2e73d2506232416d86d414d62f8988221d54340df223d0743a573d1f9706  1797734812596-diag0.png
e5dc22436bc638febb372ee7549db3df63e91342eabcb323746f00e1148879c4  1797734812596-diag1.png
7a108ae0e38dbb3719d73838c7b0a3e04ed4d63271d020313fc1ff4c13a350f6  1797734812596-diag2.png
884f8e58c083d685754e9a117f339c2641e60df188a6710d1b410704c982863d  1797734812596-diag3.png
9b4f733433155117b795434b763a4cfbd629073edf207c0216bae92af9efe383  1797734812596-diag4.png
f0f8380a48d4108f83c8052de15616ac8f93bc4fbabada8dc0223dcbfc9ec189  1797734812596-history.png
86d4d62184dad114a34ebbd7ea8bf731f84ee6f5db337ea867f1c02e7e4bb840  1797734812596-pre0.png
86d4d62184dad114a34ebbd7ea8bf731f84ee6f5db337ea867f1c02e7e4bb840  1797734812596-pre1.png
268af4df04c1b7e7d230dd5429410c2a273e6c2b8111de207e9d063919ba6bef  1797734812596-room2.png
b6cdc54bc8200d7ff4bac5b20f94d10d1bbe61fe8c3396c3d6e2f36284d0a277  1797734812596-room5.png
9ae774afdedc9ceb370734eafd9cf2fd7645f1e377f73d0f63a46274e81ebd4c  ff-final.log
d6b65c14f2d4bf0f948287549ba3437985f1cf4577eaad9f6733e5f7ed99857a  1797734914015-pre0.png
d6b65c14f2d4bf0f948287549ba3437985f1cf4577eaad9f6733e5f7ed99857a  1797734914015-pre1.png
1873cdeab1350a43b00afb53b53166705ac5dd4da80f058fe2c037f6a0fba52a  1797734914015-room2.png
2bfc3b8b817b8e71c9edb811b2fe228711ad22afd743d52929af62fd5a582f72  ff-paired.log
cc96cb2f5d13304b62389045fede3ce69b795f5bc4e2ea94f4b26d79145108a2  1797735036067-chat.png
f49f3de7a65da8e15c9814b6b388a8d9125d120e13e6bc7493fd76dd47f271ec  1797735036067-history.png
aff24fd45331caf8044fb896e11834f4677ddda5376984d7b32fa36095074776  1797735036067-pre0.png
aff24fd45331caf8044fb896e11834f4677ddda5376984d7b32fa36095074776  1797735036067-pre1.png
360c2585ed8fd7b020f369eabb222dbe5d255f904d7b8b8857a41e462489ac02  1797735036067-removed.png
5d0b333366acb4190fe982da9819d1a25d91f5a20ecc91a0024ae9a9cdb1bf23  1797735036067-room2.png
9e22e26169c482cd3750f3c8bc1b31c43e5cf5189c9001a68cf478792581be14  cr-scale.log
0b6510fd7643c64d635e0e858638875864f29a39ccad3aec01534fe1f667a368  1797735060010-chat.png
568257cf639cdde22e333667963c2da21b35882500d197fe1b3a73f691985957  1797735060010-history.png
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797735060010-pre0.png
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797735060010-pre1.png
cfdad2fdc24e27fccaae62045dc468cbbfab5e6e0d7ad954d587e88fc90e7bd8  1797735060010-room2.png
36776755f2703e5cf0b52c5c2f3378ded8e43c54727ad8ea386167457ecb245b  1797735060010-room5.png
19f92d499940919e632d6e46a461aad64800c865a242f86cbed7a81a95fceaeb  ff-terminal.log
aff24fd45331caf8044fb896e11834f4677ddda5376984d7b32fa36095074776  1797735719588-pre0.png
aff24fd45331caf8044fb896e11834f4677ddda5376984d7b32fa36095074776  1797735719588-pre1.png
379c249e977eca51f9b2341c983ee46047df931a2379d1c817f3108317b1e645  1797735719588-room2.png
3653ff3d91eb458968c9742a550a421e3d54ce3dd35c61ae7989146a6d66ee59  cr-responsive.log
a0c0993a0598f48e2ea7d37f1e549ae6cf7c0ed9fd3de3a2784cbb55e259d1de  1797735732984-denied.png
50e2a16c10be6ec38df9db534cf2091d66e1f63824c108defc271a1508e9b590  1797735732984-layout1024.png
8eeb1e836b258ffa9a2afb206794b963a204a5bd183644432ebf321af4b6c462  1797735732984-layout1360.png
5b7cf0637b97e0b0eefcd11b6248969783f9c4f49e7fa28e5b34c6bc872fe40d  1797735732984-layout390.png
3b1fd03435ee604bf422bb103425293eb45a3d5d730d95793f9f2e600221f505  1797735732984-listener.png
b18ba031de34268a06e1cccd7c54aca5a8ef241d9534d6be8eca7d7d8ce2743e  1797735732984-pre0.png
446afea2478d122edaeaff49314115bfae47707a96cba2615473fbd50634e8ba  cr-light.log
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797736011509-pre0.png
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797736011509-pre1.png
8a11b7101dcdb28f4da4ea117a27df83a4a4a2ea31614fb8f76334d18833aa92  1797736011509-room2.png
2b75a901f99fcaa7f902c98d823be4af1e770ad0c2864e8b73a02a4e7cfca358  cr-recheck.log
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797736050769-pre0.png
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797736050769-pre1.png
c185e9f6594aa69540a8bb50a84e10db4c3404568d2a2d405a50c1d33897e870  1797736050769-removed.png
8a11b7101dcdb28f4da4ea117a27df83a4a4a2ea31614fb8f76334d18833aa92  1797736050769-room2.png
```
