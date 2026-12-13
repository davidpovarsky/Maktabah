# Local candidate packaging and rollback

`package-candidate.py` assembles the existing accepted Next build into a **new local review directory**. It does not build, install packages, start processes, deploy, change ingress or authorize public release. The original standalone tree and every traced dependency remain intact.

**Current validation: source and Python syntax only.** Assembly and loopback HTTP acceptance must wait for the new Share/focus/tiles build, its frozen evidence and the integration owner's explicit assembly boundary. Build339531 is historical evidence for the packaging gap; it is not the input selected for this next candidate.

The existing [staging runbook](README.md) remains the authority for the owned service topology, canonical identity gates and release owners. This document adds the candidate packaging mechanism; it does not change those decisions.

## Package contents

The candidate has the following layout:

```text
web/                                  Complete original .next/standalone tree
web/apps/meetings/.next/static/        Static tree from that same .next build
web/apps/meetings/public/              Original public tree, when present
THIRD_PARTY_NOTICES.txt                Frozen verbatim notice aggregate
provenance/licenses/                  Notice manifest and all retained sources
provenance/source/                    Package/lock/upstream/dependency metadata
provenance/build/                     Source receipts, artifact binding and traces
provenance/tools/package-candidate.py  Exact packager source
candidate-manifest.json               Build, source, payload and license-gate record
CANDIDATE_READY.json                  Manifest hash; local assembly status only
```

The generated payload inventory records every regular file's size, SHA-256 and mode, all directories and all relative symbolic links. Its canonical digest is a file-inventory digest, not a tarball digest. Timestamps are excluded. The two control files are excluded from the payload to avoid a self-referential hash; the ready marker binds the exact manifest bytes.

The complete notice-source directory includes historical before/after evidence. Each historical report retains its original build scope. Copying a report into this package does not turn an older acceptance result into acceptance for the new build.

## Refusal conditions

The packager requires matching `BUILD_ID` files in the current `.next` and its standalone copy, bound to the build-owner artifact receipt. A CLI build ID alone is insufficient. It accepts only an evidence directory under `docs/evidence/build` containing:

- `next-build-result.json` with `returncode: 0`, `sourceUnchanged: true` and `pristineUpstream: true`.
- `build-source.json` and `build-source-after.json` containing the same source/dependency snapshot.
- Source-file and installed dependency metadata hashes that still match the accepted snapshot. The only parent-relative source metadata allowed is the known repository `.gitmodules` hash.
- `build-artifact.json`, captured by the build owner at that completed build's frozen boundary, binding the actual Build ID, build PID/evidence directory, exact hashes of those three receipts, and full standalone/static/public inventories. The public root's presence or absence is explicit.

It refuses a missing or empty static tree, an absent or mismatched PDF worker, mismatched notice/version inputs, a changed build/source/input during copying, or a destination that already exists. Its explicit destination parent must already be a real directory; the script does not invent a release location or create parent directories elsewhere.

All copied tree links must be relative, resolve to an existing target inside their source tree, and remain inside the final candidate. Absolute, escaping, dangling or circular links fail the operation. Links are preserved rather than followed into an external dependency tree. Devices, sockets, FIFOs, setuid directories, setuid/setgid regular files, `.git`, `.runtime`, environment files, private-key files and database/WAL files are refused. Directory setgid for group inheritance is accepted and its mode is retained; it is not treated as executable privilege. No input mode or owner is changed. The new candidate's outer directory must have no group/other access. A refusal is not permission to remove a dependency or weaken a check.

Identical overlapping files from an already-populated standalone/static tree may be reused. Conflicting bytes or link targets fail rather than overwrite. Nothing is deleted, pruned or repaired automatically.

These checks are packaging safeguards, not a general secret scanner or a substitute for the existing source/security review. No runtime configuration, account, invitation, bearer credential, database or private room content belongs in the candidate.

## Build-owner artifact capture

The build owner performs this step once after a successful build and preservation of its three source/result JSON receipts, before any artifact mutation or packaging. The packager does not manufacture a build receipt retrospectively during assembly. Do not run this for the historical build339531 to imply that its old source-only receipt already had artifact binding.

```sh
python3 deploy/package-candidate.py capture-build \
  --expected-build-id NEW_ACCEPTED_BUILD_ID \
  --build-evidence docs/evidence/build/finalBUILD_PID \
  --build-pid BUILD_PID
```

This read-only artifact inspection writes only a new `build-artifact.json` in the selected build-evidence directory. It refuses to replace an existing receipt. The process PID must match that directory's `final<PID>` name. The accepted source/result receipts, both current Build ID files and two consecutive complete artifact snapshots must agree before the receipt is written.

The schema is `schemaVersion: 1`, `kind: itorah-meetings-build-artifact`. `buildInvocation` records the PID and evidence directory; `buildReceiptHashes` records the three exact JSON hashes. Each named `roots.standalone`, `roots.static` and `roots.public` record includes its fixed source path, `present`, root kind/mode, numeric `rootGroupID`, all path-sorted entries and `inventorySHA256`. Source group ownership is recorded as provenance; the packager does not change source ownership or run chown. The digest is compact JSON with sorted keys, UTF-8 and one trailing LF. A missing public directory is recorded explicitly as `present: false`, `rootKind: absent`, `rootMode: null`, `rootGroupID: null` and an empty entry list. This prevents a public directory added after capture from being silently packaged.

`artifactBindingSHA256` binds the invocation, Build ID, receipt hashes and root inventories together. Capture records the actual packager-source SHA-256 and time. This is an owner-produced audit receipt with checksum binding, not a digital signature or public-release approval.

Assembly requires this exact receipt and compares all three current roots with it before and after copying. A different artifact with the same CLI ID, a different build receipt, a missing/added public root, changed asset bytes or changed links is refused. The candidate verifier also checks the copied artifact receipt against the packaged source receipts and verifies that all original standalone entries and exact static/public inventories are retained.

## Coordinated assembly

The integration owner first selects the newly completed build and its evidence directory, verifies the freeze boundary, and creates or selects an approved existing local candidate parent. Use a fresh child name. Leave the active release and service ports alone.

The placeholders below are intentional. Do not run them for an older build while the new build is pending:

```sh
python3 deploy/package-candidate.py assemble \
  --expected-build-id NEW_ACCEPTED_BUILD_ID \
  --build-evidence docs/evidence/build/NEW_ACCEPTED_EVIDENCE_DIRECTORY \
  --candidate /ABSOLUTE/EXISTING/APPROVED/PARENT/NEW_CANDIDATE_NAME
```

The command needs only Python 3.12, the existing read-only git command, and the already-built inputs. It performs no network access or package installation. Source and dependency snapshots are rechecked after copying. It also checks every copied byte against its source inventory and verifies the completed candidate before reporting success.

Successful output identifies the candidate, build ID, manifest SHA-256, canonical payload inventory SHA-256 and file counts. `publicDeploymentApproved` remains `false` and `runtimeAcceptance` remains `NOT RUN`. Assembly does not close any license, identity, public-network, native/physical-device or distribution-owner gate.

The manifest recalculates which of the frozen artifact-review packages have files in this candidate. It retains all review rows and their obligations. The preceding standalone audit found four included rows: both sharp-libvips platform variants, `@next/env`, and `client-only`. Their open reviews are not cleared by adding notice files. If the actual new artifact differs, its recorded inclusion result must be reviewed on its own evidence.

## Read-only integrity check

```sh
python3 deploy/package-candidate.py verify \
  --candidate /ABSOLUTE/EXISTING/APPROVED/PARENT/NEW_CANDIDATE_NAME
```

This checks the manifest/ready binding, exact payload entries and byte hashes, symlink boundaries, copied build ID and worker hash. Added files, changed bytes, changed link targets or a failure receipt invalidate verification. Run the verifier against an inactive candidate before launch and again at the accepted handoff boundary. If runtime behavior creates cache files, preserve and explain that observation rather than removing files to make the verifier pass.

Acceptance receipts belong outside the immutable candidate and must cite its manifest/payload hashes. Do not edit the candidate manifest to replace `NOT RUN` with an unsupported `PASS`; record actual acceptance separately.

## Later isolated loopback acceptance

This stage has **not run** as part of preparing the packager. The integration owner chooses an unused loopback port distinct from the owned frontend port and records the exact candidate path, process identity, start time and environment. Do not launch a second process on an occupied port or take ownership based on a process name.

After that boundary, the foreground launch form is:

```sh
cd /ABSOLUTE/EXISTING/APPROVED/PARENT/NEW_CANDIDATE_NAME/web
env NODE_ENV=production HOSTNAME=127.0.0.1 \
  PORT="${MEETINGS_REVIEW_PORT:?owner-selected unused port required}" \
  MEETINGS_WEB_ORIGIN="http://127.0.0.1:${MEETINGS_REVIEW_PORT}" \
  MEETINGS_BROKER_ORIGIN="${MEETINGS_BROKER_ORIGIN:?existing approved origin required}" \
  /usr/local/bin/node apps/meetings/server.js
```

Record a bounded readiness result. The isolated packaging gate must then obtain the home HTML, request every same-origin script/stylesheet/preload asset linked by that HTML, follow stylesheet asset references such as fonts/images, and verify successful responses against the packaged files. Also fetch `/pdf-worker`, check its JavaScript content type, and compare its exact response size/SHA-256 with the candidate's recorded PDF worker. Keep the selected HTTP origin and any local URL resolution explicit; no external fetch or wildcard-origin relaxation is part of this gate.

The gate uses no invitation, room, chat, media, camera/microphone permission or bearer credential. It does not call the broker or redeem anything. It does not replace the previously accepted room/media tests or create a public-network or physical-device claim. The separate loopback receipt must state what was actually requested and verified, and bind those results to this candidate manifest.

## Failure and rollback

If assembly fails before destination creation, no candidate is written. If it fails afterward, the new incomplete directory is retained and a safe `CANDIDATE_FAILURE.json` is written when possible. A missing/invalid ready marker or any failure receipt means the candidate must not be used. Keep the failed directory and evidence for the integration owner; the packager never deletes or overwrites it. A corrected attempt uses a new candidate name.

Packaging itself leaves the prior release and running services untouched. If later loopback acceptance fails, stop only the exact review process started for this candidate, using its recorded PID/start-time ownership. Preserve its diagnostic receipt. The prior active package remains available and needs no routing or state restoration because this acceptance does not change ingress, a database or an active deployment.

If a separately approved later release transition occurs, the existing runbook's owner-controlled rollback applies. Do not infer that this local candidate operation authorizes a transition, process takeover, DNS/firewall change, signing, upload or public release. A rollback success is recorded only after the owner actually verifies the restored service.
