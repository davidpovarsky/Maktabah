# Meetings Plug‑N‑Meet staging client

Run `bash Meetings/adapters/pnm/build.sh /path/to/new/checkout` on Node 24 with Python 3. This pins MIT v2.5.6 (LiveKit 2.23.0, protocol 1.6.3) and checks the exact source, lock, patch context, locale keys and placeholders, TS, lint and adapter tests. Official unmodified client.zip SHA256 is 4f3936a54beaff7f5e4390c63a97d55cba7d18b53f6bcc62da0cbf34ffd722bb. Keep that artifact distinct from the integration build.

Set NEXT_PUBLIC_MEETINGS_CLIENT=pnm when building Next for the isolated candidate. Install dist at the TLS server root under pnm and include staging.nginx.conf. Proxy endpoints are namespace-local, and the PNM control plane must advertise the corresponding secure WebSocket URLs. Serve the original lobby and meeting at /pnm/ after authenticated admission. Only the broker may set the short-lived same-site scoped cookie. The session stays in the current tab. Display External Link must target /study?room=<encoded canonical id> on the same origin. No untrusted content may share this origin. Keep file uploads, external storage, analytics, recording, AI and native PNM chat history off. Roll back using the preserved Next build without the flag.

No upstream visual file changes. transport.patch replaces the hardcoded URL handoff with a short-lived single-consumption tab transition and switches the original chat sender/subscriber to Meetings HTTP receipts and revision pages. It excludes private NATS chat, peer replay and stale IndexedDB history. The stock renderer and controls remain in place. The 67 missing Hebrew translations are injected at build time.

Release remains blocked pending dependency remediation/license review, real client acceptance, rich source/file rendering, read/typing/pin/search parity, SDK documents and verified room lifecycle, role, revoke and reconnect behavior. Breakouts without a corresponding canonical room fail closed for chat.

## Security rebuild

Set `PNM_SECURITY_OVERLAY=1` to reproduce the separate security candidate. The script verifies the original lock first and applies a downstream lock and overrides diff before the frozen install. It does not change the Git pin or any upstream visual source. Test this candidate independently of the baseline. The production dependency audit of the security build on 2026-12-20 reported zero critical, high and moderate findings and one low KaTeX advisory (GHSA-238p-pmpm-9mq7). The upgrade from nanoid 4 to 5 in Mermaid requires live diagram acceptance. Recheck with `pnpm audit --prod --json` in the resulting checkout.

The integrated PNM client now launches the standard Display External Link via its protobuf API for the authorized host, relays only server-confirmed study packets on the room's existing LiveKit connection, resolves chat names from the room roster and pages back through canonical history. Room changes and incoming study packets never set private reader state directly.
