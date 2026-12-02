# Original source/admission reuse for the four-path CI repair

## Decision boundary

The proposed repair is a descendant of `01660f612e88fa2725d52b9b6b5b23937c9a2ba2` and changes only two CI helpers, their focused controls and owned evidence. Application, Vendor, Xcode project and test-product trees remain unchanged. The original source auditor explicitly allows a descendant execution commit with the same reviewed product trees. The current configuration therefore supports retaining the existing manifest and Debug SDK input for this CI-only repair. No SDK production, re-download or product rebinding is justified solely by the changed helpers.

This conclusion is based on reading the unchanged original predicates; no preparer, full source gate, SDK admission or hosted execution was run for the repair. It does not qualify any separate future product branch. Root must verify the final committed path set and unchanged product/binding bytes before using this route.

| Existing immutable input | SHA-256 |
|---|---|
| `Scripts/CI/final-integration-source.inputs.json`, 743,690 bytes | `5c50908f4cf291df5a63206d333963b01d2b85b1eecc79d22ff956e2af9b469b` |
| `Scripts/CI/hq-stage2-focused-apple.inputs.json`, 5,317 bytes | `74c3aa25265dc8df04860e7a6278590e2d771f62bb56192f0a620dd3954a4eb5` |
| `Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json`, 16,095 bytes | `5c8b29fc0a91511aac8c2a7e49a30553f006df30f68d13126d9b72a07048bc69` |
| Original CRLF producer observation, 861,468 bytes | `bcffb356b5d0ff79e9d387ee3f116031cb2816102fa0c82a3dd8a8457eb6370d` |

None of these JSON inputs names or hashes either repaired helper. The existing product source remains `934c1581383225a2ea0178f72e5713b5a0b32f77`; the source-prepared carrier was `7856697735545e015857496fab7bb52b4317a3f1`; 016 added the exact Debug admission binding. Original ten-role SDK asset identities and paths are unchanged.

## Original predicates and execution identity

`final_integration_source.verify` (`Scripts/CI/final_integration_source.py`, SHA-256 `f5185dd3ebde805bf50b7eb026d73d1d8d88a6c9382977f382658fb782042d55`) requires the reviewed application source to be an ancestor of HEAD, compares every configured product/test root at that source and current HEAD, verifies product rows and Vendor provenance, and binds the unchanged manifest, HQ inputs, additions and preserved historical receipts. Its result explicitly continues to require a new native build and runtime acceptance.

`original_editor_hosted_admission.current_app_source` (`Scripts/CI/original_editor_hosted_admission.py`, SHA-256 `750368b224c6e64bdeee7f2525126e72076e8259e2ae7037db0e2ae97ac535f8`) requires HQ `final_product_source` to equal the admission's exact two-field `app_source_binding`, then invokes that original full source gate. The admission binds source/asset/toolchain identities, not a replaceable assertion that the old App compiled.

`runtime27-original-editor-native.source_context` independently requires actual HEAD to equal the new execution's `EXPECTED_CHECKOUT_SHA`, original accepted source ancestry, qualified dependency adoption and exact current product trees. It binds actual physical execution inputs with `completion-focused-native.exact_working_inputs` over `Scripts/CI`, `.github/workflows`, UI tests and tools. The Debug consumer then invokes `runtime27_release_handoff.reviewed_driver_inputs` (module SHA-256 `3365ca68ebc3bbd09cdd29acd1822e1576ef5152d1aa767379386ab7bc439a42`): it enumerates the current committed workflow, CI helpers, UI/Native tests, runtime27 docs, verifier and original menu witnesses, hashes their actual raw files with `git hash-object --no-filters`, and returns a new current inventory digest.

Thus the changed helper/control bytes cannot inherit 016 execution identity. The next actual manual workflow must bind the final new immutable execution SHA in both its workflow and expected application-commit input. Existing SDK configuration can remain the same while current execution inputs and original authenticated consumer admission are freshly observed.

## Minimal next steps after source review

1. Commit the exact four reviewed code/control postimages and owned evidence on the isolated repair branch; verify the final parent/path set, unchanged product trees, manifest, HQ configuration, Debug configuration and original producer bytes. No additional portable suite is needed unless the reviewed candidate changes.
2. Root reviews that immutable commit and any publication packet. Preserve the old failed run, draft and receipts. Use a new ordinary publication and distinct manual workflow event only if root assigns it.
3. In that future actual job, retain the original explicit hosted Debug selection, original authenticated GitHub `current_mirror` route, SDK restoration/admission, HQ source guard, exact target-plan/App checks, measured capacity gate and original limits. The source gate must run wherever the original consumer requires it; do not substitute this read-only plan or the old 785 preparation receipt.
4. Record the new actual run/job/attempt/runner and current helper inventory. The old run remains failed. No native, Release, full-three or device acceptance follows from the portable repair controls.

The protected Mac/Windows 2dc Sentinel fresh-nonce route is a separate existing execution lane and is unchanged. A future hosted Debug route does not reuse its consumed nonce or replace the original full-three contract.

## Historical original source-preparation recipe — contingency only

Actual original source preparation ran 2026-12-02 08:37:34.539497–08:40:09.887825 UTC on source 934, exit 0, 155.348 seconds, with a 600-second wrapper budget. It wrote exactly six metadata files and retained System phase **R2**. Its original START receipt is 727 bytes, SHA-256 `8e430aa309fe283eae1a321299cc5886524885ac5e8ddd3dccc14c96d5de007f`; RESULT is 1,403 bytes, SHA-256 `a636f98c79fee57b5aff9ac0b21078a5f39a788c0bf83d35f587f6cab31df034`.

```text
python3 -B
/mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-hosted-ci-20261202/Scripts/CI/prepare-system-phase-source.py
--root /mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-hosted-ci-20261202
--review /mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-hosted-ci-20261202/build/otz-pro03-hosted-candidate-934-20261202/SOURCE_REVIEW.json
--review-sha256 a92e5f66e8cb0d723c953441101af9493e06125c53271c7fcfb3f6ba4046ad39
```

These are retained historical arguments, not a command to replay against the repair. Any genuinely changed product source would require a new root-reviewed exact source review, a new output/custody location and the original subsequent committed source verification. Branch naming alone never changes System phase.

## Historical original Windows Debug preparation — contingency only

The unchanged original preparer (`Scripts/CI/SDKPrivateMirror/prepare_debug_job_admission.py`, SHA-256 `f5fd31dce9764101d07cbc7eecff0df1c378edba10d9981f993b0744fe69d1e0`) ran once for the genuine 785 carrier, job `job_074aca1fdc54`, 08:59:26–09:07:03 UTC. Its original full committed gate verified 470 product objects. The receipt is 90,390 bytes, SHA-256 `0fcb23d5013d5a21ca5a4119f9166abb1b8d8a1dd0a96388024fbcc3defc8b9d`. It remains historical evidence, not a new execution result.

With `ROOT` equal to `C:\Users\DAVID\Code\Maktabah-otz-pro03-debug-hosted-785669-20261202`, its actual argument vector was:

```text
C:\ProgramData\SentinelX\.venv\Scripts\python.exe -B
<ROOT>\Scripts\CI\SDKPrivateMirror\prepare_debug_job_admission.py
--root <ROOT>
--source-handoff C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-source-handoff
--mirror C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-private-mirror
--mirror-closure-sha256 c9ed7db8faa77e4e2d60c22e9b5d4cc5987c06e14b7f2aa9453478ae98ca145c
--final-manifest-sha256 5c50908f4cf291df5a63206d333963b01d2b85b1eecc79d22ff956e2af9b469b
--output <ROOT>\build\otz-pro03-debug-sdk-proposal-785669-attempt1
```

The original wrapper budget was 1,800 seconds. Its process environment included `GIT_ATTR_NOSYSTEM=1`, `GIT_OPTIONAL_LOCKS=0`, `GIT_NO_LAZY_FETCH=1`, `GIT_TERMINAL_PROMPT=0` and `PYTHONDONTWRITEBYTECODE=1`. Existing authenticated GETs and retained authentic byte closure were used; no credential, Git configuration or producer-byte conversion was introduced. If later product changes require a new binding, root must assign a new exact checkout and output while reusing the authenticated original SDK closure. Do not overwrite this 785 receipt or run a duplicate independent full source gate in addition to the preparer's mandatory original one.
