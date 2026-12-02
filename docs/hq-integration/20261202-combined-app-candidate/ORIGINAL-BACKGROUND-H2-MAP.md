# Background service intake against frozen H2

**Conclusion:** service 1f795 / evidence 2ec can be mapped without a whole R4/R6 copy. The exact reviewed service 99d5 additionally needs the original, separately declared catalog completeness cohort. If H2 scope excludes that cohort, hold this intake; do not equate a reading-only patch on different catalog bytes with the tested service.

Target H2: `c7d5cbcef9201c0dfed5d6399b09089d37bb503a`. Frozen product: `4e7262920401d3cc8766b116f854404f45bf0f63`. Their Source trees have no differences. The retained default-32 receipt is `d5268e14bc40da710978191a74aa414718cdb77833537cc612b1507454aed032`; it remains original evidence, not a new H2 run.

## Six input differences

Of 33 original_inputs in that receipt, 27 match H2 exactly.

| Input | Difference and intake treatment |
| --- | --- |
| Background service | H2 b93c5812 -> original empty-catalog fix b8b227a6 -> original completeness base 2d245fb4 -> reviewed reading service 99d5b908. Preserve that declared dependency chain. |
| Spotlight router | Absent in H2; draft 7a09708b is hash-only inventory and was never compiled. No service runtime prerequisite; keep pending receiver lane separate. |
| LibraryBackendProtocols | H2 contains LibraryTextVersionIntent. Original0cf adds 27 lines for LibraryCatalogSnapshot/LibraryCatalogSnapshotProviding, while its old whole file lacks H2's intent enum. Apply only the additive contract hunk, never copy the whole file. |
| OtzariaGenericBackendAdapter | The sole difference is category-node ID construction from original 29d99ad. Every section/TOC/navigation/normalization/identity slice actually used in the receipt matches H2. Keep the H2 adapter; no category helper intake is needed for these reading consumers. |
| SefariaHybridCatalogStore | Original0cf adds result-bound completeness: source/retained catalogs are complete; installed fallback is a subset. Existing ordinary catalog discovery still returns nodes. Required by the exact service's completeness-required catalog path. |
| BackgroundCatalogProviderBoundary | Test-only file absent from H2. It is an explicit harness boundary, not a production provider. The existing reading runner reads this original 0cf fixture through Git. |

## Minimal original patch order

1. `adbdcd4e146ba498124e99ef75f0ed65847e3e3f`: original facade + live bridge. H2 blobs match its original parent exactly.
2. `c49aed1371dc906a8c690897dfc2b545be555b8f`: same two files. adbd product blobs equal c908 parent blobs; no complete c908 carrier copy is required.
3. `1f0ef0e481aedf9581b362ad86fee00c4e25d880`: ActionExecutor only. H2 is the exact preimage. This and the public-identity chain reuse the existing root map.
4. `bf7438ee00f49220e0dd4d0baf6852abc21987ce`: background service only, admitting authoritative empty Otzaria catalogs. H2 service equals its original parent blob.
5. `0cf84851f062f0d689a718665907fa5419ee7f5a`: the three runtime completeness hunks only: service, LibraryBackendProtocols, SefariaHybridCatalogStore. Keep H2 LibraryTextVersionIntent intact. Its projected protocol hash with the exact original addition is **0e17542e293abc2d73a773ff68b3aa40fcb7d669b05cf0cda8be51571146c07d**; this projection was calculated in memory, not applied or compiled.
6. `1f795da5cebcc2562c3fdffb0dd74eca75cd1d32`: the reading/preview service delta. Steps 4-5 restore its exact original 0cf service preimage; its reviewed output is **99d5b908143761873048e879d5ad7f647e616605630d5ad49f5d85a48cc2f26d**.
7. `2ec12cbaec40f5531380ba71b6c8a309636d8931`: unchanged controls and evidence, with no runtime change or new execution.

The public-identity/Core chain and the catalog cohort are independent until service intake. Do not import the complete original R4/R6 stage, its router, category helper, project changes or unrelated verification scaffolding. The original 0cf portable SDK fixtures are evidence infrastructure, not additional runtime prerequisites.

## Exact scope and qualification

The JSON companion records every original/current blob ID and SHA256, the six differences, five equal original provider/identity slices, original commit parents, and path-scoped ordering. Existing service 17/Hybrid 11 catalog evidence and reading/default32 receipts remain attributed to their original source. The H2-plus-contract projection is not a tested H2 build.

No product or peer file, branch, index, pending Menu/Router candidate or composition was changed. No test, compiler, build or Asana post was performed. Only these handoff documents were written.
