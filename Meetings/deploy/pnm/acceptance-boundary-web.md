# Private Web acceptance, 20 December 2026 UTC

The independent listener scale results in acceptance-7-dec20.md apply to the rights7 cohort only. This later check uses the boundary fixture, protected ingress 5310fe83eb, browser adapter 09716b3814 and combined integration 26418559435ac53944c14d328204ba2333bd8a5b. The original 2.5.6 presentation files passed the unchanged TSX, CSS and HTML check. The client build includes the security overlay. Keep the exact original candidate and the newly built client in independent directories. The upstream Vite cleanup plugin removes dist/assets/js, CSS, chunks and workers even if a different output directory is supplied. A temporary 404 on the private boundary fixture during candidate preparation was corrected by rebuilding the original pinned source before the successful run. The separate rights7 fixture was unaffected.

## Gated Web and Swift window

Chromium 160.0.8195.19 run 1797737455196, original page SHA-256 b5c0c0be01ee8f108b862e336a20dca78110ef931bbf788fd359508e736de942. Two admitted browser contexts used original PNM controls, simulated microphone and camera, a protected NATS connection and LiveKit. Both showed nonzero inbound and outbound audio and video RTP. One copy of the host message arrived in the guest. The guest followed A, read B independently while the host remained on A, kept B when the host opened C and returned to C using the existing action. The separate Swift participant occupied the same room during the run. See the Apple evidence for the scope of native verification. The excerpts were QA-owned text.

Private screenshot hashes for host A, guest reading B while host presented C and guest returned to C follow in order.

```
7c67f0e7cd0dc4a42beca1d01f8aa0bdcab83fd395e79d17bcfa5d39df21e4ac  1797737455196-sourceA0.png
97384774242cc3e79db6a0a503acdf1211134ef3fab50a308d6f12b377949e5c  1797737455196-sourceC1.png
afac2a6b2fffd6f06086413a696b6c7614db77cd3dffa4fcb7be3a78b783a2b6  1797737455196-guest-return-C.png
```

## Separate denial and manual sync candidate

The previous hook caught Chromium NotSupportedError but displayed generic unavailability. Querying the permission state after failure distinguishes an explicit denial. The subsequent candidate at 8b56a1fa5dac77be9d50c8721b308ab360255d0815c00a93f96e182b1f0dcf31 (entry SHA-256) passed the unchanged presentation check, TypeScript, oxlint, 8/8 transport tests and a Vite build. Its only product code delta after 2641855943 is the error classification inside the original landing hook. This candidate has separate browser evidence.

The listener with camera and microphone permission denied could not establish a peer in the loopback-only setup. Both successful reruns used a temporary dummy interface qapnm0 with reserved 192.0.2.18/32 inside the disposable namespace. Its route table remained empty. The second Chromium instance published simulated media. The first received the original localized error toast, joined as listener with a connected peer and no local sender tracks, and produced no uncaught page exception. From the publisher, clicking the original chat sync button immediately after a periodic response fetched another authenticated revision page. The test checks the response before the next two-second polling interval.

| Listener | Chromium run | Manual refresh | Private denial screenshot SHA-256 |
| --- | --- | --- | --- |
| English | 1797737942872 | HTTP 200, 227 ms | d963ef7a10b4e39576874d310ff623fdc428ab30837c9798ec6708f95572d553 |
| Hebrew | 1797737969343 | HTTP 200, 285 ms | 0d0125d9a2505d4c8a437152f948d19a97d8747711cb1867a679d0cf8798450c |

Each run restored the earlier static target b5c0c0be and removed the dummy interface. Both launchers have a 40-minute service loop followed by child termination. No public hostname or production credentials were used. These tests do not certify WAN connectivity, full upstream tool compatibility, external identity or production capacity.

To repeat in a fresh boundary fixture with the matching denial candidate installed before boot, use two independent admitted sessions and Playwright 1.66.0. Set EXPECTED_INDEX_SHA256 to the verified entry digest of that build. From the protected fixture directory run the following once per locale.

```sh
./enter env NODE_PATH="$PWD/../qa-pnm-1220/libs" PLAYWRIGHT_BROWSERS_PATH="$PWD/../qa-pnm-1220/browsers" node ../meet-pnm-runtime-dec20/Meetings/deploy/pnm/media-sync-check.cjs rights7/qa-host1.json "$EXPECTED_INDEX_SHA256" he rights7/qa-guest1.json
```
