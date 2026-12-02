# Main App Store profile selection: Associated Domains

## Candidate and scope

Uncommitted candidate on `otz/pro03-main-signing-selection-20261202`, isolated sparse shared clone at `/mnt/development/projects/worktrees/Maktabah-otz-pro03-main-signing-selection-20261202`. HEAD remains the published base **4a6c6b83a0a878025dfe192ff6fc628ee36cdf92**, tree **9f06962c7929968eda85bd5fa685f2186acf99e7**. Root reviews the exact candidate before commit/publication. The owning4a6 worktree, frozen016/2dc, future MiniApps f4 and shared main were not edited.

Only the original downstream release helper, its directly affected test file and sanitized fixture changed. No workflow, profile, source entitlement, App Group, certificate, pin, app code or native artifact changed. Original helper/tests were introduced in fork commit **22ff243b99419343dabdb5ba873ff66ecaa5a26d**; this is a downstream CI correction, not an upstream application fork or replacement signing implementation.

## Demonstrated problem

The actual normal-m1 inventory from2026-12-02 at10:47 showed that the original selector chooses installed profile `b8a435ad-bff8-4a9d-b43f-e96a0905d690`. Its original identity, expiry, App Groups, iCloud and APNs checks pass, but it lacks the source-declared Associated Domains entitlement. Installed profile `4e665d33-3317-4924-85d5-7e786f6bbd07` authorizes that entitlement as the **scalar string `*`**. Equal expirations plus descending UUID order make the incomplete profile win.

The sanitized source observation is bound to SHA256 `78c5b9e5efeb815efe495203529f8ad53d166b5acf324a40deb9f7d17b1314d8`; declared source entitlements SHA256 `44f805d3c0cd12b86a9045eba34e9bb641bb0806364530e1e17d52f2d5efea70`. The test fixture retains only public metadata, entitlement shapes and source digests. It contains no real CMS, certificate bytes, private key, token or device identifiers.

## Minimal correction

`Scripts/CI/existing_ios_signing.py` adds one standard-library import and14 lines to the existing `validate_main_profile` function. When source declares a nonempty Associated Domains array, every requested domain must be authorized by a profile pattern. The profile may provide one string pattern or an array; scalar `*`, exact grants, array wildcards and supersets remain valid. Matching is case-sensitive via `fnmatch.fnmatchcase`, the same established wildcard predicate used in the original signing policy. Missing, incomplete, foreign, wrong-case or malformed grants refuse the candidate. Absent/empty source declarations retain prior behavior.

No UUID, domain name, signing identity or profile expiration is hardcoded in the correction. The existing deterministic expiry/UUID ranking runs only after this added qualification. Identity, team, type, certificate, expiry, three App Groups, original iCloud/ubiquity/APNs checks and duplicate-profile refusal remain unchanged. Output schema/status codes and original signed-product verification remain unchanged.

Actual caller inspection found `.github/workflows/ios-testflight.yml` lines859–890: both installed-profile selection and the explicit `--profile` path for an API-created candidate run through this same validator. The correction therefore covers both paths without editing workflow or automatic provisioning behavior. It creates no profile or certificate.

## Actual focused controls

The preserved RED ran **one new regression** against the unchanged original helper SHA256 `b3e2cf2eea6b64d127829adb2b64208f28ead092d167605bc15efa6529c19e9d`. It actually failed because selected b8 did not equal qualifying4e. Original source, raw stdout/stderr, exact inputs/argv/clock scope and terminal are retained under `build/artifacts/main-signing-selection-20261202/red01/`; RESULT SHA256 `d1a13bc6f6398f887922ca50245682cea38ae102b033a94f9b020b9c936eb2ec`.

The changed candidate then ran the directly affected original test file once: **15 methods PASS**, consisting of eight existing guard controls and seven new Associated Domains methods. The unittest log reports0.101 seconds. Raw output and source-bound terminal are under `green01/`; RESULT SHA256 `f88016e3a5b06aba39aba795c855250aa9c9338fc94d40c27e107e538cbcacf3`.

New controls cover the real equal-expiry selection failure; exact/scalar/array wildcard and superset grants; every requested source domain; missing/partial/foreign/wrong-service/wrong-case refusals; malformed source/profile values; unchanged absent/empty declaration behavior; a changed source domain and arbitrary profile UUID; and both rejected/accepted explicit `--profile` CLI paths with real original selection and report statuses.

The test fixture substitutes the existing test-only synthetic certificate bytes and decoder output. Only the original policy's explicit `now` argument is frozen to the actual observation time; the original policy predicates and service verifier execute. CLI controls isolate the Apple-only identity/decoder operations, then execute the real CLI, validator, selector and output code. These are portable metadata-policy controls, **not CMS cryptographic, installed-profile, Apple API, native or signed-product acceptance**. No Mac inventory or Apple request was repeated, and no unrelated signing/native suite ran.

## Exact files and limits

| Path | Classification | Scope |
|---|---|---|
| `Scripts/CI/existing_ios_signing.py` | Downstream release CI seam | Source-declared Associated Domains qualification only |
| `Tests/HQ/system-integration/signing/test_existing_ios_signing.py` | Original downstream focused controls | Seven affected methods; eight original methods preserved |
| `Tests/HQ/system-integration/signing/main-profile-associated-domains-20261202.json` | New sanitized test data | Two observed public metadata records, no real cryptographic material |
| `docs/hq-integration/20261202-pro03-main-signing-selection/` | Owned handoff/evidence | Source and control custody |

Product postimage SHA256 **5ef0a4f8ab4711dadae51c499a27d3d169afda93494155b1d0a97c8d0d19aea2**. Test postimage **2ea33498d438c7f1e2120c3496cf5c3541756538312efe08af261eed8f479192**. Fixture **9869b1b8854ad35aa6af97f7e7ef9386dd6e039cd4b86a9d4b72d63fcbccd47d**. Full source/dependency/receipt digests are in SOURCE.json and the original RED/GREEN receipts.

The separate current SystemIntents group/profile prerequisite remains open. The changed helper has not yet been executed against installed Mac profiles, an archive or IPA. No profile install/create, login, portal, certificate/group mutation, App/native build, upload, build-number allocation or publication occurred. Root owns review, integration and any subsequent execution. The patch can be reversed without changing stored profiles or application data.
