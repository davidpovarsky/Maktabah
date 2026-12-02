# Original hosted CI repair — source and portable evidence

## Scope and status

This is a four-path downstream CI repair from immutable Maktabah `01660f612e88fa2725d52b9b6b5b23937c9a2ba2`. It changes the original package-alternates relocation helper and original private evidence retainer, with focused controls. It does not change the workflow, application source, SDK pins, SDK producer, private transport, source manifest or Debug admission input.

The frozen candidate is `SOURCE.json` SHA-256 `6274bb685195a1fd49482ca3a147d9b2c59ed395edac8e3575ec1676406e737e`; its exact four-path full-index patch is SHA-256 `05730f65f610ecf16490d22d29b8e8cf1230b56076e7b0222af1281d5bf84236`. The candidate was staged on the isolated `otz/pro03-debug-hosted-ci-repair-20261202` worktree. Thirty focused portable controls passed once on these bytes. No native command, package resolver, Apple build, SDK admission, provider request or GitHub API request was executed by the controls.

Root review and a later immutable execution head remain required before publication or dispatch. Source review and portable controls do not close the original hosted failure or confer App/native/Release acceptance.

## Actual failure retained

The original manual run [46851397987](https://github.com/davidpovarsky/Maktabah/actions/runs/46851397987), job `143356768477`, attempt 1, executed source/workflow `01660f612e88fa2725d52b9b6b5b23937c9a2ba2` on genuine hosted runner `1000028325` in group `0`, label `xcode-27`. It ended in FAILURE on 2026-12-02 at 09:55:45 UTC. The actual Xcode was 27.0, build 27A266a.

After successful original package resolution and lock/pin checks, the original HQ helper failed with `PermissionError: [Errno 13] Permission denied` at the hosted SwiftSoup alternates path. The exact original source contains an unnecessary write for already-canonical hosted-root bytes; the retained log does not identify which file operation raised the permission error. Original SDK binary preparation/admission and the App compiler had not started. The log did not retain the actual file mode, ACL or failing low-level syscall, so this repair does not attribute the historical permission cause to a particular mode or to SwiftPM.

The separate retention step performed one draft-creation POST, validated the returned draft, then refused an immediate complete-list result because its matching count was not one. The original count and IDs were not logged. A later authenticated terminal inventory found exactly one matching draft, ID `466100457`, tag `otzaria-runtime27-debug-build-01660f612e88-run46851397987-a1`, exact source 016, and zero assets. This does not prove whether the original ambiguous list had zero or multiple matches. The draft has not been reused, deleted, republished or overwritten.

The original complete 214,322-byte job log has SHA-256 `9386c08bf1cdc1fb38743cb2c3d8978b1e6dd2a875c5194b505398f6641d3a80`. The full closed diagnosis is 15,895 bytes, SHA-256 `b3366d7efc19bab997926e2256b78c41afd9a320d4604a20d3994deb3768f40e`, under `/mnt/development/projects/evidence/otz-pro03-debug-sdk-20261201/terminal-hosted-01660-run46851397987-20261202/closed-diagnosis-b3366d7e`. Raw terminal custody is in the sibling `closed-terminal` directory. These historical records remain unchanged.

## Package-alternates behavior

`Scripts/CI/hq-stage2-focused-apple.py` continues to require the original verified extraction, exact checkout pin, owned target, absent foreign/nested references, and original clean-source postflight. The repair reads exact bytes instead of using newline-normalizing text comparison. It captures the alternate's relevant file metadata and original HEAD, validates that capture before any writes and again for each row, then distinguishes legacy-path eligibility from a byte change actually required.

If the captured bytes already equal the canonical bytes, the helper performs no write and verifies that bytes and metadata remain intact. If a genuine relocation is required, it uses the existing write path without changing permissions. A required write that cannot succeed remains a failure. Captured alternate, HEAD, symlink or target drift is refused. `legacy_path_alternates` reports eligible path classification; `relocated_alternates` counts verified actual writes. Each row reports `write_required`, `write_attempted` and `write_performed`; an attempted write with unverified effect retains `write_performed: null` rather than claiming either success or no effect.

The new typed `package-alternates-relocation-failure.json` covers failures in captured-input verification, application of required writes, and postflight. Earlier archive/path/read/candidate-collection failures retain their original handling. The new record is not a universal catch-all for every earlier phase.

## Draft-visibility behavior

`Scripts/CI/retain-runtime27-release-evidence.py` preserves the original pre-create refusal, source binding, draft guards, Publisher/Parts upload and readback protocol, and final job identity checks. It performs at most one draft-creation POST. Once that POST returns an exact guarded draft, each visibility round performs an authenticated GET by that created ID and a complete release-list read.

Only a complete list containing zero matches may be observed again. The bound is three rounds with two seconds between such zero results. A duplicate ID, multiple matching drafts, foreign matching ID, changed tag/source, published release, GET/API error or unknown POST effect causes immediate refusal. The repair never posts again, reuses a previous draft or converts a transport error into an empty list. All complete-list IDs and matching counts are retained in the observation record.

The original transport keeps its existing 120-second request timeout and complete pagination. The three-round bound does not promise a tighter wall-clock bound over arbitrary numbers of pages; the existing retention job timeout remains authoritative. `DRAFT_CREATION.json` is serialized after `create_draft` returns or raises, and the successful raw-retention INDEX includes those observations. This is not a per-request crash journal and does not claim durability if the process is killed before serialization. Public failure output is reduced to identity, count and error fields; raw responses remain in the private evidence.

## Focused verification

The single normal-ubuntu control execution was Sentinel job `job_2bdfd5ff74e8`, 2026-12-02 10:44:26.541348–10:44:29.184908 UTC, exit 0, untruncated. Its original `controls/RESULT.json` is 3,925 bytes, SHA-256 `86a995acb2dcb402b059a12a121435e6d4e9f073702d119d794d6613b4343254`. The nested SOURCE snapshot correctly records that tests were not yet executed when the candidate was frozen; the enclosing result records the subsequent actual successful execution.

| Original command group | Actual cases | Result |
|---|---:|---|
| `python3 -B Scripts/CI/test-hq-package-alternates.py` | 16 | PASS |
| `DraftVisibilityBoundaries` plus the two directly affected original retention controls | 14 | PASS |

The HQ controls use real disposable Git repositories and filesystem operations, with explicitly synthetic archive/admission identity. They exercise read-only and writable true no-ops, exact CRLF distinction, genuine relocation, refusal without a permissions workaround, captured source/target drift, foreign and nested references, original pin and clean-source guards. Retention controls use explicit API doubles and exercise immediate visibility, zero-to-one visibility, finite persistent-zero failure, duplicates/foreign identities, exact-ID/list agreement, source/publication drift, API errors, unknown POST effects and original failure-custody boundaries. These fixtures do not establish authenticated hosted or native acceptance.

The two directly affected original controls were `R27Boundaries.test_full_raw_transport_preserves_failure_and_uploads_closure_last` and `R27Boundaries.test_mid_retention_job_change_prevents_a_false_final_closure`. Unrelated original suites were not repeated. Both production files and both control files were rehashed after execution and remained exactly equal to the frozen candidate.

## Independent review

The independent Hanlin reviewer accepted the frozen four-file source with declared limits and no blocking finding. The exact 13,641-byte review, SHA-256 `948d9268d1bfa21c46af7ba4dfc1a9710c753c880f90125b55726b37b3592f36`, and 4,821-byte decision, SHA-256 `208215c37f6ba67e52dcdfffaaf7d0f088f1cf442bb4e289fb7527a3100ea289`, are copied unchanged under `independent/`. The reviewer independently verified all four pre/postimages, the full-index patch and the genuine 16+14 control logs, and ran no tests or production operations.

The reviewer also checked the existing strict downstream private-handoff reader. Its `otzaria.private-runtime27-handoff/1` index, separate tag and kind-specific index asset are produced and consumed by a different protocol. It does not consume the changed raw-retention INDEX. No tracked closed-field consumer of the changed raw-retention schema was found in the reviewed immutable 016 source. External or future consumers are outside that bounded finding. Sequential captured-file checks and point-in-time GitHub list observations do not claim new atomic locks against arbitrary concurrent writers.

## Provenance and ownership

These are original downstream-owned CI helpers. The root-observed upstream head is `4203de5fd77beb119e5826e039be1a61325f7be0`; its actual merge base with 016 is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. All four affected paths are absent from that upstream tree. Existing HQ provenance begins at `7f0ca571ab768f14d09f15c32343c29a3323785f`; existing retention helper/control provenance begins at `fb338ed8cd0ffdc876a269861254db68931e46f3`. No alternate SDK or application engine is introduced.

OTZ-PRO-03 owns this intermediate candidate, intake and its one App executor. Unified Documents PRO-03 remains sole final shared merger and three-app publisher. Original SDK producers retain their existing ownership. The isolated worktree retains an object dependency on the original hosted-CI repository and the underlying portable common store; those objects must not be pruned while this worktree depends on them.

`SOURCE_REUSE_PLAN.md` records the original unchanged source/admission predicates and the exact historical preparation recipes. It is a read-only plan, not an execution receipt.
