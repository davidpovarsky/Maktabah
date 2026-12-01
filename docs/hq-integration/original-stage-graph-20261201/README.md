# Original R1–R6 product snapshots

This handoff preserves the original product snapshots and retained source-binding receipts for OTZ-PRO03 integration. The audit is read-only. It did not prepare another source binding, rerun a gate, compose a product tree, or execute Apple builds.

[ORIGINAL_STAGE_GRAPH.json](ORIGINAL_STAGE_GRAPH.json) is the machine-readable authority for the recovered graph, tree IDs, actual Git parents, manifest provenance, receipt paths and qualification limits. Its SHA256 is `67ca082e791705b36325d710947a1203106df1ab7a00a42afa3a89d7b6c0227b`.

## Snapshot identity

| Stage | Original source commit | Actual Git parent |
|---|---|---|
| R1 | `cfda7f576b19c4507597c1bd48f36747b3627e81` | `22ff243b99419343dabdb5ba873ff66ecaa5a26d` |
| R2 | `cc045dd18f56b5095fdaf9f492e0cfe8aafaa464` | `43bba4eb5363a661c8f3e17b6874d88acacdcf7f` |
| R3 | `744dc7b7cb053e9e9a947fc1a4e415db9ccfaaa3` | `58537ec07b00f49b2e02a1808e7d5059304142af` |
| R4 | `3b0d841dd317ad622ccdf4cccd5ed9866655c2fd` | `957107eab12ffb4ade7783b1d98a26a6f0486c42` |
| R5 | `5545cd01d840d6e8fa54cd29b661df3b581b8e36` | `a4308bb8e91a79bfe83dafb35a9ff95d2d6ecd11` |
| R6 | `119da35656b330d98c171520fcd3212cc034c20a` | `b66711f582362e8264661b590b5d137eabef3d08` |

None of the five adjacent stage pairs is an ancestor relation. Their numbering defines an ordered snapshot comparison. The final tip commits themselves change only 3, 1, 1, 1, 1 and 1 paths respectively relative to their actual parents. Cherry-picking those six tip commits does not import the stages.

## Exact product inventories

The original manifest defines four product roots: `Source`, `Vendor`, `Maktabah.xcodeproj` and `Maktabah-iOSUITests`. Each inventory records every changed path within those roots, its status, before/after blob or tree object IDs, and Git file modes. Rename detection is disabled. Scripts, Tests/HQ and documentation are outside this product inventory; the source-binding and retained receipt locators are recorded separately.

| Ordered comparison | Product paths | Added / modified | Inventory |
|---|---:|---:|---|
| R1 to R2 | 114 | 64 / 50 | [r1-to-r2-product-delta.json](r1-to-r2-product-delta.json) |
| R2 to R3 | 23 | 15 / 8 | [r2-to-r3-product-delta.json](r2-to-r3-product-delta.json) |
| R3 to R4 | 31 | 19 / 12 | [r3-to-r4-product-delta.json](r3-to-r4-product-delta.json) |
| R4 to R5 | 42 | 18 / 24 | [r4-to-r5-product-delta.json](r4-to-r5-product-delta.json) |
| R5 to R6 | 28 | 19 / 9 | [r5-to-r6-product-delta.json](r5-to-r6-product-delta.json) |

The graph includes SHA256 and byte length for all five inventories. The files here preserve the exact bytes of the Google evidence copies. Absolute paths inside the JSON identify those original custody locations; the same named sibling files are included in this commit.

Use the before/after object IDs to review conflicts against the receiving integration tree. Preserve changes owned by the other tracks. A stage number does not authorize replacing their files or assuming an earlier stage is a Git ancestor.

## Manifest scope

At all six original tips, `Scripts/CI/final-integration-source.inputs.json` has SHA256 `6ba897e8449a55aee68ab86acf98127b970ae1ffdbc95c478e28e9b1fc209152` and binds the older source `85c5f50c4b1ed54aafd41a9c5d0d1b1652cb2a2f`. Those stale in-tree manifests do not qualify these six tips.

Existing prepared R2–R6 metadata carriers bind the requested original source tips exactly. Their four product trees are identical to the corresponding source snapshots. The graph includes the manifest and preparation receipt paths, full hashes, byte checks against carrier blobs, and retained original verifier results.

| Stage | Prepared metadata carrier | Retained product rows |
|---|---|---:|
| R2 | `690ac89c00c18bd7c8f8aa234ae398035b592b4b` | 457 |
| R3 | `cf72ccf6c07b5425a06ee909279b90a24c90b0af` | 474 |
| R4 | `989b22117c736f58b8fd28ce3a335a8e1e965901` | 493 |
| R5 | `c337e4ce3934b99293ee9949a6b867062f69354f` | 513 |
| R6 | `cf1557d2e4a6a5509a0b5ad17c324709058ea6b2` | 532 |

These retained PASS receipts use original verifier SHA256 `f5185dd3ebde805bf50b7eb026d73d1d8d88a6c9382977f382658fb782042d55`. They establish source binding. They retain the requirement for a new native build and runtime acceptance. They do not establish a signed App Group runtime, hosted system UI, or TestFlight delivery.

The metadata carriers are receipt locators and are excluded from the six-node product graph.

## Historical R1 qualification

R1 has a separate historical source and custody chain: `122df2d2b908695ea7b302b3721fb9c21da3ce80` → `89b02fd84c882bded8e3530a2e64b05af5e17713` → `099c0a3aa033758f22891c92efccd4b3871e02c2` → `47fd32c143cb8b61006a9179b272fda35ce48db5`. The audit independently read all four commits and verified their product tree identities. The latter three retain manifest SHA256 `8af22365d881a4e4b746578ac34d2d42876ec204d6f94a01cbc0e07e9889565c`, bound to `122df2d2b908695ea7b302b3721fb9c21da3ce80`.

The parent coordinator reported the historical 372-row gate PASS on `89b02fd84c882bded8e3530a2e64b05af5e17713`, job `job_f541144073b6`, at 2026-12-01 09:11:53 UTC, using the earlier validator whose hash begins `51284c1a`. This audit did not reread that Windows gate result. Its scope is preserved as reported and is not assigned to cfda, 099, 47fd or a later composed source. **No cfda f518 gate receipt is known.**

OTZ-PRO03's aa40 intermediate is a new receiving integration root, not an original R1 manifest carrier.

## Later patches and receiving trees

The 2026-12-01 menu, Share cancellation, and catalog-completeness changes are separate overlays. They are excluded from these original source inventories. This documentation-only handoff is rooted at published R4 patch commit `0cf84851f062f0d689a718665907fa5419ee7f5a` for repository custody; that parent does not change the graph's original source identities.

A receiving tree that combines an original stage with those patches and changes from other owners needs its own exact source binding and the appropriate remaining acceptance. No existing receipt automatically qualifies that composition.
