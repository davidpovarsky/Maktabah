# iTorah Meetings — scoped staging operations and release handoff

This directory contains **documentation and inert configuration examples**. It does not install a service, change routing, create an account, start a scheduler or authorize a public deployment.

The working system is the existing Maktabah integration, the original iTorahCommunicationKit invitation broker, pristine pinned LiveKit Meet, and separate iTorah packages. `private-staging` is a restricted development mode; it is **not canonical customer identity** and must not be presented as production authorization.

## 1. Current acceptance and owners

| Area | Current evidence / open gate |
| --- | --- |
| Backend | 50 relevant server methods PASS after the canonical display-name fix; unchanged producer suite separately 7 PASS. Exact source and raw results are retained. |
| Contracts | 99 TypeScript contract/reducer/bridge tests PASS, including shared Swift/TypeScript fixtures. |
| Media | Normal-mode LiveKit 2/5 participant waves PASS. One coordinated full Chromium 10-participant comparison also PASS, with 90 directed audio and 90 video paths. The earlier failed headless-shell run is retained. All are short loopback generated-media samples. |
| Native SDK | Full compiled suite: 50 PASS / 4 deliberately skipped RTC fixture tests. After the explicit-self correction, all 14 affected chat tests passed again without warnings. |
| Native SDK ↔ web | Seven actual browser gates and the matching native XCTest PASS against the private canonical broker and the same SFU; exact local file opened with zero content transfers. This is not full Otzaria or physical-device acceptance. |
| Web interaction | Source/PDF/image/text, chat, lifecycle and hover/focus evidence retained. The later ShareDialog cancellation/focus and camera-off tile corrections are awaiting their new build and targeted acceptance. |
| Canonical identity | Services owner handoff for issuer, account/tenant mapping, consent, invitations and revocation remains open. |
| RTC revocation | Immediate durable denial of already-issued self-hosted RTC JWTs is not accepted. |
| Public/native | Internet/TURN, original Otzaria reader integration, physical iPad/iPhone and full release acceptance remain open. |
| Web packaging | Historical worker HTTP/hash PASS and final339531 artifact inventory are retained. A complete exact-build candidate with static assets and notices is awaiting assembly/runtime acceptance. |
| Included license obligations | Two sharp/libvips platform packages, bundled next/env attribution and client-only attribution remain explicit review items; copied notices do not close them. |
| Native distribution | Existing reader/SDK owners and Eitan/Codex retain build, signing, upload, Apple processing and TestFlight ownership. |

See [the exact 50-test receipt](../tests/server/evidence/integrated-display-name-1797126181.json), [media evidence](../tests/server/media-acceptance-summary.md), [native/browser acceptance](../tests/native-web/evidence/20261213-native-browser/README.md), and [production authorization handoff](../server/PRODUCTION_AUTHORIZATION_GATE.md). Evidence records each exact source hash and build; results are not silently assigned to later source changes.

Product gates remain in Asana: [A](https://app.asana.com/0/0/1221442247624761/f), [D](https://app.asana.com/0/0/1221442080223323/f), [F](https://app.asana.com/0/0/1221441994005179/f), [G](https://app.asana.com/0/0/1221441994007748/f). Canonical Services dependency: https://app.asana.com/0/1221005219811737/1221368123156115.

## 2. Existing private topology

These are the parent-owned isolated acceptance ports, not public DNS or firewall instructions.

| Component | Bind / port | Notes |
| --- | --- | --- |
| Next web | 127.0.0.1:4317 | Browser-visible origin is exactly `http://127.0.0.1:4317` for this candidate |
| v2 broker | 127.0.0.1:4318 | Fixed upstream of the same-origin Next API proxy |
| Test TLS relay | localhost:18496 | Ephemeral test certificate; no production trust claim |
| LiveKit signaling/admin | 127.0.0.1:18497 | Official 1.14.0 binary, normal mode; server-only admin access |
| LiveKit RTC TCP / UDP | Existing recorded bindings on 18498 / 18499 | Clients exercised loopback; preflight also observed wider private/wildcard RTC bindings. No firewall or isolation acceptance is inferred. |

The already-owned finite stack is described in `tests/e2e/local-stack.py` and its private `.runtime/acceptance/processes.json` receipt. Its owner alone starts, stops or restarts those PIDs after checking the recorded PID/start-time binding. Do not start another stack on these ports or infer ownership from a process name.

The production LiveKit service was not upgraded by this work. `meetings.itorah.pp.ua`, the existing canonical `/meetings` route, trusted public TLS, TURN and public reachability require infrastructure-owner acceptance. This runbook makes no DNS, firewall, reverse-proxy or shared-service change.

## 3. Configuration and exact origin

`broker.staging.example.json` deliberately has empty credentials and is not runnable unchanged. Populate a separate protected configuration through the existing approved secret mechanism. Never commit runtime configurations, owner tickets, bearer sessions, keys, private content or backups.

The broker requires WSS signaling and explicit `private-staging`. Its admin URL is trusted configuration, never a caller-supplied target. The HTTP loopback admin exception is limited to the explicit isolated test configuration.

The web process uses:

- `MEETINGS_BROKER_ORIGIN=http://127.0.0.1:4318`: fixed server-side origin, no path, credentials, query or fragment.
- `MEETINGS_WEB_ORIGIN=http://127.0.0.1:4317`: exact browser origin. Production would require the exact owner-approved HTTPS origin and a matching broker origin allowlist, after the production gates are closed.
- The proxy must retain its exact Origin validation and forward only the verified origin. Do not replace it with arbitrary Host/X-Forwarded values or a wildcard. Next's internal URL hostname normalization caused an observed 403; this is why the public origin is explicit.
- The public worker route is `/pdf-worker`. It serves the fixed, hash-validated installed PDF.js worker. No CDN or arbitrary filesystem path is used.

Use the browser origin that matches the configuration. `localhost` and `127.0.0.1` are different origins; do not silently relax the policy to accommodate a different address.

## 4. Build and package an exact candidate

The current manifest pins pnpm 10.18.2, Next 15.5.29, React 18.3.1, TypeScript 5.9.3, LiveKit client 2.25.0 and PDF.js 6.5.438. Node must meet the manifest's `>=22` requirement. Use the already-approved installed toolchain and record its actual versions. No toolchain installation or upgrade is authorized by these examples.

Only the integration/build owner should run the following in a coordinated candidate checkout, after checking available resources and existing work. These commands were not run as part of writing this runbook:

```sh
pnpm --version
node --version
pnpm install --frozen-lockfile
pnpm verify:upstream
pnpm build
```

The build script itself runs the pristine upstream verifier. Reuse accepted tests when source, inputs and scope are identical. Run only changed or unaccepted gates; relevant commands are `pnpm typecheck`, `pnpm test:contracts` and the backend unittest command in the server README. Do not duplicate native builds or the valid 2/5 media waves merely for packaging.

The observed Next standalone tree is:

- `apps/meetings/.next/standalone/apps/meetings/server.js`
- `apps/meetings/.next/standalone/node_modules/`
- `apps/meetings/.next/standalone/node_modules/pdfjs-dist/build/pdf.worker.mjs`

Next's standalone output needs the application's static assets copied alongside it. Preserve the entire traced standalone tree, including pnpm dependency links. Use a new, owner-selected candidate directory; never overwrite an active release. Example packaging layout:

```sh
mkdir -m 700 "$MEETINGS_CANDIDATE"
mkdir -m 700 "$MEETINGS_CANDIDATE/web"
cp -a apps/meetings/.next/standalone/. "$MEETINGS_CANDIDATE/web/"
mkdir -p "$MEETINGS_CANDIDATE/web/apps/meetings/.next"
cp -a apps/meetings/.next/static "$MEETINGS_CANDIDATE/web/apps/meetings/.next/static"
if test -d apps/meetings/public; then
  cp -a apps/meetings/public "$MEETINGS_CANDIDATE/web/apps/meetings/public"
fi
cp -a server "$MEETINGS_CANDIDATE/server"
```

The operator must first verify that `MEETINGS_CANDIDATE` is a new absolute path within the approved release area. These placeholders are not environment defaults. Do not package `.runtime`, a database, content cache, test certificate or credentials with source/static artifacts. Preserve the lockfiles, license inventory and source/evidence manifest separately in the release receipt.

### PDF worker packaging gate

The expected worker for the currently pinned PDF.js is **2,248,830 bytes**, SHA-256:

`43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9`

The web owner verified the rebuilt candidate (build149491, exit0, unchanged source and pristine upstream): normal Next on temporary port4325 and standalone on temporary port4326 both returned HTTP200, `text/javascript`, the exact size and SHA-256 above. Both owned temporary processes were stopped. Local receipt: `apps/meetings/.qa/worker-runtime-result.json`, SHA-256 `4024144f2aa2157e34df8bc01568337ba4db47a2b83ca843f1be4e1789c1a0a4`; integration owns preserving it in the release evidence. This is worker packaging acceptance, not proof of a shared PDF opening in the reader. A new package or changed source needs its relevant runtime check; reuse this receipt only for the same inputs. Fonts are self-hosted package assets emitted into `.next/static`; verify those emitted URLs under the relevant UI gate.

## 5. Foreground staging launch examples

Do not execute these alongside an already-owned instance. The integration owner coordinates stopping/replacing only their own process after preserving its receipt.

Broker, using its protected existing state directory:

```sh
python3 "$MEETINGS_CANDIDATE/server/broker.py"   --db "$MEETINGS_PRIVATE_STATE/meetings.sqlite3"   serve --config "$MEETINGS_PRIVATE_STATE/broker.json"   --storage "$MEETINGS_PRIVATE_STATE/content" --port 4318
```

Standalone web, from `$MEETINGS_CANDIDATE/web`:

```sh
env NODE_ENV=production HOSTNAME=127.0.0.1 PORT=4317   MEETINGS_BROKER_ORIGIN=http://127.0.0.1:4318   MEETINGS_WEB_ORIGIN=http://127.0.0.1:4317   /usr/local/bin/node apps/meetings/server.js
```

The traced server changes its working directory to the app directory itself. The fixed worker lookup must still resolve within the packaged standalone roots.

For the existing full source checkout, the web owner's observed normal launch is:

```sh
/usr/local/bin/node node_modules/next/dist/bin/next start apps/meetings   --hostname 127.0.0.1 --port 4317
```

No systemd unit, automatic restart policy, cron, timer, unattended runner or service installation is supplied here. The current work remains inside the active conversation and existing ownership.

## 6. Readiness and isolated functional acceptance

Use bounded readiness checks instead of assuming a process is ready 0.2 seconds after launch. Check the recorded process identity and allow a short deadline for its listener. A process remaining alive is not an HTTP readiness result.

Broker `GET /healthz` must return HTTP 200 with `mode: private-staging`, `apiVersion: 2`, `recordingEnabled: false`, and `canonicalIssuerAccepted: false`. This response deliberately does not claim production readiness.

For an exact candidate, retain safe status/error-code evidence for:

1. Home/static/font routes and PDF worker content/hash.
2. Host redemption from the actual same-origin browser, using an owner ticket issued by the unchanged authority into an exclusive mode-0600 file.
3. Waiting guest has no media token; authorized admission enables media.
4. Shared source and file handling, explicit publication, hash verification and access expiry.
5. Chat history, source cards and old-message delta updates, including private-audience isolation.
6. A real selected PDF and an actual reader/source transition.
7. Only required media controls whose earlier evidence is invalidated by the candidate change.

Never print tickets, JWTs, session tokens, request bodies, message text, source text or uploaded filenames in health/diagnostic logs. Preserve safe error codes: the proxy's `forbidden` differs from broker `origin_forbidden` and `invalid_or_expired_invitation`. Do not “fix” a 403 by disabling the origin or authority check.

Backend direct support for Range/HEAD is not proof of proxy/browser support. Verify the actual served path before claiming progressive range loading.

## 7. Storage, retention and bounded cleanup

The private state directory should be accessible only to the existing authorized process owner. The broker creates its SQLite database at mode 0600, storage directory at mode 0700 and upload files at mode 0600. Do not change shared-directory permissions.

Current defaults are 20 MiB per file, 100 MiB per room, 256 KiB per chunk and at most four active uploads per member. The example room TTL is 86,400 seconds; each upload/share has its own bounded expiry. These are staging limits, not an approved production retention policy.

Stored blobs are named `<upload-UUID>.part` even after completion. Completion verifies length/hash; explicit share publication controls reader access. Do not infer sharing from file presence.

The broker performs opportunistic cleanup on requests, no more often than once per 60 seconds. This does not promise physical deletion at an exact deadline during an idle period. An authorized operator can run the existing bounded cleanup command:

```sh
python3 "$MEETINGS_CANDIDATE/server/broker.py"   --db "$MEETINGS_PRIVATE_STATE/meetings.sqlite3"   cleanup --config "$MEETINGS_PRIVATE_STATE/broker.json"   --storage "$MEETINGS_PRIVATE_STATE/content"
```

Cleanup removes expired/cancelled upload files and expired session/invitation state; expired-room content/history is removed and the closed room identity retained. It does not recursively purge unrelated directories. A production scheduled retention mechanism requires a separately owned policy and approval; none is created here.

## 8. Backup and restore

A complete recoverable snapshot must include the database, the matching private content directory, schema/source versions, and protected configuration through the existing approved secret/archive mechanism. Never put this snapshot into the source repository or a public artifact.

Quiesce writes and complete in-flight operations under the owner before snapshotting both SQLite and filesystem blobs. SQLite's online backup API gives a consistent database; it does not make separate blob copying atomic with that snapshot. Do not raw-copy a live database while ignoring its WAL.

In a quiesced, approved private location, use `sqlite3.Connection.backup` to a fresh destination and run `PRAGMA integrity_check` there. Preserve the matching content tree, ownership and restrictive modes. Verify each complete upload's recorded size/SHA-256 against its `<UUID>.part` blob, reporting aggregate counts rather than private filenames/content. Hash the snapshot manifest and archive through the existing approved encrypted archive workflow. No new storage provider or paid service is implied.

Restore into a new isolated state directory. Verify integrity, file hashes, source/schema compatibility and configuration bindings before exposing it. Apply the current expiry policy before allowing access, so restoring an old backup cannot revive expired content or invitations. Keep the previous state untouched until the owner accepts the restore.

The earlier backend restart/durability tests are valid within their stated scope. A packaged deployment backup/restore drill for the final candidate remains **NOT RUN** until the integration owner performs and records it.

An additional **isolated fixture snapshot → restore test passed** on 2026-12-13 UTC: see [the exact receipt](../tests/server/evidence/backup-restore-1797120955984464214.json) and [test source](../tests/server/test_backup_restore.py). It used a 135,168-byte SQLite database with a 32,992-byte WAL and matching synthetic blobs; the observed entire fixture footprint stayed below 1 MiB. It verified that the WAL commit was included, integrity/foreign keys/schema and copy hashes matched, scoped membership/presenter/chat/notes survived, complete blobs retained integrity, a partial upload resumed, unshared content remained private, and current-clock expiry/cleanup applied after restore. The temporary fixture was removed. No active broker, real account, production database, network port or archive provider was used. This test does not close the packaged deployment/rollback gate above.

**Authorization after an old restore remains a separate gate.** An older snapshot can contain a session, invitation or membership state that was revoked or consumed after that snapshot was captured. Database integrity and expiry checks cannot reconstruct those newer decisions. Before any restored state serves users, the canonical identity owner must provide the current authorization state or approve explicit invalidation and reauthorization of restored sessions/invitations. Clearing API sessions also does not revoke already issued self-hosted LiveKit JWTs. No production revocation recovery mechanism is implemented or validated by this fixture test.


## 9. Observability and measured baselines

No metrics collector or new port is installed by this directory. Use existing authorized observation tools against recorded owned PIDs.

Capture request latency and safe error classes, room/member counts in aggregate, invitation/admission failures, join and actual first-media observations, reconnect time, study snapshot latency, transfer duration/retries/hash failures, chat mutation delivery, and expired-content cleanup counts. Avoid collecting private libraries, room contents or bearer data.

Record server CPU/RSS, available disk, blob/SQLite size, network bytes and concurrent work with timestamps. Separate browser-driver resource use from SFU use. An idle point, a short successful sample or process-wide CPU does not establish sustained room capacity.

The accepted 2/5 waves and the later full Chromium ten-person wave are approximately five-second forwarding samples. The ten-person comparison passed 90 directed audio and 90 video paths; its 5.336-second sample received 1,694,212 bytes, decoded 2,482 video frames and received 18,293,760 audio samples. Maximum join was 1,108 ms and full reconnect plus restoration was 4,812 ms. LiveKit consumed 9.57 CPU-seconds over the 37.502-second observation, with peak RSS 213,600 KiB. Browser lifetime CPU is a lower bound and summed RSS includes shared pages. The original headless-shell ten-person failure remains unresolved as a causal diagnosis, and its missing failure-path CPU/RSS was not reconstructed. These are measured local observations, not sustained room capacity or production SLOs. Public networks, mobile radio, battery, cost and physical devices remain unmeasured. See the media summary for exact conditions and all limits.

The current broker health endpoint is not a Prometheus endpoint. Enabling any LiveKit metrics listener, dashboard or external alert delivery is a separate owner-approved infrastructure action.

## 10. Rollback

Keep the previous accepted code package, its receipt, exact environment configuration, and a restorable matching state snapshot. Before a transition, record which owned web/broker processes and bindings are current.

On failed readiness, missing worker/static assets, proxy/origin failure, corrupted transfer, authorization regression or unaccepted functional gate, stop the candidate transition. The integration owner can restore the previous accepted process/package/configuration at the same approved bindings. Never claim rollback success until readiness and the relevant retained-state checks pass.

Do not point old code at a new incompatible schema. Restore a compatible snapshot into a new private state directory if required; preserve the failed candidate and its evidence. Any approved ingress change must have its own owner-recorded rollback, but this runbook changes no ingress.

## 11. Upstream updates and licenses

Follow [UPSTREAM.md](../docs/UPSTREAM.md), [upstream.lock.json](../upstream.lock.json), [dependency inventory](../docs/dependency-inventory.json), [pnpm-lock.yaml](../pnpm-lock.yaml) and [broker provenance](../server/UPSTREAM.json).

The current pristine Meet pin is commit `489508e43b4a8fb6bce1137b48cd029e20d940b8`, tree `a22afb6589fa6a1de0ac8920b01638aaeac51114`. The existing verifier checks commit, tree, clean status and recorded file hashes. Do not edit upstream source, reformat it, or patch it to implement iTorah behavior.

For an update, the integration owner selects an official released candidate in a separate coordinated checkout, reviews changelog/security notices and license changes, and updates the explicit pin/lock/inventory together. Preserve iTorah changes in downstream packages. Run compatibility gates for changed interfaces: build/runtime assets, prejoin/media consent, room/token APIs, chat/study contracts and relevant Swift/native behavior. Retain the previous pin and package for rollback. A genuine upstream fix is managed separately and explicitly.

No Git operation, dependency update or upstream change was performed to create these files.

## 12. Release receipt

Use `release-evidence.example.json` as an empty record structure, not as proof. Fill exact source/tree/package hashes, runtime versions, each gate's real status/evidence, approved owner, resource observations, state backup and rollback results. Leave unavailable measurements null and unfinished gates open.

Release requires the canonical identity and revocation decisions, approved public entrypoint, representative public/native acceptance, required physical-device evidence, and distribution-owner handoff. Local staging success alone cannot close those gates.
