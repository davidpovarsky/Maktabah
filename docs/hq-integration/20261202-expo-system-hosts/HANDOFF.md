# Original Expo provider observer — focused correction acceptance

## Outcome

Candidate02 `c70f194b26b6639db20541badb29226ac0081a0a7c0eb6b09014c9af16233ac8` passes the bounded source-level correction controls. The actual failed H2 input is accepted by the revised observer. The same archived input is rejected by the old observer with its exact original error. The additional generator-command ownership defect found in candidate01 is now rejected.

This is **observer policy acceptance only**. It does not qualify an App build, original SDK signature, simulator, system extension execution, signing, archive or TestFlight. Root remains sole source integrator and native controller.

## Evidence counts and reuse

| Evidence | Actual outcome | Scope |
| --- | --- | --- |
| Old observer on exact H2 capture | Exact original rejection reproduced | Original result preserved |
| Candidate01 | 36 PASS / 1 FAIL | 37 focused controls; foreign-host command was incorrectly accepted |
| Candidate02 follow-up | 3 PASS / 0 FAIL, 2.1847 seconds | Actual H2 positive, repaired foreign-host command rejection, new shell-path rejection |
| Candidate01 unaffected passes | 35 retained; not rerun | Exact narrow source delta and unchanged test/capture bytes |

The synthetic two-host positive is a control of the original old observer. The new candidate's current R2 source requires its declared extension. No claim is made that the new observer accepts a historical R1 checkout lacking the manifest.

The old actual rejection is separate from the 37-control score. Do not describe this as a fresh 38-test execution on candidate02. The source closure consists of the three new executions plus explicitly retained unaffected evidence.

## Actual captured inputs and authority

- H2 carrier: `c7d5cbcef9201c0dfed5d6399b09089d37bb503a`.
- PBX: 816,991 bytes, SHA256 `4e2f58de1597729fe5289d742b06416df24dd57ffe4dcccfb6c6eb981af01a7c`.
- Three real provider files: each 1,246 bytes, SHA256 `c6ec625de1af66d390d35bfb43e4d69508597cfa246f3c939428c77295b017e1`.
- Original root failure archive: 876,717 bytes, SHA256 `9a969cbc95cfe67dcf984b5dcbca2e142d9a5dd53955a6f83dbe25a1c268b2fa`, independently verified before extraction.
- The real Mac `plutil` conversion was obtained through existing strict SSH, with the saved PBX hash checked first. Canonically serialized graph: 496,576 bytes, SHA256 `94498c4ab79f24dcef5f7ac7279f08e4e295cf02ca2a9e41c4a7a0cbf3dbf667`.
- Capture receipt: `ACTUAL-CAPTURE.json`, SHA256 `e6559d068c7ea54df34245766d10295a24800f37a00e3aa7e04efc6a07fac2e4`.
- Exact original policy `system_signing_policy.py`: `ab745f6ef207a0d062300c9a9c6bbaf3bc87fc8613bf8f49d8c60248cd0492c5`.
- Exact target manifest: `6eae53345a62faebaf774e005aacbcac4fe78da07bf089d649d15bb0f809bf07`.
- Exact original entitlement bytes: `12e8abd8c0cd7b8412775f6c97e8b8324526a496cefdc9ff37904e719de8720f`.

Every production `frozen_source` call executes real `git show` against the actual repository's immutable objects. No self-issued receipt or fabricated Git response is used. Only the platform parser boundary is adapted on Google to supply the genuine archived `plutil` output. The original observer, requirement/hash functions and source-read policy execute their unchanged production code. Mutations are explicitly synthetic fixtures derived from that capture; their own serialized project bytes and hashes are retained.

## Original failure and correction boundary

Original source `42fdbcb50483c10be4b2c63a860d8337ae29b05b751d4aedf93ba017fb13cdd6` enumerates App and NativeTests. Accepted R2 deliberately adds the separately generated MaktabahSystemIntents provider. The bounded correction reuses the original target/signing plan policy and immutable source binding, then validates the declared native host's precise nested provider path, product kind/product reference, both configurations, extension API checks, bundle and entitlement identity, one own configure phase before Sources, and exact own script invocation. App/NativeTests provider equality remains independent of legitimate per-host entitlement generation.

Candidate01 initially proved only input/output declarations on that configure phase. The single failing mutation changed the invoked support directory to the main App while preserving declarations. Candidate02 adds the exact original `/bin/sh` and the original two-line script targeting the escaped host-specific support path. The independent reconstructed delta SHA is `3c909bfe78af0a06596630ab616ac45c46d2d9de7e329bf72ed9edc6a4355cfb`; root's separately formatted delta may have different file headers. Exact before/after source hashes are the authoritative identity.

All other top-level production declarations are AST-identical. Source inspection verifies the follow-up changes only that command binding. Previously passed negative cases retain their original guards and immutable receipts.

## Focused controls

The retained controls cover missing/duplicate/foreign members, an extra unclaimed generated file, incorrect nested path, aliases and parent escape, wrong native product kind/reference, missing/duplicate configuration identity, disabled extension checks, changed bundle/entitlement settings, missing/duplicate/late configure phases, wrong output/input ownership, changed/missing source manifest/policy/entitlements, source drift during observation, missing/nonexistent application source, App/Test provider mismatch, and permitted independent extension entitlement output.

All passing rejections were read after execution. They use the intended RuntimeError/SigningError paths; the nonexistent source is an authentic Git exit128. No fixture NameError or accidental setup exception was counted as a refusal. The changed-manifest schema/duplicate cases are rejected by genuine frozen-source comparison before policy parsing; they do not independently test malformed data inside an already trusted immutable source.

## Immutable results

- `attempt01-candidate01/RESULT.json`: 12,923 bytes, SHA256 `6c03e6e02169d18f18a0d83b00f235fab685a628dd21c514830d3f4405dd850e`.
- Candidate01 stdout: 9,242 bytes, SHA256 `579cf4af7af28cf902b12c88d0b5970fbc3754f9933e1bde1b6ef0b3c6a384e0`.
- Candidate01 stderr: 120 bytes, SHA256 `972c58fc77971f6c3d3c8f65eb7eda134c4ae4069ea7f059a6712cb1d3bcef19`; contains the deliberately nonexistent Git object's authentic diagnostic.
- `attempt02-candidate02/RESULT.json`: 3,434 bytes, SHA256 `ec0b2f511e9e5860939d24d71ec93845dcae133f5c123c0545ea97f5bf272e90`.
- Candidate02 stdout: 3,688 bytes, SHA256 `e0c3614ed9d0fd216df20d34b1d232826d363bb106e34b7c0be93c2c2d036cab`.
- Candidate02 stderr: zero bytes.
- Original control harness: `4bd111470b980a63c4f2ffb9d9e0e3fb9f47eb86008c9f4a6eaa1528a9f173a9`.
- Narrow follow-up harness: `a8021460da40e860ec379cc329516107cc7f47178222cc6317a3291ecfd520dd`.

The package retains originals, both candidate source files, both harnesses, actual capture, every individual case result, actual generated membership receipts from successful policy fixtures, original logs, execution metadata and the narrow source diff. Full per-case mutation workspaces remain in the owned GCP evidence directory and can be reproduced from the exact harness plus capture. No root/native product is modified.

## Remaining work

Root must intake the reviewed observer into a correctly bound future carrier and run the original App preparation/build with its existing source, SDK, signature and capacity guards. The original failed H2 attempt remains immutable; it gains no retroactive PASS. Native MiniApps3/recovery1 and the other actual App gates remain pending a successful original build.
