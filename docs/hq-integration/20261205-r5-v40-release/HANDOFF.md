# R5 original production installer: bind the accepted v40 corpus

Status: the original invocation is corrected and source checked. Full application/native installation and Release UI acceptance remain NOT_RUN on this change.

## Problem and exact correction

On 2026-12-05 at 19:40 UTC the official `Otzaria/SeforimLibrary` latest release was `459809828` / `v41-20261126162443`. The current R27 hosted native contract requires release `455390662` / `v40-20261123094345`, whose database is 4,355,063,808 bytes, SHA256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`, with 8,259 books. The exact official asset IDs, sizes, digests and URLs are retained in `OFFICIAL-RELEASES.json`.

`runtime27-hosted-source-inputs.py` already supplies `--release-id V40_RELEASE`. `run-faithful-production-release.py` supplied only `--profile production`; its native installer therefore selected v41 and would invalidate a v40 resume cache. The two-hunk change imports the existing `V40_RELEASE` from `runtime27_hosted_inputs` and passes it to the same original installer CLI. No new release constant or installer is introduced.

## Scope and source

- Isolated Scaleway Mac1 worktree: `/Users/m1/builds/otz-integration-r5-v40-82e3b3e5/source`.
- Branch: `otz/integration-r5-v40-82e3b3e5`.
- Base: `2251fa9af33be3d688d0ce489606dd217ffbf153`.
- Only executable source changed: `Scripts/CI/run-faithful-production-release.py`.
- File classification: downstream CI orchestration; absent from maintained upstream `bismillah-100/Maktabah` tree `4203de5fd77beb119e5826e039be1a61325f7be0`.
- SHA256 before: `614db5f0f46d3644c1f6657657f726a74b5c92b407f3bc89fd38f776d0993d30`.
- SHA256 after: `1d669a0287e06010f93b5bcb821ce973b4db868f93dc900b50ed4240e37fc738`.
- Canonical constant module SHA256: `00c96ce1fe997b709e2c29000e890cb718fe03985123f9cbce4f8174a6664ead`.

The original native installer, official release parser, SHA verification, storage preflight, full matrix requirement, installation report checks and original Release UI cases are unchanged. The application Source/Vendor/project trees and signing/owner-verification controls are unchanged. This is the existing DEBUG native observation selection for R5; ordinary application release discovery retains its original behavior.

## Verification and limits

`VALIDATION.json` records Python 3.12.16 on Mac1, real canonical module import, compilation of all five Python inputs, equality of the two actual source-derived argument arrays, and execution of the original installer's argument parser prefix with the resulting production/v40 arguments. No simulator, app installer, SDK compiler or Rust compiler was launched. `git diff --check` passes. The initial unsupported sparse-checkout command and its supported correction are recorded in the validation receipt.

The observed current-latest mismatch is a real remote-input difference; source checks establish the corrected invocation only. Native install/Release UI outcomes must come from the original future application run. Reader's source-binding owner must capture the new script hash before positive source freeze.

## Integration and recovery

Root owns integration and release. Merge this isolated commit, then refresh the original local-release source manifest using the reviewed actual tree. Reverting this commit restores the previous unpinned invocation; it also restores the current v41/v40 mismatch, so it is not a successful v40 acceptance path.
