# Genuine split Debug SDK admission — source 917570b6

## Scope

This change makes the existing local Debug admission consume the completed original split-host SDK. It preserves the original native verifier, SDK binary/API/resource validation, package-source comparison and unique-module ownership algorithms. It does not grant app, native editor UI or Release acceptance.

The source is `917570b6e00a86235f62261ea31e4f0277f0a42d`, tree `e282a59cc3e45ca257edd743e1b0209960f7b769`. The compiled Debug controller remains `3d6309af1e184636303017c0089cae33b6967b94`. Newer Release controllers are separate identities.

## Real package

The original packager ran successfully in Sentinel job `job_2aebb7511bf5`, 2026-12-08 19:26:58–19:27:58 UTC, on the actual completed distribution and unchanged original producer receipts.

- Archive: `build/original-editor-split-debug-917570b6/framework.zip`
- Size: 638,852,884 bytes
- SHA256: `a0e73a5fc5f7b7b574e7fbe0ae5399b8ae191e3450b027cd3126ebdc7fe51306`
- Qualification SHA256: `74a8b34e2408fd607ca97ba1adc694eec8788cce178ea8019b7049bf8d234830`
- Original manifest SHA256: `66c2e427124c4b45d695a5d2a27bd5435d771276e5d7a60c06f169084b168975`
- Original Hanlin snapshot SHA256: `3068d883b91cbcd3b9cd707ef0edd43798f8d66c27916f2d515c0ab0830106bd`

No SDK rebuild or second expanded distribution was created. The archive and all original local receipts stay outside Git in the owned worktree. The original portable packet uses relative paths and the unchanged local-archive route.

## Why the reader changes

The original archived collector rejects source917 with “Archived native verification requires its exact reviewed current producer”. Its old route expects sourcef34 and one-host postbuild receipts. The real current run has distinct original compiler, independent consumer, finalization and ownership receipts.

The new adapter selects only source917, its exact Debug simulator variant, controller3d and immutable qualification. It verifies each original receipt hash and preserves real compiler NOT_RUN consumer fields; independent consumer evidence supplies the completed qualification. It never invents postbuild fields, aliases Release data or accesses producer paths on the consumer.

The historical f34 selector and original full three-variant Release route remain intact. Current shared ownership uses the same original binary/topology and unique-module algorithms, with an exact new committed cohort review.

The shared-source contract binds actual canonical Hanlin284b and original complete installation proofb3116d. The separate source-metadata owner supplies the strict current Vendor review427b9af and final HQ profile preparation; this change does not rewrite those source gates.

## Focused validation

- Actual completed original receipt fixture: new17 provenance controls PASS.
- Historical archived21 controls preserved:19 passed first; two path-sensitive negative controls initially stopped at the existing canonical-path guard under macOS /var. With an owned canonical TMPDIR, those same two original controls PASS. No source guard or test was weakened.
- Historical ownership19 controls PASS against unchanged old published fixture and original symbol boundaries.
- JSI/Pods peer independently reviewed the three-file provenance change and exact profile/qualification: PASS.
- Current source/ownership controls and actual distribution observation are recorded separately after the committed profile can be loaded. Their output is not claimed by this initial record.

Early setup failures are retained: one Apple Python3.9 import did not reach the collector; one sparse fixture omission did not test historical metadata. They are not native failures or acceptance evidence.

## Handoff

Committed Debug input: `Scripts/CI/original-editor-split-debug-917570b6.inputs.json`.

Root owns canonical app intake, original full host admission, actual HQ/app builds, signing and TestFlight. The intended existing command is the original HQ runner with `--build-for-testing --original-editor-admission Scripts/CI/original-editor-split-debug-917570b6.inputs.json --simulator-data-profile production`.

No owner approval was executed or changed. No protected SDK source, controller, qualification, existing old SDK consumer or signing packet was mutated.
