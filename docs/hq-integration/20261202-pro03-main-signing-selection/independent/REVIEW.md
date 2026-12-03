# Independent review — existing main signing profile selection

**Decision: accepted for source intake, with the execution limits below. No blocking source finding.**

Reviewer: OTZ-PRO-03-Release. This review reads the frozen Mini/Security candidate and already completed controls. It executes no test, Apple API request, installed-profile inspection, CMS verification, signing, provisioning or native build. The independently checked candidate remained uncommitted at base `4a6c6b83a0a878025dfe192ff6fc628ee36cdf92` during the final readback at **2026-12-02T11:28:15.959547Z**.

## Exact scope and custody

The candidate is in `/mnt/development/projects/worktrees/Maktabah-otz-pro03-main-signing-selection-20261202`, branch `otz/pro03-main-signing-selection-20261202`. Its base tree is `9f06962c7929968eda85bd5fa685f2186acf99e7`.

| Input | Bytes | SHA256 |
|---|---:|---|
| Scripts/CI/existing_ios_signing.py | 9,995 | 5ef0a4f8ab4711dadae51c499a27d3d169afda93494155b1d0a97c8d0d19aea2 |
| Tests/HQ/system-integration/signing/test_existing_ios_signing.py | 15,555 | 2ea33498d438c7f1e2120c3496cf5c3541756538312efe08af261eed8f479192 |
| Tests/HQ/system-integration/signing/main-profile-associated-domains-20261202.json | 4,038 | 9869b1b8854ad35aa6af97f7e7ef9386dd6e039cd4b86a9d4b72d63fcbccd47d |
| candidate01/REVIEW.patch | 37,892 | d4c69cd5ef920275fbe27008023a008b07b9f232a3882ad89609357922faf00f |
| candidate01/CUSTODY.json | 3,538 | e0422e1cc8224e96a83d4b9599c4b8185879f168d5adb4fc297ce197c99d0b11 |
| docs/HANDOFF.md | 6,727 | f1a7f59978275c1143a4b8664e73d4f5929e6c5b62477d772809c76d0757752b |
| docs/SOURCE.json | 3,344 | 5450fd9fc6ea4f4a9505ac5cd3db43e1e5fa05fda40e09f8306605ad22fedf54 |

Here candidate01 is under `build/artifacts/main-signing-selection-20261202/`; docs is `docs/hq-integration/20261202-pro03-main-signing-selection/`. All eleven regular files named by CUSTODY were independently read and matched in length and SHA256; the exact patch also matched. No candidate file, index or branch was changed by this review.

The helper's original introduction is `22ff243b99419343dabdb5ba873ff66ecaa5a26d` (“ci: reuse validated App Store signing before provisioning”). This is a downstream release-CI correction to that existing helper, not a new signing authority or replacement SDK.

## Source reasoning

The production diff is exactly one `fnmatch` import and fourteen lines appended to `validate_main_profile` after the existing profile and main-service validation, before returning its existing record.

The new predicate reads the application's declared Associated Domains array. For a present, nonempty source declaration, every requested string must match at least one authorized profile pattern. That direction is correct: an incomplete profile cannot qualify merely because one profile value overlaps the application's request. Extra authorized profile values do not disqualify a usable profile.

A scalar profile pattern is normalized to a one-item array. This is necessary for the retained real metadata: the qualifying installed profile authorizes Associated Domains as scalar `"*"`, not as an array. A missing profile entitlement becomes an empty authorization list and therefore refuses a nonempty request. Wrong service, foreign domain and wrong case fail the subset check. `fnmatch.fnmatchcase` is case-sensitive and is already the wildcard predicate used by the original shared signing policy; this patch does not add a different wildcard engine.

Source declarations must be lists whose members are nonempty strings. Profile grants must be one nonempty string or a list of nonempty strings. Nonempty source declarations with malformed grants fail. An absent or empty source declaration retains the prior behavior, including not imposing a new irrelevant profile grant check. No profile UUID, domain, expiration or signing identity is hardcoded in production.

The original expiry/UUID descending ranking remains byte-identical in `choose_profile`. The correction excludes incompatible profiles before that ranking rather than changing its ordering. The retained equal-expiry metadata reproduces why the incomplete b8 profile previously won and why the compatible 4e profile now qualifies.

## Original guards and actual callers

Independent AST source-segment comparisons found all eight other helper functions byte-identical to the exact base: `command`, `identity_fingerprint`, `normalize_serial`, `inspect_identity`, `decode_profile`, `original_verifier`, `choose_profile`, and `main`. Only `validate_main_profile` changed.

The unchanged source still requires the existing valid Distribution identity, exact team/certificate identity and authorization, App Store profile type, unexpired profile, original App Groups, iCloud/ubiquity and production-APNs checks. Profile decoding, size/symlink checks, duplicate-UUID conflict refusal, bounded installed-profile inventory and deterministic ranking remain intact. The new predicate adds qualification; it cannot grant a profile that failed an earlier guard.

The exact original `ios-testflight.yml` caller was read. Its selection array passes the source entitlements to this helper. Both the installed-profile invocation and the explicit `--profile` invocation for the original API fallback run through the same unchanged `main` and `choose_profile`, then the corrected validator. Thus the added qualification applies to both routes. The existing fallback is not invoked or changed by this review.

Unchanged dependencies were independently read:

| Input | SHA256 |
|---|---|
| system_signing_policy.py | ab745f6ef207a0d062300c9a9c6bbaf3bc87fc8613bf8f49d8c60248cd0492c5 |
| verify-ios-signing-entitlements.py | d1a0698cbf8eaba8f69d994f130274f5f07ecccab4415d8266f225492dcbe25a |
| Source/ChavrusaText-iOS.entitlements | 44f805d3c0cd12b86a9045eba34e9bb641bb0806364530e1e17d52f2d5efea70 |

This is selection qualification, not final signed-entitlement verification. In particular, the separate original final main verifier is unchanged; this review does not claim that it gained an additional signed-product comparison.

## Actual controls, with their limits

The preserved RED is a real execution against original helper SHA256 `b3e2cf2eea6b64d127829adb2b64208f28ead092d167605bc15efa6529c19e9d`. Its one added regression failed because it selected `b8a435ad-bff8-4a9d-b43f-e96a0905d690` instead of the qualifying `4e665d33-3317-4924-85d5-7e786f6bbd07`. RESULT is `d1a13bc6f6398f887922ca50245682cea38ae102b033a94f9b020b9c936eb2ec`; raw failure stderr is `6e26a7d69d2c1bc1423213e0fd8e060a14b2cb9e51a0da7b3420ba8dba470e71`.

The preserved GREEN is a real single execution of fifteen methods, eight original and seven added, all passing. RESULT is `f88016e3a5b06aba39aba795c855250aa9c9338fc94d40c27e107e538cbcacf3`; raw stderr is `cf884208c46852818514e3adf2d969d7af7fdca2514b9352c15ab852f8efaf35`. Source/input hashes, argv, terminal times and both raw logs were read. All eight original test method bodies are byte-identical.

The new methods exercise the demonstrated equal-expiry selection defect, scalar/exact/array/superset grants, all requested values, partial/foreign/service/case refusals, malformed types, absent/empty declarations, a different source domain and arbitrary UUID, and actual explicit-profile CLI delegation through the real selector/report code. These cover the new boundary rather than mirroring just its syntax.

The sanitized fixture binds public metadata observed at 10:47:35.213602Z to original observation digest `78c5b9e5efeb815efe495203529f8ad53d166b5acf324a40deb9f7d17b1314d8`. Tests use synthetic certificate bytes and substitute decoder/Apple identity operations. They freeze the original policy's explicit clock input to that observation. No real CMS, private key, token or device data is present. The controls therefore provide portable policy/selection evidence, not cryptographic CMS, current installed-profile, Apple API, native or signed-App acceptance. This reviewer did not rerun them or re-observe the Mac.

## Proposed branch publication trigger assessment

All **41** committed workflow files at exact base4a6 were read for their event declarations; the frozen candidate changes no workflow. The complete per-file trigger and digest record is retained in `FROZEN-CUSTODY-WORKFLOW-TRIGGERS.json`.

- `ios-testflight.yml` is **workflow_dispatch-only**; its exact SHA256 is `673c1f72de9c24d53143c36dd18291a7363ad8d91671f295551d7193f783225b`. A normal push of this source branch does not invoke it.
- No branch-filtered push declaration matches `otz/pro03-main-signing-selection-20261202`.
- The branch-unrestricted push in `zayit-search-gates.yml` is restricted to `Vendor/ZayitSearchPort/**` and its own workflow file. Neither is among the exact eleven candidate changes.
- The release workflow's push event is tag-only. No tag is proposed.
- Pull-request, scheduled, workflow-run, workflow-call and manual events are separate. No PR, dispatch, rerun or such action is part of this review.

This is the source-trigger assessment for the exact candidate delta over its already-published base. It is not evidence that a future remote publication has happened or that an execution was authorized. Any later sole-publisher operation still needs its normal exact-head/ref, protected-ref/config and changed-path checks.

## Decision and remaining execution scope

Accept the frozen source candidate for root's isolated intake. There is no material finding that requires a source correction or another portable suite run before that intake.

The candidate has not yet been executed against installed profiles, an archive or an IPA. SystemIntents and other extension profile/App Group prerequisites, current source/SDK/native acceptance, signed-output validation, upload and Apple processing remain independent gates. No permission to create certificates, profiles or groups, repeat Apple login, sign or upload is inferred.

OTZ-PRO-03 retains intermediate candidate/intake ownership and its one App executor. Unified Documents PRO-03 remains the sole final shared merger and three-app publisher. This independent reviewer owns neither a competing merge nor a release.

