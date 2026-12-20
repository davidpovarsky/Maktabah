# Private Meetings acceptance environment, 20 December 2026

This runbook targets the retained development-server fixture only. All network listeners run inside a private Linux network namespace with only lo. Never run these services on the host network. This is a separate instance of the existing staging LiveKit binary. The shared service, public domain, TLS trust, DNS and firewall were not changed.

## Inputs and recovery

* Integration branch integration/meetings-pnm-20261220 at 59a8320d7b213dd9815e8fab8fe68673339811a8. Broker and nginx extension are in meet-pnm-runtime-dec20/Meetings. Next build Fe8L62CmiQU3h13zFoZu_ in meet-pnm-build4-dec20/Meetings uses 0b87ddaa4a, Node 24.22.0, Next 15.5.29, NEXT_PUBLIC_MEETINGS_CLIENT=pnm and NEXT_TELEMETRY_DISABLED=1. Verify pristine legacy submodule 489508e43b and use the frozen lock with pnpm 10.18.2. Run node scripts/verify-upstream.mjs and node_modules/.bin/next build apps/meetings. Wait for successful exit, not just BUILD_ID. Only adapters/pnm files changed between the two revisions. Next does not import those files.
* www/pnm links to meet-b-20261220/data-bridge/dist, built using adapters/pnm/build.sh at 716424f531. Preserved integration baseline under meet-b-20261220/candidate/dist. Original client v2.5.6, server v2.5.7 f84dd8b0144c64543ed0735daf19b6b6ec10c9a8, protocol 1.6.3. Official mynaparrot/plugnmeet-server amd64 manifest sha256:7e2b60ef0ad757fe7919cf128d0ff77b07a156ba3241753fb92ca070cee54dca, executable SHA256 543dc2f6e42a40ed04ceb789d17c7066c06d6ac6b927985058f2ebbf319a38b9. LiveKit 1.13.11 binary SHA256 85a58024d9b36542712514e0e926c0adb74f6182bcb19a664b9d9eb98ad01b52.
* The protected fixture retains MariaDB 10.11 data (upstream install.sql already applied), Redis, NATS JetStream, nginx, server binaries, shared libraries, certificate/key, config.yaml, nats.conf and lk.yaml. Keep those files and the canonical SQLite database out of Git. Back up stopped databases privately before migrations. Never reset the room issuance counter. The one-day localhost certificate must be replaced with a fresh isolated certificate when expired. Keep host verification enabled.
* LiveKit uses node_ip 127.0.0.1, enable_loopback_candidate true, TCP 7881 and UDP 7882. Send webhooks to http://127.0.0.1:18080/webhook. Use matching private LiveKit credentials and https://localhost:18496/pnm/livekit in PNM. Advertise wss://localhost:18496/pnm/nats/. PNM must stay behind the gateway. Do not expose internal APIs, SQL, NATS or Redis.
* On the retained host, check the pid owner, exact command and namespace. Never start a second owner. After shutdown compare the four files in this directory with the private launcher. Use this version for the additional single-owner guard. Verify paths and binaries before launching.

```sh
cd /mnt/development/projects/meet-pnm-private-dec20
sudo -n unshare -n bash -c 'ip link set lo up; exec runuser -u d_povarsky -- python3 restart_private.py'
```

Wait for READY, which checks HTTPS /, /pnm/ and /study. In the private directory, ./enter runs the supplied command in that namespace as the developer. Use ticket-0 through ticket-3 privately as one-use host codes. The run-specific sockets rtc.sock, ice.sock and state.sock are only for pinned SSH loopback forwards to the original Swift test client. They expose RTC signaling, ICE TCP and authenticated state/shares GET respectively. Close forwards after the test. Do not expose these sockets or relay user tokens via arguments, URLs, or logs.

The runner exits after 40 minutes or component failure. For an early stop send TERM only to the verified restart_private.py PID after checking its owner, working directory and command. The launcher terminates and waits for its children. Verify namespace and socket listeners are gone. Preserve run logs privately. Roll back by stopping the private candidate and reselecting the preserved frontend build with the PNM flag unset and its original matching broker. Reuse of this QA database in production is forbidden.

## Evidence boundaries

68 server tests passed on a8648b79ed. A previous ungated PNM verifyToken accepted a token after broker leave. The gated HTTPS retest returned redeem 200, bootstrap 200, verify 200, leave 200, replay 403, including run-2603172. On build vzDepJT_E7EqzqX7qwCKz with the new backend two Chromium loopback peers exchanged media. Host remove returned 200, guest NATS and LiveKit channels closed, guest peer closed, host remained connected, and replay returned 403. Initial ICE failed until enabling loopback candidates. Private evidence is in final-tests.log, revoke.log, build4.log and the scoped run directories.

This does not certify long-session token renewal, replay of previously issued direct LiveKit JWTs, production identity provisioning, a physical device, external TURN, public reachability, tenant isolation, or final candidate acceptance. The namespace has no external network. Upstream file conversion and service dependencies require their own acceptance.

## Security and source navigation candidates

* Integration fc4b355cb0 retained commit a4e8bb8396 and merged 95fcb5a6e6. `PNM_SECURITY_OVERLAY=1 bash Meetings/adapters/pnm/build.sh "$new_checkout"` checks the original source and package lock, then applies a downstream lock diff. Patched lock SHA256 ccf98176f9dad7a14a77fc83603f97c5098ef50869c06801540f22c65901ba39. Production audit on 20 December dropped from 1 critical, 10 high, 4 moderate and 1 low to 1 low (KaTeX GHSA-238p-pmpm-9mq7). Recheck the library's use in diagrams before release. The first security dist index SHA256 was 04075b5bbd861f425d9b8e3fe0dfe52503793903b6ee55afc6ebe12ddf106714, verified over private HTTPS. Retained under meet-b-20261220/security-overlay/dist. The prior data-bridge/dist baseline remains untouched.
* Source navigation a8cb144e0a merges 047eaa8b56 and the reader implementation 420c844b91. New client index SHA256 e87288522039a28e6b54985e7ea717604cb94fbf8a6c449b8e74bf2f64b4f0bd, under meet-b-20261220/chat-source/dist. Original UI components and styles are unchanged. The chat transport resolves incoming source cards and attachments through the authenticated shares list. Reader validates exact source and location; opening a card is independent reading. Uploading new files directly through the PNM store stays disabled pending rights/consent integration.
* SHA 047eaa8b56 passed TypeScript, ESLint-compatible oxlint (0 warnings/errors), 5/5 adapter tests and Vite build on Node 24.22.0. Adapter checks cover tab-bound token handoff, frame origin rejection, lost chat receipt retry, canonical v1/v2 study publication, and roster/history/dedup/edit/delete. These are not physical-device results. Private evidence paths are meet-b-20261220/chat-{ts,tests,build}.log and overlay-audit.json.

## Private source-link acceptance, 02:50 UTC

Next 15.5.29 build vBXCEvVN9LzNSQdVE4Yg0 from 46a3ad4be21b57fe13ca4aea529ac46536e5c07d in meet-pnm-build5-dec20 completed with exit 0 after pristine LiveKit Meet pin verification. Only the PNM transport differs between that checkout and integrated a8cb144e0a47f037e66c5018af40877f7d12bb9a. Node 24.22.0, NEXT_PUBLIC_MEETINGS_CLIENT=pnm. The private runner starts Next on namespace loopback 4325 while retaining the prior 4317 server. nginx config check succeeded, the symlink was atomically changed to chat-source/dist and nginx gracefully reloaded at 02:50:28 UTC. Verified private /pnm/ index hash above and /study page-05595a882a09f83a.js matching direct 4325 at 02:50:31. Next start warned that standalone mode prefers the generated server.js. Preserve the active child and the launcher's namespace lifetime. On the same run only, rollback pairs nginx-before-chat5.conf and security-overlay/dist after coordinated drain, config test and graceful reload. For a fresh launch use the verified build path in the private launcher and restore its single port configuration.

Chromium 160.0.8195.19 with fake media in the isolated namespace confirmed creation from the original composer (revision 52), edit via original message menu (53) and delete via confirmation (54) against authenticated canonical GET for the same ID. The first exact raw-string check failed because Markdown serialization added a terminal newline. The repeat compared text using trimEnd and validated the revision and deletion flags separately. A canonical source card seeded through authenticated chat POST opened Source B via the original chat link in the embedded reader. This does not verify creating a new source card through the reader UI.

Private evidence in meet-pnm-private-dec20:
* build5.log SHA256 d98ea1a91332f82f6d60fdbe5eed12f69e167bc98ff48303a25dda9d385d2172.
* chat-check-1797735042.log records the initial comparison failure. chat-check-1797735075.log SHA256 9063d0263bbb779a8285cef2e45bbfa8b2bdd36cf2e1fdb51a0e2f260cc5456c records the repeat.
* 1797735078225-chat-source.png SHA256 a80a018d952a80187f6a5ed3e84ac8a077a7c744c8d51e1c9e7311ffadeb0e4d.

## Integrated revocation and outbound file candidate

Integration 1bba1bb8b249d6e73f582c603c8860c31eea5af9 includes reader b130beb503 and PNM transport 78ea8eeff9. The latter uses the audited lock overlay, stops polling and invokes the original PNM endSession on revoked or expired membership, suppresses inactive breakout lookups and strips the paragraph serializer's incidental terminal newline. PNM index SHA256 44d1da4fe8e0650f71a3e73981d47ef104cc1ca854acf7fbae5f6843ca16b3eb. Client TypeScript and Vite completed, oxlint clean, adapter tests 6/6. The reader sends source and optional file references only after an explicit action, checks canShare, expiration, the source anchor and private audience, and verifies the canonical receipt. Tests and build logs remain in meet-b-20261220/revoke-{ts,tests,build}.log.

To rerun the file scenario, use the private namespace owner and the existing disposable host fixture with Source B available. The test creates a synthetic text file and a persistent test chat message. Do not run against user data. From meet-pnm-private-dec20:

```sh
./enter env NODE_PATH=/mnt/development/projects/qa-pnm-1220/libs PLAYWRIGHT_BROWSERS_PATH=/mnt/development/projects/qa-pnm-1220/browsers node ../meet-pnm-runtime-dec20/Meetings/deploy/pnm/chat-source-check.cjs
```

The private PNM settings disable analytics and use only relative server paths for uploads and artifacts, with keep_forever false for uploads. Room creation disables recording, insights, SIP, external broadcasting and ingress. Browser traffic observation is bounded to this acceptance flow. It does not prove the behavior of optional integrations elsewhere.

## Chat picker guard

Build from the integrated attachment revision using PNM_SECURITY_OVERLAY=1. Use the frozen dependencies in the exact client checkout and verify the policy before enabling the accompanying nginx snippet:

```sh
node pnm-upload-policy-check.cjs "$client_checkout"
node pnm-upload-policy.cjs "$client_checkout"
```

The second command is a long-running service for the isolated namespace only. Run it under that launcher's ownership and lifecycle on loopback port 4332, alongside private PNM at 18080. With the filter unavailable, the two guarded destinations must fail closed. Requests are parsed and reserialized using the original client protocol. CHAT_FILE (including omitted/default zero) and unknown enum destinations are denied. Original whiteboard, background and external media destinations retain their upstream authorization checks. The bare chunk route has no type until merge. It is not a public download route: upstream file_upload.go places parts under the room SID temporary directory and room_end.go removes that directory on ending the room with keep_forever false. Verify cleanup after failure and room close independently. Do not expose the raw internal PNM port. The authenticated application route uses the original chat picker and redirects its selected file to the local reader before any generic chunk is uploaded.

The original UI and CSS are unchanged. The authorized user explicitly confirms the file, current audience and rights in ShareDialog. Only an authorized reader share can be sent into chat, using a second explicit action. A private audience must match the original admitted recipient. Omit no recipient on a private action. Run chat-source-check.cjs with --original-chat-file in the private fixture to test the paperclip path. The previous reader-only scenario remains available without the flag.

## Build 7 acceptance for original picker

The integrated product at 802ddf9a45f536e420170363893f8acfb89fa2a7 combines Next sources 072965c723 (build KbrCkfTD9306jucNVBCWe, exit 0, meet-pnm-build7-dec20), the PNM client overlay d848d9005b (meet-b-20261220/rights/dist), and the namespace-only upload guard. The deployment kept the original pinned Plug-N-Meet client, verified the dependency lock overlay and applied no upstream TSX, CSS or HTML changes. Seven transport tests passed and TypeScript, oxlint and Vite passed. On run-2669057 the private HTTPS index SHA256 was 96972746243388af68ac0bcf03add737f53daffeeab53376b9da404304ef825c and the study page was page-3c7328ef68abc023.js. The guard accepted the four allowed non-chat enum values in both schema tests, denied default, CHAT_FILE and unknown values, and rejected malformed input. Deployment checks reported 401 for unauthenticated requests and 403 for the chat default on both guarded routes. Actual upstream whiteboard and media uploads require independent retest.

The following Chromium 160.0.8195.19 results used previously admitted disposable QA sessions and the original chat attachment input. Both browser tests checked zero generic upstream upload calls and zero observed external HTTP or WebSocket origins.

* Public case 1797736419017 verified the audience label, disabled submission prior to consent, confirmed text-file upload, exact source and file references on one canonical receipt revision 78, and reopening the file from the original chat after reading Source B. Rerun with --original-chat-file. Private evidence under meet-pnm-private-dec20: original-upload-7.log SHA256 5af71e97332fe25c733c132b14741df268b9282d862f4e60283b15fe46f7640d, 1797736419017-outbound-file.png SHA256 478a566c2a19936ada85798c2b8813c942696cc8d8e920e0a41730f4f11251d9.
* Direct case 1797736509684 seeded a conversation via the canonical API, selected it in the original interface, confirmed the intended recipient in the dialog and obtained one private source/file receipt revision 84. The recipient saw the source and message and received exact file bytes with HTTP 200. A third admitted user saw neither source nor message and received 404 on the file route. Private evidence private7.log SHA256 f99a074d5b880f027118661d52c61c77a258089ab256cf0ea9a06bef0bbdc885. The private scenario is consolidated into the same test script with --private. It uses the rights7 host and guest fixtures and creates a third synthetic guest via a one-use invitation.
* build7.log SHA256 b8107baa3d26ca687e7bfee59473f7c8a28bed8ebbcc05bdf7d8c7342595ac23. Earlier cohorts and failures remain in acceptance-dec20.md. No claims of public or physical-device readiness follow from this run.

For the latest private startup and rollback procedure, see [rights7/OPERATIONS.md](rights7/OPERATIONS.md). The tested launcher pins the build 7 guard and private frontend. Its ten input hashes were verified against the running fixture on 20 December 2026.
