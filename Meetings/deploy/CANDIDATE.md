# Local candidate packaging and rollback

`package-candidate.py` assembles the existing accepted Next build into a **new local review directory**. It does not build, install packages, start processes, deploy, change ingress or authorize public release. The original standalone tree and every traced dependency remain intact.

**Current observed validation:** build358653 (`MjVIBoNvwi3t5QJLTngEJ`) has a build-owner artifact receipt. The local candidate `web-final358653-notices2-20261213`, containing the reviewed notice collection, passed [assembly and separate strict verification](../docs/evidence/packaging/final358653-notices2/assembly.json), followed by [actual execution-copy acceptance](../docs/evidence/packaging/final358653-notices2/runtime/result.json). Its manifest SHA-256 is `76e296d9fc596f75a50ff1526746ff81f97a7aca30657c3287812c56c2af3a1a`. The run made exactly three new HTTP requests: home twice and the PDF worker. The earlier 42 HTTP responses, 41 asset hashes and 16 font responses were recorded separately as reused evidence after equality of all 2,448 web payload entries. The candidate's strict verification passed before copying, after copying and after runtime. Only the private execution copy acquired the exact seven observed home-cache entries; no original entry changed or disappeared.

[Cleanup confirmation](../docs/evidence/packaging/final358653-notices2/runtime/cleanup-confirmation.json) records the owned process absent and no listener on port 4326. The corrected run actually observed TIME_WAIT: ordinary bind failed temporarily, while the separate reusable bind succeeded. The first candidate's [raw overall FAIL](../docs/evidence/packaging/final358653/runtime/result.json), seven-entry diff and later cleanup evidence remain unchanged. Its previously observed asset sub-result remains PASS; the old overall failure has not been relabeled. Build339531 remains historical packaging-gap evidence.

**Acceptance is external evidence.** The new candidate's original manifest deliberately retains `runtimeAcceptance: NOT RUN`; it was not rewritten after runtime. The hash-bound external receipts above record the actual acceptance. `publicDeploymentApproved` remains false, and the included sharp/libvips and `client-only` distribution gates remain open. The reviewed acceptance-source SHA-256 is `6a2851f2d63e30c4a8a8e928be00d09c9ef832b079365fbb27ef4e423c898583`; the pre-acceptance documentation SHA-256 `852db70642d11258c767a9662193bae80d9235b9e794f68abf5dd7b2313456f3` and its exact text are retained with the [handoff evidence](../docs/evidence/packaging/final358653-notices2/REVIEW.md).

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

The manifest recalculates which frozen artifact-review packages have files in this candidate. It retains all review rows and their obligations. The historical standalone audit found four included rows: both sharp-libvips variants, `@next/env`, and `client-only`. The later exact `@next/env` bundle review retained its two observed bundled inputs. The sharp collection now adds 36 original texts while leaving effective transitive/per-file notices and corresponding-source requirements open; `client-only` remains unresolved. Each new candidate records its actual notice snapshot and included open rows. None of these local packaging steps grants public-distribution approval.

## Read-only integrity check

```sh
python3 deploy/package-candidate.py verify \
  --candidate /ABSOLUTE/EXISTING/APPROVED/PARENT/NEW_CANDIDATE_NAME
```

This checks the manifest/ready binding, exact payload entries and byte hashes, symlink boundaries, copied build ID and worker hash. Added files, changed bytes, changed link targets or a failure receipt invalidate verification. Run the verifier against an inactive candidate before launch and again at the accepted handoff boundary. If runtime behavior creates cache files, preserve and explain that observation rather than removing files to make the verifier pass.

Acceptance receipts belong outside the immutable candidate and must cite its manifest/payload hashes. Do not edit the candidate manifest to replace `NOT RUN` with an unsupported `PASS`; record actual acceptance separately.

## Isolated execution-copy acceptance

Do not start Next inside the checksum-bound candidate. The observed official Next implementation promotes the home build seed into `web/apps/meetings/.next/server/route-cache`: four directories and `index.html`, `index.meta`, and `index.rsc`. The old run added exactly these seven entries and changed or removed none of the original entries. This legitimate runtime cache still invalidates the strict candidate inventory. The verifier remains unchanged; it does not ignore cache or rewrite a manifest to make a changed candidate pass.

`accept-candidate.py` creates a fresh web-only execution copy under an owner-selected existing private parent. The new outer directory is private; internal relative symlinks and original modes are preserved. Every source link must also remain within the web subtree. Regular files are copied to distinct inodes, never hardlinked to the candidate. The complete copied inventory must equal the candidate's web entries before Node starts. Neither the source candidate nor the first failed candidate receives chmod, chown, deletion or repair.

The integration owner supplies a new candidate, new execution-copy path, new evidence directory and unused loopback port. The placeholders are deliberate; this command is not permission to choose a public deployment or an existing process:

```sh
python3 deploy/accept-candidate.py \
  --candidate /ABSOLUTE/APPROVED/PARENT/NEW_CANDIDATE \
  --manifest-sha256 EXACT_NEW_CANDIDATE_MANIFEST_SHA256 \
  --execution-copy /ABSOLUTE/APPROVED/PRIVATE/PARENT/NEW_EXECUTION_COPY \
  --port OWNER_SELECTED_UNUSED_LOOPBACK_PORT \
  --receipt-directory /ABSOLUTE/MEETINGS/docs/evidence/packaging/NEW_RECEIPT \
  --reuse-assets-receipt /ABSOLUTE/MEETINGS/docs/evidence/packaging/final358653/runtime/result.json \
  --reuse-assets-sha256 ee73e628be879863d183e3836929e3a4a4472df758d23d4338e63188d9d66acc \
  --cache-diff-receipt /ABSOLUTE/MEETINGS/docs/evidence/packaging/final358653/runtime/post-runtime-diff.json \
  --cache-diff-sha256 5ea48673184ce347d6b3ecf1e4e8592e940f1d0261f5df23784aa00880d92081
```

The driver loads the exact unchanged packager source retained in the candidate for strict verification. Before launch it verifies the candidate, copies and hashes the execution view, verifies all copied regular-file inodes are distinct, and verifies the candidate again. Node starts only from the execution copy with minimal loopback configuration. The process's PID, `/proc` start ticks and owned listening socket are recorded before any HTTP request. No credential is inherited in its explicit environment.

### Exact scope of reused evidence

The prior raw runtime receipt still says overall `FAIL` and scoped asset `PASS`. Reuse requires its exact SHA-256, its original manifest/payload binding, the same Build ID, and **100% equality of every web payload entry** between the old and new candidate manifests: file sizes/hashes/modes, directory modes and symlink targets. The PDF worker descriptor must match as well. The driver individually checks the prior successful asset records against that unchanged inventory and verifies coverage of all 40 static files and the worker. It does not call the old mutated candidate's inventory valid.

Those 42 previous HTTP responses, 41 previous asset hashes and 16 previous font responses are recorded as `REUSED_SCOPED_PASS`, separately from all new measurements. A notice-only change can qualify for reuse; any web payload difference refuses reuse rather than silently rerunning or relabeling old tests.

The new HTTP scope is exactly **home twice and `/pdf-worker` once**. The driver checks that the home bytes and linked asset references match the previous same-build seed, that the repeated home bytes remain identical, and that the worker response matches its exact size, SHA-256 and JavaScript MIME type. It does not request static assets again or count prior work as newly performed. Any redirect or route outside these two fixed paths is refused.

### Post-runtime integrity and cleanup

After stopping only the recorded owned process, the driver scans the execution view. Every original entry must still be present and unchanged. Its added entries must match the exact seven recorded home-cache entries, including paths, types, modes, sizes and file hashes. The separate `execution-post-runtime-diff.json` preserves the actual result. Other added files, altered code, removed files or unexpected symlinks fail acceptance; the execution view and evidence are retained.

The strict verifier then checks the entire original candidate again, even when an earlier acceptance step failed. Both original control-file bytes must remain unchanged. In this document, the sealed candidate is checksum-bound and monitored for changes; no digital signature or filesystem write-protection claim is implied.

Cleanup records the process identity's absence, all observed TCP states for the selected port, listener absence, a normal bind probe and a separate `SO_REUSEADDR` bind probe. A failed ordinary bind is not described as TIME_WAIT unless that state was actually observed. Cleanup requires the owned process to be gone, no listener and a successful reusable bind. Each diagnostic bind closes immediately and never listens. The original first-run bind failure and later confirmation remain historical evidence.

All receipts are outside both the candidate and execution copy. The gate uses no invitation, room, chat, media, camera/microphone permission, bearer credential or broker call. It makes no new UI, browser-engine, physical-device, public-network or release-approval claim.

## Failure and rollback

If assembly fails before destination creation, no candidate is written. If it fails afterward, the new incomplete directory is retained and a safe `CANDIDATE_FAILURE.json` is written when possible. A missing/invalid ready marker or any failure receipt means the candidate must not be used. Keep the failed directory and evidence for the integration owner; the packager never deletes or overwrites it. A corrected attempt uses a new candidate name.

Packaging itself leaves the prior release and running services untouched. If later loopback acceptance fails, stop only the exact review process started for this candidate, using its recorded PID/start-time ownership. Preserve its diagnostic receipt. The prior active package remains available and needs no routing or state restoration because this acceptance does not change ingress, a database or an active deployment.

If a separately approved later release transition occurs, the existing runbook's owner-controlled rollback applies. Do not infer that this local candidate operation authorizes a transition, process takeover, DNS/firewall change, signing, upload or public release. A rollback success is recorded only after the owner actually verifies the restored service.
