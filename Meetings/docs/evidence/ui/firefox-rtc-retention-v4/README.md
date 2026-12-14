# RTC metadata retention — Orly / Avigail V4

The actual Firefox room attempt at 01:07:30 UTC established authorized host redemption and signaling, then failed ICE before the guest joined. Host device requests were zero. The canonical room ended with HTTP200; all owned processes stopped; source/artifact verifier checks remained intact. The later six acceptance gates were not executed.

The collector was already connected: its actual output is nested at steps[0].diagnostics.host.rtcStats. The final sample showed a closed peer with no candidate pairs. This did not establish that no pairs had existed earlier. The original helper replaced its only snapshot on every sample.

The corrected helper retains eight bounded sanitized snapshots and the last observed snapshot with pairs per peer. An overlapping read awaits the same in-flight getStats Promise; each sample has a750ms limit. No raw SDP, candidate strings, addresses, IDs, URLs or tokens are retained.

Actual Node24.22 tests: baseline2/6, corrected6/6, using the exact same test file. Evidence and hashes are in result.json. No browser or room was used for these Node tests. The original seven-gate browser driver is unchanged, SHA78b7241e5101f5029e7af4bf3b704f7c7cdad23a4df0303db8d5de7a76a70fc8.

## Next controlled fixture variation

The original default Firefox profile produced mDNS host candidates. The local LiveKit fixture did not enable its optional mDNS support. The official LiveKit config documents rtc.use_mdns:
https://github.com/livekit/livekit/blob/master/config-sample.yaml

The finite runner now accepts --rtc-mdns solely to test that original setting in its own private fixture. This is a hypothesis, not a proven diagnosis or production recommendation. The original node IP, loopback setting, ports, auth issuer, canonical database, quota, product build, browser preferences and all seven gates remain unchanged.

The original server may supply default public STUN servers. This private fixture is not proof of network isolation or public-internet deployment acceptance; the runner explicitly records both limits. No production configuration is changed.

## Observed mDNS comparison

The finite comparison at 01:18:40 UTC used rtc.use_mdns=true. It still failed the original Connected gate. The next six gates were not run. The owner ticket, room and signal were established; the room ended and all owned processes stopped. The private candidate and original 39 source inputs remained bound. This setting alone is not a verified fix.

The new receipt is ../firefox-room-v4-20261214T011840Z-e8565d/runner-result.json (SHA256 4ed7221a59d759308fd52fea3ef8216e87482926b086ececbcce17920b444473), with the unchanged seven-gate driver and corrected metadata retention helper.

## Raw artifact storage

The raw baseline-tests.log and source.diff are stored losslessly as gzip files because their original whitespace is part of the captured output. The original result.json remains byte-identical. Decompress the matching .gz before resolving its raw filename. raw-artifact-packaging.json records both stored and original hashes; no raw diagnostic text was normalized.
