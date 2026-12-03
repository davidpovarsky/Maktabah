# HQ consumer selection for the original Hanlin application profile

## Scope and source

This source-only candidate is based on published Maktabah commit
`918fb34d8ff31722ae1d3ac1c8e341f99b327bde`, tree
`e98b621a20b6c91b2d2711f7596f1c20e3840511`. It changes only
`prepare_original_hanlin` and the prepared-input reuse call context in
`Scripts/CI/hq-stage2-focused-apple.py`, adds the focused
`Scripts/CI/test-hq-hanlin-application-profile.py` control, and adds this handoff.
Replacing that function and reverting the one reuse call reproduces the entire
original HQ file byte for byte.

Root owns integration, the input JSON and the separate application99 migration.
The source-cache forwarding helper and composed Vendor admission are separate
owned changes. No shared worktree, Git index or ref was changed by this worker.

## Explicit original consumer route

The committed HQ input selects `hanlin_source_mode: application-v1`. The absent
key and explicit `packages-v1` preserve the original legacy arguments and proof
comparison. An unknown mode is refused.

For application mode, HQ reads the committed original application contract using
`hanlin_application_source.read_contract`, validates its qualified selected14
profile, and joins the selected pin to that contract. It uses the original host
gitlink/ignore/destination guard and requires an existing managed installation.
An absent or unmanaged installation fails with an instruction to complete the
separately authorized original application materialization. HQ takes no source,
cache or installer path options and does not implicitly materialize this SDK.

Both the initial check and the final check invoke the existing original CLI:

```text
<current Python> Scripts/CI/prepare-hanlin-sdk.py
  --sha <committed original application revision>
  --output <original HQ proof path>
  --mode application-v1 --verify-only
```

The ordinary initial output remains `hanlin-sdk-inputs.json`; the final output
remains `hanlin-sdk-inputs-after.json`. Prepared-input reuse passes the explicit
`audit_context="prepared-reuse"` before the build. In application mode only,
that check writes `hanlin-sdk-inputs-before-reuse.json` and its corresponding
`hanlin-sdk-before-reuse.log`. Both checks continue to compare the complete
observed proof with the retained prepared-input report. Legacy packages mode
retains its original arguments and output/log names. The original application
helper requires fresh proof files; no old receipt is overwritten or adopted.
Its verify-only operation checks the actual managed installation and compares
the complete physical observation with its retained original marker. HQ then
requires its returned proof to equal that marker, the committed revision/tree,
product list, selected profile and contract hash. It requires the full installed
acceptance scope, a nonempty physical inventory, the independent prepared-source
hashes, and the exact two original installation receipt hashes. The two native
acceptance flags must be Boolean false. Contract-only, legacy, truncated, altered
profile and claimed-native receipts do not qualify.

The existing exact `before == after` comparison remains unchanged. Thus a
changed physical inventory cannot replace the original proof, and a retained
legacy prepared-input proof cannot become an application-profile proof. All four
original HQ call sites use this same function: prepared-input reuse, initial
preparation, input-only completion and post-compilation verification.

## Exact original dependencies

The immutable918 application contract is
`Scripts/CI/hanlin-application-source.inputs.json`, SHA256
`70b9e94c108645bf8a647b8cf23099b46dc4bb544327c56ca93d84cd2c06d422`.
It names original Hanlin `99cee455f07354153d12e5213e0be68b5bfc37ca`, tree
`72d1e61ebb884a468171e88eae4ccd8f37fb8e02`, the selected14 products and the
qualified87-target profile. The original consumer helper used by the controls
is SHA256 `23214f3c2d36e52d3ef10780f89bb6c017bc20ac6dfb49c28da354dc5289da52`.
These files are retained dependencies, not changed postimages.

The original proof schema is
`maktabah-hanlin-original-application-source-v1`, mode `application-v1`, acceptance
`ORIGINAL_INSTALLATION_AND_PHYSICAL_SOURCE_INVENTORY_ONLY`. Its full inventory
is not replaced by `SOURCE_CONTRACT_VERIFIED`. The separately owned cache
forwarding successor preserves this verify-only interface; no cache options are
forwarded by HQ.

## Focused controls actually executed

At03:25 UTC on2026-12-03, the same three changed-risk controls failed against the
immutable918 HQ body: it omitted the explicit application/verify-only flags,
accepted the constructed unmarked installation through the doubled external
boundary, and accepted a constructed contract-only receipt. Baseline exit was1,
with three assertion failures and no fixture errors.

The corrected HQ body passed all11 focused test methods at03:25:11 UTC, exit0.
They cover initial/final verification dispatch; unmanaged refusal; contract-only
rejection; missing inventory/receipt hashes and altered profile/tree/contract/
acceptance flags; marker and installation-receipt mismatch; changed final
inventory; legacy prepared-proof refusal; unknown mode/wrong pin; unchanged
default and explicit legacy arguments; and original-command failure.

Controls ran on actual Linux as UID1000, Python3.12.16, using real Git, a real
temporary host index/commit, the unchanged original contract/profile validators,
and ordinary filesystem reads. Only HQ's external `logged` command is doubled
to return explicitly constructed receipt data. No preparer process, installer,
network, Swift, Apple command or actual SDK installation was executed. These are
consumer dispatch/rejection controls, not an installed-SDK or native proof. The
existing broad suites and earlier native controls were not replayed.

Raw baseline receipt SHA256:
`21fb461f0444f34806ffa59f37fb851dab686d8c11fa642866deabd57e0499fa`.
Raw candidate receipt SHA256:
`be585f940ca0bf68cd214ecfb7c9ae32c7daca1f46c2ed57732e1b307bf54c2b`.
The separate evidence packet retains both exact commands, numeric exits,
stdout/stderr and source/dependency hashes.

## Prepared-input double-verification correction

Independent review found that the supported prepared-input route verifies the
managed SDK before reuse and again after compilation. Candidate01 used the same
`-after.json` output for both calls. The original application CLI correctly
refuses an existing output, so that route failed on its second check.

One new focused regression was executed on2026-12-03 at04:04:56 UTC against
candidate01: the actual two call expressions selected from HQ `main`, the real
original CLI parser and its exclusive writer reproduced the second-output
refusal, `SystemExit: 2`; the test process exited1. At04:05:09 UTC the identical
case passed against the explicit-context correction, exit0. The case also joins
the two distinct proof/log names, preserves the first file and retained source
proof, and checks that both original calls request verification with no source
or cache options. All11 earlier test method bodies and their actual results
remain retained; they were not rerun.

This regression uses real temporary Git/index and original contract/profile
validation as before. It runs only the two actual HQ call expressions, not the
rest of HQ `main`. The unchanged original CLI body is SHA256
`1c64a13beed56ef538207b119b76081f4389c39512f5fb9ee46a54205e816aa9`.
Only its physical SDK inspection is doubled to the explicitly constructed
receipt. There is no installer, SDK, compiler, Apple or native execution credit.

Raw RED stderr SHA256:
`f9db8af40833cd59175cabc3cbd6eb40459e02d7e9795c1f5b96ab4153edaef9`.
Raw GREEN stderr SHA256:
`f0478a1a9ea6d542c3a1500263f707b790979a91fe5e8e9c3b3ced544b8f01d7`.

## Remaining acceptance

Root must integrate the explicit mode with the reviewed99 gitlink/ignore and
versioned composed Vendor admission, then refresh the original source bindings.
An actual complete managed99 installation must pass its original verification
before HQ can consume it. Current38d distributions retain their historical9bc
scope; this patch grants them no full99 compiled compatibility. Original SDK
export admission, a real App build and native/runtime acceptance remain open.
