# Build 410485 packaging and bounded runtime acceptance

## Current observed outcome

The new local candidate was assembled and independently verified. The first full HTTP run retained a raw **FAIL** because its expected cache permission modes ignored an inherited default ACL. Its scoped asset checks passed. After a reviewed driver correction, one separately authorized targeted run passed, using a new private execution copy and reusing only the already verified asset results.

The passing run made **three new HTTP requests**: home twice and the fixed PDF worker once. It recorded **43 prior HTTP responses, 41 prior asset hashes and 16 prior font responses as REUSED**, never as new requests. It made no broker, room or media request. This is local packaging/HTTP/cache/integrity acceptance, not browser UI, physical-device, media-interoperability or public-internet acceptance.

## Candidate and source binding

- Build invocation: `410485`; BUILD_ID: `1FesgjSldpo35fyoQir3y`.
- Build/source commit observed throughout execution: `a789ec61873b3dd610510779d64c23de2fc6526f`.
- Build artifact receipt: [build-artifact.json](../../build/final410485/build-artifact.json), SHA-256 `4e59b040e45b75d40e2c485ffd93a1e234fe311806314ad100b7b6458e3b0b72`.
- Candidate: `Meetings/.runtime/release-candidates/web-final410485-20261213`; private outer mode `02700`.
- Candidate manifest SHA-256: `a5e3b4e73ee110c1cc64cbdd74b544bc79ed01febb568dd88a06fc76a7a941fb`.
- Complete payload inventory SHA-256: `41489d3108fbdf67122325c7a89822f84c9c5fb766864c8f87ee7d406c0fc69d`.
- Payload: 2,139 regular files, 26 internal symlinks, 90,785,729 regular-file bytes.
- Packager source remains `5a2a196ae72381ab116838a8236ec44bae779894c81ba9527ba9592cc1284810`.
- Executed acceptance driver: `d3e9c34cc2e9aeb3151db9277018225d0626c369509d6b86f6c21bb31c5bfdd9`.

These are checksum and inventory bindings. No digital signature or publication approval is asserted. Both the original candidate and all earlier candidates were preserved.

## Original full-run failure is preserved

[The original result](runtime/result.json), SHA-256 `9eb07edab4ec30f271eab0b0ab7c07e9ab68453809a9e45404cc5572a31d12f5`, remains **FAIL**. Its `assetAcceptance` is **PASS**, covering 43 actual HTTP responses, all 40 packaged static files and the PDF worker, 41 matching payload hashes and 16 font responses. Both home responses matched the packaged seed. Cleanup and independent candidate verification passed.

Exactly seven route-cache entries were added in the execution copy. All expected paths, types, sizes and content hashes matched, and no original entry changed or disappeared. Only permission modes differed: the driver predicted directories `02755` and files `0644` from umask `022`, while the actual modes were `02775` and `0664`.

The [read-only diagnosis](cache-mode-diagnosis.json) records identical default/access ACL bytes on the candidate server directory, its execution copy and the derived cache. The ACL's group class is controlled by its MASK. With a default ACL, the requested creation mode restricts inherited permissions; umask applies when no default ACL exists. This matches the documented [Linux acl(5) creation and permission-bit mapping](https://man7.org/linux/man-pages/man5/acl.5.html).

No chmod/chown, candidate modification, failed-execution modification or automatic retry was used to change that result. The original execution copy remains at `Meetings/.runtime/release-executions/web-final410485-20261213`.

## Narrow correction and reuse boundary

The driver now validates Linux POSIX ACL xattr v2, fails on malformed/unsupported ACLs or read failures, and treats only ENODATA as absence. It requires byte-identical candidate/copy default ACLs. It derives group permission bits from MASK when present, otherwise GROUP_OBJ; intersects requested file/directory modes; and adds parent setgid only to directories.

Both fresh and reuse modes derive the exact seven cache entries from the current verified Next implementation, home seed, Node timestamp/serialization and ACL before server launch. Reuse also requires equality with the retained exact cache delta and home body. The mode calculation is not a wildcard or a permission exclusion.

Reuse recognizes only two explicit receipt shapes: schema-1 legacy42 or schema-3 fresh43. The fresh43 shape requires two HTTP-200 home rows matching retained home.html and each other, exactly 40 static files plus the worker, 41 unique matching asset hashes, and 16 font responses. Existing manifest/build/full-web equality and private-copy/inode/cleanup checks remain in force.

The [source review evidence](acl-reuse-source/source-validation.json) preserves source snapshots `73ab9392` and `67fb361e`, their diffs, and the final metadata-only wording change. Twenty-one isolated ACL parser/calculation checks passed before that wording change; their functions did not change and the checks were not repeated. They did not create filesystem probes or launch Node, a server or HTTP.

## Actual targeted acceptance

[The new raw result](runtime-reuse/result.json) has SHA-256 `e52afce13c69458ab542a084bcb459b52517c4307d7b73df224cd5820ea0455b` and status **PASS**. The [outer runner result](reuse-runner-result.json) has SHA-256 `e44d00aa2289d5a5fce6469c0444bc9bc5a7f0be558d8d57e94d4f2a8bba8f46` and status **PASS**. Its measured duration was 11.119 seconds within the outer 180-second bound; this is an acceptance-run duration, not a product performance baseline.

| Check | Observed scope and result |
| --- | --- |
| New HTTP | 3 requests passed: two home bodies and one PDF worker |
| New asset SHA | 1 worker hash passed |
| Reused HTTP/assets/fonts | 43 / 41 / 16; original raw overall FAIL retained |
| Reuse binding | All 2,448 web inventory entries identical; digest `3e6b743ab363fbe526a5aea2612c88433bb1d5b8ce5c40ae5410fac69910c14e` |
| Prelaunch current ACL | Candidate/copy raw bytes equal; MASK-based plan derived before launch |
| Cache plan | Exactly 7 entries; all paths, types, modes, sizes and hashes matched |
| Original execution entries | 0 changed, 0 removed |
| Candidate integrity | Verified before copy, after copy and after runtime; independent post-runtime verifier also exit 0 |
| Broker/room/media requests | 0 / 0 / 0 |

The new execution copy is `Meetings/.runtime/release-executions/web-final410485-reuse-20261213`. The [current seed/ACL plan](runtime-reuse/reuse-home-cache-plan.json) has SHA-256 `d7fa0ce2bc3a7b3e07213dbbdeb2676fa01ebee84e0a5c1dc37ba2b904dff2f6`. It matches the retained exact seven-entry delta, SHA-256 `aad425c15e6ab4208201bf1f22642eb726f311a666625aa7b74defd58ce61b5e`, without rewriting that old evidence.

## Cleanup and immutable evidence

The driver stopped its own Node process normally. The outer launcher required exact PID/start identity for any potential cleanup; no extra cleanup signal was needed. The separate [cleanup readback](reuse-cleanup-readback.json), SHA-256 `4616881ec57e1c069d25987ae1e3c1618f3058ef6184b8b69576d1304ca1dc39`, found driver 431878 and Node 431997 absent, no listener or other TCP row on 4327, and both ordinary and reusable binds successful. No TIME_WAIT was observed during this corrected run/readback. The first run's independently recorded TIME_WAIT remains in its original receipts.

[Independent strict verification output](reuse-post-runtime-verify.stdout) retained the original manifest and payload digests and returned exit 0. The candidate manifest's `runtimeAcceptance: NOT RUN` remains its unchanged assembly-time statement; this external runtime receipt documents the subsequent bounded acceptance. `publicDeploymentApproved: false` remains unchanged. Prepared source-review records likewise retain their historical NOT RUN/PREPARED states.

## Retained release limits and evidence hygiene

No deployment, domain, shared service, room cap, broker database, dependency or license change was made. The same 182 retained notice documents accompany the candidate. Three included-package license review entries remain open: the two sharp-libvips platform artifacts and client-only. Their retained source/transitive/copyright/distribution-owner requirements are not cleared by these runtime checks.

The separate `hygiene.json` records the bounded inspection of these new packaging/source-review files and the exact file inventory. This inspection is limited to our evidence; it is not a service scan or a general security certification. No private runtime directories are proposed for commit.

Commit scope is limited to `Meetings/deploy/accept-candidate.py`, `Meetings/docs/evidence/packaging/fresh-assets-source-20261213/`, and `Meetings/docs/evidence/packaging/final410485/`. No files were staged or committed by this worker.
