# Final web UI and native SDK interoperability — 13 December 2026

The final web UI candidate 46df31dbb738a7fd2bafabb385d1a755e51ba41b passed one finite, real Swift SDK ↔ browser session on Mac1 at 02:22–02:23 UTC.

## Accepted scope

- Seven browser scenarios passed with zero page errors, plus one executed native XCTest (10.674 seconds, zero failures and zero skips).
- The wrapper completed in 22.214 seconds. Native and browser cameras/microphones remained off.
- The exact existing StudyAnchor.swift bytes were opened through the controlled native reader, with zero source-content transfers. This is selected-file/local-availability evidence, not an Otzaria book/edition provider acceptance.
- The session covered selected-source RPC and consent, selection and independent reading/return, presenter handover, durable chat with reply/source card/edit, shared-source deletion preserving private reading and the call, and host end clearing native study/chat/drafts.
- This reruns the same seven scenario families on the final source; do not add them to the earlier seven as fourteen unique scenarios.
- Original runner results, safe native/browser logs and three screenshots are byte-preserved in [accepted-1797128561739](accepted-1797128561739/).
- The root independently inspected the source/presenter and rich-chat screenshots. Participant names, camera-off indicators, the source reader and reply/source card were visible. This visual review adds no automated test count.

## Exact source and build binding

The web was rebuilt from 46df31dbb738a7fd2bafabb385d1a755e51ba41b, BUILD_ID yOSIiR_Cr5JoZ-zJ5pMiO; the build took 21.855 seconds and reported unchanged source plus pristine upstream. See [the build receipt](web-build-1797128422/result.json) and pre/post source receipts.

The original Swift SDK 2.21.0 and test binary were compiled from 6c7dcddb6822288a2ca8653f8197e7f90130fbd9. All 26 compiled native input files matched the final candidate; the binary was reused rather than rebuilding unchanged Swift code. The runner also verified the relevant web inputs before launch. Native build and focused chat receipts remain in [native-chat-20261213](../../../native/evidence/native-chat-20261213/).

The actual Mac SFU was official LiveKit Server **1.13.11**, SHA-256 e206308e6b2743e176fb1709c87aaad719684cfcaab5e698f1a20f15c3b1a9d4. This does not claim native acceptance of Server 1.14.0.

## Cleanup and limits

The runner stopped all owned native/browser/web/broker/TLS/SFU processes. [An independent later check](independent-cleanup.json) confirmed the recorded PIDs absent and all six loopback ports bindable.

This is loopback SDK ↔ actual web acceptance using an isolated authority and controlled reader. It is **not** the full Otzaria application, SwiftUI chat visual acceptance, a physical iPhone/iPad, public Internet/TURN, canonical production accounts, public TLS, app signing or TestFlight. Browser TLS used an isolated self-signed loopback fixture and native SDK used the same SFU on loopback ws.

The earlier accepted run and the original rejected ws fixture remain in [the prior evidence](../20261213-native-browser/). Raw logs retain the host-local clock; ISO timestamps in the receipts identify UTC.
