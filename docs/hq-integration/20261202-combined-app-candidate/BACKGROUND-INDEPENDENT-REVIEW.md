# Original Background Reading: minimal source intake review

## Decision

The original Background Reading service can be intaken through **three existing runtime paths**, preserving the current protocol additions and all already integrated Action changes. No new source conflict or undeclared runtime prerequisite was found in this bounded review.

The original request named root `4e348035d6480b9f73e36361d48c21dcca598cf5`. Root subsequently integrated the reviewed public-invocation tranche as `3c28c3dd0fa2bd591e3c184ea22e9b13392508c8`. I verified that all three Background/protocol/catalog preimages are byte-identical between those commits and frozen H2 `c7d5cbcef9201c0dfed5d6399b09089d37bb503a`. The exact original hunks were applied **only to strings in memory**, with unique byte-exact context and no fuzz. No product file, index, branch, worktree configuration or producer was changed; no test/compiler/native action was dispatched.

Canonical target: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-next-r3-20261202`.

## Original handoff and donor chain

The original files are under:

`/mnt/development/projects/otzaria-portable-source-stage-20261201/handoff/OTZ-PRO01-Background-Reading-20261202/`

| Original artifact | Bytes | Verified SHA256 |
| --- | ---: | --- |
| H2-SERVICE-INTAKE-20261202-MANIFEST.json | 657 | b61ddd9901a4fb4e5b42ec272ec34b4b358bc82caa92ffe6e36c760fe64042cd |
| H2-SERVICE-INTAKE-20261202.json | 31,942 | 7b3c0d4b8818ee124cfc3a0f22d17c8f6066cd61392eb6c77aaa748c9c8bb663 |
| H2-SERVICE-INTAKE-20261202.md | 4,554 | 270ef7491a7df6a9a3e46a68e0e0b61fef0db5eb5e5da071d824b80ee04ed5ee |

Original owner confirmation is Asana story `1221080814845998`, created 2026-12-02 03:18:37.754 UTC in execution task `1221080522033008`. Its source assertions match the actual Git objects and handoff bytes read here.

The remaining original ordering is:

1. `bf7438ee00f49220e0dd4d0baf6852abc21987ce`, parent `989b22117c736f58b8fd28ce3a335a8e1e965901`: only the service hunk admitting a successful authoritative empty Otzaria catalog.
2. `0cf84851f062f0d689a718665907fa5419ee7f5a`, parent `bf7438ee00f49220e0dd4d0baf6852abc21987ce`: only the three runtime completeness paths below.
3. `1f795da5cebcc2562c3fdffb0dd74eca75cd1d32`, parent `0cf84851f062f0d689a718665907fa5419ee7f5a`: the service reading/preview delta.
4. `2ec12cbaec40f5531380ba71b6c8a309636d8931`: retained control sources and evidence only; it introduces no runtime change or new execution.

The existing original identity chain is already present. Current facade bytes equal `c49aed1371dc906a8c690897dfc2b545be555b8f` at SHA256 `5632d02534353de1ac81202b08964ab1fa57b50bc939274d4777d74a03baadca`; current live bridge equals the same donor at `cce70009409b468d4bd65fa085f99d312fb87fddef3d745a02acbdd053b018ba`. Current ActionExecutor equals original `1f0ef0e481aedf9581b362ad86fee00c4e25d880` at `68524bf1f9cc8d2326af32b29a9ed6f7d0d9681070b01b4be46c62b5df2a7be7`. Do not duplicate those three source intakes.

## Exact three-path projection

| Runtime path | Current bytes / SHA256 | Projected bytes / SHA256 |
| --- | --- | --- |
| Source/ChavrusaText/SystemIntegration/Background/Integration/MaktabahBackgroundLibraryService.swift | 13,680 / b93c5812cc09fdbdd7b9c63897675021d7ee68ef7690896f71e9cd6b95970480 | 26,723 / 99d5b908143761873048e879d5ad7f647e616605630d5ad49f5d85a48cc2f26d |
| Source/LibraryBackend/LibraryBackendProtocols.swift | 8,248 / 178a997bb5f5caba505b38d6ba83238244737556909ca4bd326547a393bbeae1 | 9,146 / 0e17542e293abc2d73a773ff68b3aa40fcb7d669b05cf0cda8be51571146c07d |
| Source/Sefaria/Reading/SefariaHybridCatalogStore.swift | 6,868 / 9e5fb6bdaad8f76130725529fcf1121c2360d589b5715ef1d33138f9cef1aa64 | 7,197 / b84d5813a083aa056957dde38145219dac22e724e5f72ef902d6a7d7abd8d690 |

The service progression is exact: `b93c5812` → original empty-catalog `b8b227a6` → original completeness `2d245fb4` → reviewed reading service `99d5b908`. Both the final service and Hybrid provider equal their original donor files in full.

The protocol file deliberately differs from the whole original 0cf file. Only the original 27-line, 898-byte `LibraryCatalogSnapshot` / `LibraryCatalogSnapshotProviding` addition belongs here. Removing exactly that addition from the projected bytes reproduces **every current protocol byte**, including `LibraryTextVersionIntent`. Replacing the protocol file with the donor's full file would regress the current intent declaration. No new snapshot symbol collision was present in the reviewed current Source tree.

Completeness is a runtime dependency of this exact service. Ordinary discovery may keep the installed subset; completeness-required catalog reconciliation rejects that subset. The original Hybrid provider labels source and retained catalog snapshots complete and installed-work fallback incomplete. The original empty Otzaria success remains authoritative. Omitting this cohort while labelling a reading-only adaptation as tested service `99d5b908` would be inaccurate.

## Why source-only hunks are the minimal intake

A full `bf7438` cherry-pick contains seven paths: one service, three test files and three documentation/receipt files. A full `0cf` cherry-pick contains fourteen paths: three runtime files, two portable SDK verification files, three test files and six documentation/receipt files. Their own deltas do **not** modify `OtzariaGenericBackendAdapter.swift`.

The donor base's GenericBackendAdapter differs from the current adapter in one category-node ID expression inherited from earlier original `29d99ad414f53a3c5e7a276f6992066d3d2426fa`. Reading, TOC, navigation, normalization and source-identity methods are unaffected. Keep the current adapter. A whole R4/R6 transplant, full donor tree copy, category helper import or unrelated project/workflow change is unnecessary.

The absent Spotlight router is inventory-only in the retained service runner: it is read into `original_inputs` but is not added to the compiler file list. The absent `BackgroundCatalogProviderBoundary.swift` is an explicit test fixture read from original 0cf by that runner. Neither is an additional production dependency of the service. The new public-invocation composition and future Menu/Spotlight caller adoption are separate owners and gates.

## Reuse reconciliation and its limits

The independent facts compare all 33 retained default32 input identities against the current target. Twenty-seven match before the source projection; twenty-nine match after it. The four remaining differences are deliberate and classified: the protocol's retained H2 intent, the absent uncompiled router, the category-only adapter difference, and the absent test-only provider boundary.

All **43 declared original Core/Background dependencies match** after accounting for the receipt's already declared original ActionExecutor override. There is no additional dependency mismatch in that join. The original service's `catalog`, `sourceWorks` and `sourceCatalog` method bodies are byte-exact between completeness source 0cf and final reading source 1f795.

I read and verified all five retained reading receipt copies against their actual original RESULT bytes, plus their ten copied raw log hashes. Actual outcomes remain:

| Retained original receipt | Passed | Failed |
| --- | ---: | ---: |
| red-original | 1 | 3 |
| public-v3 | 27 | 2 |
| public-v4-focused | 2 | 1 |
| root-empty-source-focused | 1 | 0 |
| default32-core-fixed | 1 | 0 |

These support the owner's **31 distinct historical passing controls**, not one final 31-case run. The final two focused receipts compile exact service `99d5b908`; earlier successes retain their earlier API/service attribution. The default32 receipt SHA is `d5268e14bc40da710978191a74aa414718cdb77833537cc612b1507454aed032` and uses the original fixed Core already present in root.

Original catalog receipts retain 17/17 service and 11/11 Hybrid controls. Their SHA256 values are respectively `b25a59f181ec3c4fbf7db25b1c874e3153236ee28d288353de0dce9b07fc6b77` and `53ce6756a2c943f7707eb34291d2bc62d73ecfc5a28317f5f1cadde2461dd60f`. They remain portable component evidence with explicit provider/platform boundaries, not production Sefaria/Zayit or Apple acceptance.

No controls were rerun by this reviewer. The in-memory protocol projection has not been compiled as part of the combined Apple application. Original whole-App compilation, affected background/system acceptance and release gates remain required; no router, scene, App Group, signing or TestFlight success follows from this source map.

## Concrete intake recommendation and separate checkpoint

Root can apply the exact original source-only hunks in the declared order, verify the three final hashes above, and retain the original evidence separately. Preserve the current adapter, `LibraryTextVersionIntent`, accepted Action paths, reviewed public invocation source, and root-owned Expo observer. Freeze the resulting candidate through the existing source-bound admission process; do not relabel retained component evidence as a new native execution.

The independent machine-readable record is `READONLY-FACTS.json`, 84,454 bytes, SHA256 `966245a2f91ca4cab5d76878fd596f8069e805e9ac8947d3bf6d74102c592022`, under this review's canonical Google directory. It includes every source hunk, parent, preimage, projected hash, dependency join and retained receipt attribution.

Opportunistic semantic-contract checkpoint: original OTZ-PRO-01 story `1221081236401628`, created 04:16:32.127 UTC, acknowledges immutable 7d8 and assigns only the producer-side trace of original Menu/Spotlight observations. It preserves our original receiver/ticket ownership. No typed caller-witness API has been returned; the existing explicit three-destination semantic refusal remains separate and open.
