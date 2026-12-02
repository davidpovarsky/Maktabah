# Independent review: hosted016 CI repair candidate01

## Decision

**ACCEPTED_SOURCE_WITH_DECLARED_LIMITS. No blocking finding in the frozen four-file candidate.**

This is a read-only review of the original CI helpers and the author's focused portable evidence. It permits the root integrator to assess source intake. It does not establish that a new hosted App build, SDK producer, private draft retention, native suite, provider interaction, signing operation or release has succeeded.

SDK Release Verification is the sole repair writer and test executor. OTZ-PRO-03 root owns intermediate intake and App execution; the previously agreed Unified Documents final shared merge/publication ownership remains unchanged.

## Exact source identity

The reviewed branch is `otz/pro03-debug-hosted-ci-repair-20261202`, with immutable base/HEAD `01660f612e88fa2725d52b9b6b5b23937c9a2ba2`. The candidate is staged but was not committed at review time. The source packet is `build/hosted-ci-repair-20261202/candidate-01` in the repair worktree.

- SOURCE.json: 1,143 bytes, SHA-256 `6274bb685195a1fd49482ca3a147d9b2c59ed395edac8e3575ec1676406e737e`.
- SOURCE.diff: 40,662 bytes, SHA-256 `05730f65f610ecf16490d22d29b8e8cf1230b56076e7b0222af1281d5bf84236`.
- The full-index binary staged Git diff is byte-identical to the frozen packet. Exactly four paths are staged and no unstaged diff was present.
- Each existing preimage was independently read from the exact original016 Git object, and each index/current postimage equals its declared hash. The new HQ control has no base path, as expected.

| Path under Scripts/CI | Bytes | Reviewed SHA-256 |
|---|---:|---|
| hq-stage2-focused-apple.py | 80,255 | `67d57cb66397add1ea94d20081b6a5ca824cb376295b7f1dd5b02a197ef31831` |
| retain-runtime27-release-evidence.py | 36,035 | `ec4e5f9e29bb9818ac2628138c01d1a58a9dfdf5ffe3a959e9369de876372bba` |
| test-hq-package-alternates.py | 11,218 | `3538d33d114f5e0f838ec3f5a4a377abf64294d9d74b00b89fced0e84312d31d` |
| test-retain-runtime27-release-evidence.py | 28,316 | `18a13511a43f18817d9d2c6c1d22d7f3ad860427bf8ab66e5e668fd7fa7fb8f0` |

An initial reviewer comparison omitted `--full-index` and produced the same diff with abbreviated index hashes, 40,422 bytes. The original failed equality observation and exact representation comparison are retained. This was a reviewer representation mismatch, not a product or author-control failure.

## Actual failure being addressed

The retained original run is 46851397987, attempt1, source016; the original Debug job is 143356768477. Its full ORIGINAL-JOB.log is 214,322 bytes, SHA-256 `9386c08bf1cdc1fb38743cb2c3d8978b1e6dd2a875c5194b505398f6641d3a80`.

The log shows package resolution followed by permission denial at the SwiftSoup `.git/objects/info/alternates` path under the identical hosted SourcePackages root. No App compiler result followed. The original helper unconditionally rewrote every legacy-prefix alternate, including a byte-canonical path on that same root. That unnecessary write is a concrete source defect.

The original log does not contain the inner Python traceback or file stat/ACL facts. Therefore this review does not identify the precise failing syscall, ownership mode, or agent, and it does not assert that every possible permission denial is solved.

The original retainer performed one POST and then refused immediate uniqueness. The original immediate list count/IDs were not logged. Retained later complete GET evidence at 10:14:21–24 reports one matching private draft, ID466100457, zero assets and zero Actions artifacts. Eventual list visibility is a plausible explanation, not an established historical cause. No reviewer request to GitHub was made.

## HQ alternates: correctness and boundaries

The modified original function is `relocate_verified_package_alternates`, lines784–908.

1. Original verified-archive identity, exact pinned checkout inventory, root containment, no-symlink checks, detached HEAD, object-store placement, no nested alternates, commit-object existence and clean-source postflight remain in force. The fix does not return early merely because the alternate already looks canonical.
2. The alternate is captured as actual bytes. A legacy-prefix alternate requires a write only if those bytes differ from the exact UTF-8 canonical target plus LF. CRLF is correctly distinct from LF; it is not silently equated by universal newline decoding.
3. A canonical no-op does not open the alternate for writing. The same real metadata tuple is captured and checked: device, inode, mode, UID, GID, link count, size, mtime and ctime. Atime is deliberately outside this claim because reading can change it.
4. The complete captured closure is rechecked before any write; each row is then rechecked before its own operation. Source bytes, HEAD bytes/metadata and path safety are not silently refreshed. A newly introduced alias, alternate drift, HEAD drift or nested foreign reference is refused.
5. A required write still requires the original OS permission. There is no chmod, ownership change, replacement object store or alternate permissions path. An exception after attempting a write records `write_performed: null`, which honestly leaves the effect unknown; successful write/readback changes it to true.
6. A no-op still performs the original pin and source-cleanliness checks. Successful rows preserve the original legacy classification while the final report separates `legacy_path_alternates` from the count of writes actually completed.

The new typed failure receipt begins at captured-input verification, covers attempted writes and postflight, and requires the owned output location to remain writable. Earlier archive, path, initial read/decode and initial commit-probe failures retain their original outer error handling. Documentation must not promise typed custody for every possible EACCES.

These are sequential captured-input checks in an owned build directory, not a new filesystem lock or a claim of atomic protection against arbitrary concurrent hostile mutation. No additional concurrent writer or permission workaround is introduced.

## Draft creation: correctness and boundaries

The modified original `create_draft` is lines351–412; retention integration is lines447–532.

- Preflight still refuses a pre-existing matching draft and validates exact published source before its single POST.
- The POST payload and original release guard remain unchanged. There is no POST retry, adoption of an existing draft, replacement, deletion or asset upload before successful creation validation.
- Each of at most three visibility rounds first GETs the exact created ID and applies the original source/tag/unpublished-draft guard. It then obtains the original fully paginated release list.
- Only **zero matching entries** may wait two seconds and receive another round. A list can contain unrelated repository releases; this does not mean it must be globally empty. A malformed list, repeated identity, two matches, foreign matching ID, changed source/tag/publication status or API exception immediately refuses.
- The same created-ID row is checked even if its list tag changed, preventing that drift from being mistaken for harmless zero matching visibility.
- A valid matching row must be the exact POST-created ID and pass the original guard. No deduplication turns ambiguous data into success.
- The original 120-second request timeout and complete pagination remain unchanged. Three rounds provide an observation-count bound, not a shorter global wall-clock guarantee.
- The returned POST body, exact-ID responses and list identity/count observations are retained privately. Error output selects identity/count/operation/error fields rather than emitting complete response bodies or matching-row metadata.
- `DRAFT_CREATION.json` is serialized after `create_draft` returns or raises. This is useful normal success/failure custody, **not** a per-request crash journal or a kill-safe guarantee while a request is still pending.
- Unknown POST effect after a transport error stays unknown. The code records that the POST was attempted, makes no second POST and performs no recovery mutation.

The list is a point-in-time validation, not an atomic GitHub transaction. The unchanged Publisher still revalidates the exact private release before/after upload and authenticates exact asset bytes. This repair does not claim a new lock against another external owner posting after the observed list.

## Downstream index compatibility

The new field `draft_creation_observations` is added only to the raw-retention closure produced by `retain-runtime27-release-evidence.py`. Its existing schema remains:

- `otzaria.private-runtime27-debug-build-evidence/1`, or
- `otzaria.private-runtime27-release-evidence/1`.

The reviewed original016 CI/workflow/HQ search finds these producer schema strings only in that producer. It finds no tracked consumer applying a closed-field schema to this raw-retention INDEX.

There is a real strict validator in `runtime27_release_private_handoff.py`, SHA-256 `bfa9df9d086dcef76f5cc440d361bce0e3076430e0f26e7538093cb623949c65`. Its `validate_index` (lines159–194) requires an exact set of fields. Reading its publisher and fetcher confirms this is a separate protocol:

| Property | Changed raw-retention closure | Unchanged strict private handoff |
|---|---|---|
| Schema | private-runtime27-{debug-build,release}-evidence/1 | private-runtime27-handoff/1 |
| Tag family | otzaria-runtime27-debug-build / otzaria-runtime27-release | runtime27-private-handoff |
| Index asset | source/run/attempt prefix followed by -INDEX.json | build.private-index.json or native.private-index.json |
| Consumer meaning | Observed raw evidence, including failures | Successful original predecessor and exact import protocol |

The strict handoff publisher creates its own index; its fetcher locates and validates that exact kind-specific index and source/producer identity. It does not consume the raw-retention index. The workflow's private-index outputs originate from those separate handoff steps. Therefore the new field does not violate that existing strict validator.

The original byte-transfer primitive remains unchanged at SHA-256 `5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f`; it treats the index asset as authenticated bytes. The two directly affected original retention controls still parse required raw closure fields and verify final publication/source fencing. No external consumer or future schema is certified by this bounded repository review.

The search used exact immutable016 Git objects after `rg` was found unavailable on this host. That tool absence and the read-only fallback are retained. One Sentinel internal error during a source read is also retained; the subsequent bounded read of the already-owned exact source succeeded. No test or production operation was retried.

## Author execution evidence actually read

RESULT.json: 3,925 bytes, SHA-256 `86a995acb2dcb402b059a12a121435e6d4e9f073702d119d794d6613b4343254`. The author ran once, as UID1000, from 10:44:26.665531 to 10:44:29.158099 UTC. The result binds all four exact candidate hashes and reports source unchanged.

| Author command | Genuine terminal summary | Raw stderr |
|---|---|---|
| python3 -B Scripts/CI/test-hq-package-alternates.py | Ran16, OK, exit0 | 2,449B / `34e9c0b1c2da613ce5d1acce1159c5ccfff413111dbef4b54f8bf10b41db1d5f` |
| Explicit DraftVisibilityBoundaries plus the two affected original retention methods | Ran14, OK, exit0 | 2,527B / `f979a40a5b28ba8bce7fb643d650723c07f9a7bf07225a56c71ce80d0bc79cf0` |

The HQ16 use the actual modified helper, real disposable Git objects/pins and real normal-user read-only modes. The hosted absolute prefix and archive identity are explicitly fixtures; this is not an Apple-host reproduction. They cover readonly canonical no-op and metadata, writable no-op, CRLF, real relocation, nonlegacy no-write behavior, denied required write, unverified archive, wrong pin, foreign store, initial and late alias/nested-reference changes, captured alternate/HEAD drift and dirty source.

The retainer14 are 12 new methods with explicit synthetic API visibility/error responses plus the two original methods `test_full_raw_transport_preserves_failure_and_uploads_closure_last` and `test_mid_retention_job_change_prevents_a_false_final_closure`. Their subcases exercise exact/zero/ambiguous/foreign visibility, direct/list identity changes, API failures, unknown POST effect and durable normal failure/no-upload custody. They are not live GitHub evidence.

The review read the complete frozen test changes and both genuine stderr summaries. It ran no tests, native tools, provider requests or remote API requests. No unchanged suite was repeated.

## Intake recommendation and remaining gate

The frozen four-path source tranche is suitable for root-controlled CI-only intake with its original source/control evidence and the explicit limits above. No source fix beyond the reviewed candidate is requested.

The next actual hosted execution must still satisfy the original source, SDK, package, worker and product admission. Its App compiler and private-retention result must be observed under a new genuine execution identity. The failed016 run and existing empty draft466100457 remain historical failures/objects; this review does not alter or relabel them.

The source gate remains separate from SDK completeness, native acceptance, Hanlin provider acceptance, signing and TestFlight. No such execution or publication was performed by this reviewer.
