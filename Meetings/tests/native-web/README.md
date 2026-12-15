# Native SDK and browser acceptance

This finite test runs the real browser application, original LiveKit Swift SDK, the additive study/chat adapters and the same canonical broker implementation on one assigned Mac. It uses explicitly chosen existing StudyAnchor.swift source bytes, private synthetic membership and loopback media. No source library is fabricated or copied into the product.

The production chat client retains its fixed canonical origin. An internal XCTest transport maps only those requests to the explicit localhost test service; no production credential or endpoint is used. Native reader integration is a controlled adapter opening the preexisting exact file. This is **not** full Otzaria reader/UI, physical-device, public TLS/TURN or production identity acceptance.

Prerequisites: exact reviewed web source built in the isolated native-web/candidate checkout, full Swift test target compiled in the existing assigned SwiftPackage workspace, verified original LiveKit1.13.11 Darwin binary and pinned Playwright1.66 browser. The official1.14 release has no Darwin asset; the version distinction is intentional and recorded.

Run `python3 tests/native-web/run.py` only from the assigned Mac candidate. The runner checks owned paths, server SHA, free capacity and ports; creates a new private fixture directory; starts only its processes; coordinates browser/native phases; requires a genuinely executed passing XCTest target; then stops all owned processes and checks port release. There is no scheduler or agent continuation.

Gates: existing-file resolution without content transfer; browser→native source selection; follow opt-out/return; authoritative presenter handover; capability RPC with consent in both directions; native→browser source update; durable bidirectional chat/reply/source card/edit; host end revoking both adapters. The browser camera and microphone stay off. Runtime source/source-check hashes and build IDs must accompany any result.

Credentials, owner codes, the fixture database and `.private.log` files remain private and are never committed. Publish only scoped result JSON, redacted native/browser logs, selected screenshots and manifests after checking for credential patterns. Merely preparing these files does not make any gate PASS.
