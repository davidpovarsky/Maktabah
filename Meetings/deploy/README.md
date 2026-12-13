# iTorah Meetings — scoped staging operations and release handoff

This directory contains a strict local web-candidate packager, a finite execution-copy acceptance driver, configuration examples and operations guidance. These tools do not install a service, change routing, create an account, start a scheduler or authorize public deployment.

The working system is the existing Maktabah integration, the original iTorahCommunicationKit invitation broker, pristine pinned LiveKit Meet, and separate iTorah packages. `private-staging` is a restricted development mode; it is **not canonical customer identity** and must not be presented as production authorization.

## 1. Current acceptance and owners

| Area | Current evidence / open gate |
| --- | --- |
| Backend | 58 unique methods covered: 57 passed in the full run; the remaining fixture method passed after correcting its invitation-count assumption. No claim of a single 58-PASS rerun. Normal canonical end-before-RTC passed against the corrected broker. All raw failures remain retained. |
| Contracts | Prior 99 TypeScript contract/reducer/bridge tests PASS on unchanged core; 12 new local-ACK/navigation tests PASS in a separate run. Shared Swift/TypeScript fixtures remain unchanged. |
| Media | Normal-mode LiveKit 2/5 participant waves PASS. One coordinated full Chromium 10-participant comparison also PASS, with 90 directed audio and 90 video paths. The earlier failed headless-shell run is retained. All are short loopback generated-media samples. |
| Native SDK | Full compiled suite: 50 PASS / 4 deliberately skipped RTC fixture tests. After the explicit-self correction, all 14 affected chat tests passed again without warnings. |
| Native SDK ↔ web | Final source46df31d / Mac web yOSIiR_Cr5JoZ-zJ5pMiO: seven browser scenarios and one native XCTest PASS (10.674s); all 26 unchanged compiled native inputs verified. Exact local file opened with zero transfers. No full Otzaria, native SwiftUI rendering or physical-device acceptance. |
| Web interaction | Build410485 passed seven scoped room/study/chat gates in WebKit and seven in Chromium after the local-scroll/late-ACK/theme fixes. No receiver echo or media permission requests. Firefox local ICE remains FAIL. Earlier content/lifecycle/focus/color evidence retains its build scope; original 42 PASS / 66 FAIL baseline is preserved, not relabeled 108/108. PDF/image asynchronous-layout scroll restoration remains pending. |
| Canonical identity | Services owner handoff for issuer, account/tenant mapping, consent, invitations and revocation remains open. |
| RTC revocation | Immediate durable denial of already-issued self-hosted RTC JWTs is not accepted. |
| Public/native | Internet/TURN, original Otzaria reader integration, physical iPad/iPhone and full release acceptance remain open. |
| Web packaging | Build410485 candidate manifesta5e3b4e7: assembly/strict verification and corrected execution-copy acceptance PASS. Three new HTTP requests;43 HTTP/41 hashes/16 fonts from the first fresh run marked REUSED only after equality of2,448 web entries. Exact seven derived cache additions, no original changes/removals, candidate unchanged and cleanup PASS. Initial ACL-mode FAIL and all older results remain historical. |
| Included license obligations | 182 unique notice bodies retained. Exact bundled next/env attribution is resolved; two sharp/libvips source/transitive/per-file obligations and client-only attribution remain three included open distribution rows. |
| Native distribution | Existing reader/SDK owners and Eitan/Codex retain build, signing, upload, Apple processing and TestFlight ownership. |

See [the exact end-room/58-method review](../docs/evidence/backend/END_ROOM_REVIEW_20261213.md), [media evidence](../tests/server/media-acceptance-summary.md), [native/browser acceptance](../tests/native-web/evidence/20261213-final-ui/README.md), and [production authorization handoff](../server/PRODUCTION_AUTHORIZATION_GATE.md). Evidence records each exact source hash and build; results are not silently assigned to later source changes.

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

The finite stack is described in `tests/e2e/local-stack.py`. All four owned processes were stopped on 2026-12-13 at 03:55 UTC; independent readback found all PIDs absent and all six listed ports free. The process receipt is retained privately as `.runtime/acceptance/closed-processes.json`. The existing room authority/database was preserved at16/16 issued rooms in its current window; this is not permission to reset or replace that authority. See [cleanup](../docs/evidence/infrastructure/owned-gcp-cleanup-20261213.json) and [independent readback](../docs/evidence/infrastructure/owned-gcp-cleanup-readback-20261213.json). A future owned launch requires coordinated capacity and source gates; never infer ownership from a process name.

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

## 4. Build binding and web candidate packaging

Only the coordinated build owner selects dependency or build changes. Reuse accepted tests when their source, inputs and scope match. The build command runs the pristine-upstream verifier. The accepted Linux web build is source `a789ec61873b3dd610510779d64c23de2fc6526f`, build410485, BUILD_ID `1FesgjSldpo35fyoQir3y`; its immutable source/artifact receipts are in [final410485](../docs/evidence/build/final410485/). The final native/browser Mac build has its own ID and evidence, not the same compiled artifact.

Use [package-candidate.py and CANDIDATE.md](CANDIDATE.md) for the exact capture, assemble and verify commands. Capture binds the successful build's three JSON receipts to complete standalone/static/public inventories, including explicit absence of a public directory. Assembly preserves the full traced Next tree and internal relative symlinks, adds the same build's static assets and frozen notices, and refuses changed inputs or an existing destination.

The current package is **web-only**. The broker remains a separately owned source/service artifact; the web packager does not package the broker's private configuration, database, content storage or an account system.

The latest assembled local candidate is:

- Manifest SHA-256: `a5e3b4e73ee110c1cc64cbdd74b544bc79ed01febb568dd88a06fc76a7a941fb`.
- Payload inventory SHA-256: `41489d3108fbdf67122325c7a89822f84c9c5fb766864c8f87ee7d406c0fc69d`.
- 2,139 regular files, 26 symbolic links, 90,785,729 regular-file bytes.
- [Assembly](../docs/evidence/packaging/final410485/assembly.json), [fresh raw runtime FAIL](../docs/evidence/packaging/final410485/runtime/result.json) and [exact ACL-mode diagnosis](../docs/evidence/packaging/final410485/cache-mode-diagnosis.json). One corrected targeted run passed: [raw PASS](../docs/evidence/packaging/final410485/runtime-reuse/result.json), SHA-256 `e52afce13c69458ab542a084bcb459b52517c4307d7b73df224cd5820ea0455b`.

**Do not launch Next from the checksum-bound candidate.** An observed first run wrote seven legitimate home route-cache entries into its own directory and correctly failed strict post-verification. The failed candidate and raw result remain preserved. The corrected driver copies only the web subtree into a fresh private execution directory with distinct regular-file inodes, verifies every original byte/mode/link, and starts Next there. It verifies the unchanged original candidate again afterward. This is checksum binding, not digital signing or filesystem write-protection.

Historical build358653 acceptance made exactly three new requests: home twice and the fixed PDF worker once. The earlier 42 HTTP responses, 41 asset-body hashes and 16 font responses are marked REUSED_SCOPED_PASS only after equality of all 2,448 web inventory entries. Original FAIL is not relabeled. Exactly seven reviewed cache additions occurred in the execution copy; no original entry changed or disappeared. The owned process exited. Both normal and reusable bind results and actually observed TCP states are retained.

The new410485 first fresh run made43 HTTP requests, with41 asset hashes and16 font responses verified. Its only overall failure was the harness's cache-mode prediction: all seven paths/types/body hashes matched, while inherited default ACL produced modes02775/0664 instead of the umask-only prediction02755/0644. The exact raw result and private failed execution are retained. The reviewed correction derives the seed, serialized metadata and ACL-based modes before launch, in both fresh and strict-reuse modes; no candidate/permission repair is allowed.

The corrected410485 run made exactly three new HTTP requests, with one newly rechecked PDF-worker hash and zero new font requests.43 prior HTTP responses,41 asset hashes and16 font responses were explicitly REUSED, not counted anew. The prelaunch ACL/seed plan matched the exact seven post-run additions; no original entry changed or disappeared. Candidate verification and owned cleanup passed. Neither TCP rows nor TIME_WAIT were observed in that final run; both immediate bind probes succeeded. The acceptance driver is `d3e9c34cc2e9aeb3151db9277018225d0626c369509d6b86f6c21bb31c5bfdd9`.

The embedded candidate manifest stays at its original `runtimeAcceptance: NOT RUN`; acceptance is an external, hash-bound receipt. Do not mutate a sealed receipt to insert a later result. Public deployment remains explicitly false.

### PDF worker

The accepted fixed route `/pdf-worker` serves 2,248,830 bytes of JavaScript with SHA-256 `43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9`. Its exact response was rechecked in the corrected execution-copy acceptance. Source-reader PDF rendering, search and navigation are separate [content acceptance](../docs/evidence/ui/content-acceptance.json), using a small two-page fixture.

## 5. Foreground staging launch examples

Do not execute these alongside an already-owned instance. The integration owner coordinates stopping/replacing only their own process after preserving its receipt.

Broker, from the exact separately accepted source checkout selected by its owner, using its protected existing state directory. MEETINGS_SERVER_SOURCE names that source directory; the web-only candidate has no server directory:

```sh
python3 "$MEETINGS_SERVER_SOURCE/server/broker.py"   --db "$MEETINGS_PRIVATE_STATE/meetings.sqlite3"   serve --config "$MEETINGS_PRIVATE_STATE/broker.json"   --storage "$MEETINGS_PRIVATE_STATE/content" --port 4318
```

Standalone web, only from the separately verified private execution copy:

```sh
env NODE_ENV=production HOSTNAME=127.0.0.1 PORT=4317   MEETINGS_BROKER_ORIGIN=http://127.0.0.1:4318   MEETINGS_WEB_ORIGIN=http://127.0.0.1:4317   /usr/local/bin/node "$MEETINGS_EXECUTION_COPY/web/apps/meetings/server.js"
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
python3 "$MEETINGS_SERVER_SOURCE/server/broker.py"   --db "$MEETINGS_PRIVATE_STATE/meetings.sqlite3"   cleanup --config "$MEETINGS_PRIVATE_STATE/broker.json"   --storage "$MEETINGS_PRIVATE_STATE/content"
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

The operations guidance does not authorize a Git operation, dependency update or upstream change. The exact source/evidence publications are recorded separately in the engineering handoff.

## 12. Release receipt

Use `release-evidence.example.json` as an empty record structure, not as proof. Fill exact source/tree/package hashes, runtime versions, each gate's real status/evidence, approved owner, resource observations, state backup and rollback results. Leave unavailable measurements null and unfinished gates open.

Release requires the canonical identity and revocation decisions, approved public entrypoint, representative public/native acceptance, required physical-device evidence, and distribution-owner handoff. Local staging success alone cannot close those gates.

## 13. Canonical reader/document source intake

At03:44 and03:52 UTC, Ariel/Reut and Maya delivered the original Reader and document/consent source maps in the existing Meetings Asana task. Orly acknowledged both at03:57. The received map identifies filePath-based work keys, resolveBook, SourceAnchor provenance and current-observation checks, original navigation/scene fences, and exact UTF-8/UTF-16 representation. Source title or sourceName must not stand in for an edition identifier. The document bridge retains original metadata and live consent; it does not grant a shared writer.

Canonical edition/exporter/version and rights decisions, the actual native follow/private-state adapter, a coherent shared document writer/receipt and production identity remain open. These maps are source intake, not full-app/native/physical acceptance. LinkedSource changes stay with Reut/Ariel; document/annotation integration stays with Maya; Eitan/Codex retain app build and release ownership. Meetings must not delay their existing app candidate.
