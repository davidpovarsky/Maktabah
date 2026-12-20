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
