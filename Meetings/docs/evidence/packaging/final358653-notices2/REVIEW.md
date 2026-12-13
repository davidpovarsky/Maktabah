# Candidate build358653: final local packaging acceptance

The new candidate `web-final358653-notices2-20261213` passed assembly, a separate strict verification, and execution-copy loopback acceptance. It uses build358653 / Build ID `MjVIBoNvwi3t5QJLTngEJ` without a new web build. Its frozen notice snapshot contains 182 unique original notice bodies after the reviewed sharp collection was adopted. Public deployment and unresolved distribution obligations remain unapproved.

## Actual scope and evidence

| Gate | Observed result | Evidence |
|---|---|---|
| Assembly and separate candidate verify | PASS; 2,139 regular files, 26 symlinks, 90,783,062 bytes | [assembly.json](assembly.json) |
| Source/copy identity before runtime | PASS; all 2,448 web entries equal; copies use distinct regular-file inodes | [runtime/result.json](runtime/result.json) |
| New targeted HTTP run | PASS; home twice and PDF worker once, three requests total | [runtime/result.json](runtime/result.json) |
| Previously accepted asset scope | REUSED_SCOPED_PASS; 42 prior responses, 41 prior asset hashes and 16 prior font responses | [original raw receipt](../final358653/runtime/result.json) |
| Execution view after runtime | PASS; all original entries unchanged; exactly seven known cache entries added | [execution-post-runtime-diff.json](runtime/execution-post-runtime-diff.json) |
| Sealed candidate after runtime | PASS under the unchanged strict verifier | [runtime/result.json](runtime/result.json) |
| Owned-process cleanup | PASS; PID 380099 absent, no listener; TIME_WAIT actually observed, normal bind temporarily false, reusable bind true | [cleanup-confirmation.json](runtime/cleanup-confirmation.json) |

The PDF worker was served as JavaScript with 2,248,830 exact bytes and SHA-256 `43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9`. Both new home responses equal the original 12,100-byte build seed. No static asset request was repeated. No browser, room, media, invitation, credential or broker call occurred in this acceptance.

Reused results are permitted only because every web file hash/size/mode, directory mode and symlink target is identical across the two candidate manifests. The web inventory digest is `37d101af3a10a8f3a790c46bdc7f5dcef75117a9d7795d3e003b898ccbd82619`. The earlier candidate's overall FAIL remains FAIL. Its scoped asset PASS is reused separately; the old candidate, raw receipt and seven-entry diff were not repaired or overwritten.

The new candidate's manifest SHA-256 is `76e296d9fc596f75a50ff1526746ff81f97a7aca30657c3287812c56c2af3a1a`; its whole payload digest is `1484d69c33e28e5de18c8e87a205f7fbde9aa5c0129476559f1897295edef019`. Its original `runtimeAcceptance: NOT RUN` remains unchanged: runtime acceptance is the external, hash-bound evidence linked above. `publicDeploymentApproved` stays false.

## Source review and retained history

The independently reviewed acceptance source is `deploy/accept-candidate.py`, SHA-256 `6a2851f2d63e30c4a8a8e928be00d09c9ef832b079365fbb27ef4e423c898583`. The strict packager is unchanged at `5a2a196ae72381ab116838a8236ec44bae779894c81ba9527ba9592cc1284810`. The source review identified and corrected one cleanup error boundary before runtime; missing port diagnostics cannot pass cleanup and do not prevent a strict candidate check.

[The source-review preparation records](../final358653/execution-copy-source/source-ready.json) and [its narrow fix receipt](../final358653/execution-copy-source/cleanup-review-fix.json) retain their original status and hashes. The exact [pre-acceptance runbook](CANDIDATE-before-acceptance.md), SHA-256 `852db70642d11258c767a9662193bae80d9235b9e794f68abf5dd7b2313456f3`, is preserved. Only the Current observed validation section of the live runbook was updated after the successful run. No source threshold or executable changed after review.

Assembly ran in job `job_c71d52c690ba` (exit 0); targeted runtime ran in `job_5ea497c7e649` (exit 0). Both finished. Only their exact owned Node process was stopped. The execution copy and derived cache remain private evidence; no directory was deleted, no dependency pruned and no prior artifact mode/owner changed.

## Remaining distribution gates

The actual candidate contains three packages with open license/notice review: both `@img/sharp-libvips` 1.3.5 Linux variants and `client-only@0.0.1`. The sharp collection preserves 36 original texts covering 28 declared rows plus libnsgif and GVDB, but effective Rust/transitive notices, per-file/subdirectory obligations, complete corresponding source and any applicable relinking/source-availability materials, and distribution-owner review remain open. The binary packages' declared LGPL license is not replaced by the packaging-script Apache license. No attributable grant has been invented for client-only.

The five other artifact-review rows (esbuild Linux, two canvas variants and two SWC variants) are absent from this specific candidate, as recorded by its manifest. They were not deleted to obtain that result; the full original standalone trace was preserved. This is candidate inclusion evidence, not blanket licensing approval for other artifacts.

These local results do not establish public Internet acceptance, physical-device acceptance, native UI rendering, production deployment or release authorization. No DNS, firewall, broker, SFU, active frontend or paid service was changed.
