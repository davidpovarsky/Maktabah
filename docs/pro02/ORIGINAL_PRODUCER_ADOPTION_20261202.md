# Original OTZ producer adoption — 2026-12-02

## Scope and custody

This P2-owned successor starts at the current OTZ R2 source, `850af2de6ad1eac7a4f0471ec8b5e0aca3040b7b`, in an isolated worktree. It adopts the original producer owners' checked-lock and caller corrections. It does not replace the database installer, the original search engine, an active OTZ worktree, or the final PRO03 integration authority.

Original owner coordination remains BOOT task [1219682272017128](https://app.asana.com/0/0/1219682272017128); the scoped P2 intake is comment `1221082216621476`. The PRO-02 shared corpus child [1221075583891406](https://app.asana.com/0/0/1221075583891406) remains open for actual paired publication and device acceptance.

## Exact original inputs

| Input | Adoption |
| --- | --- |
| `e1734f471de49c127176e2b934392fe303292de9` | Original checked `ITorahStorageLock` acquisition and original migration/component lock order. |
| `8f62726710b4aca4edeb05c985c7115992940f67` | Original direct caller/error propagation, captured profile, database-before-search ownership, and lexical marker reread. |
| Owner-authored `R2-d747-AccessController.patch` at `8f62726710b4aca4edeb05c985c7115992940f67` | Adapts managed deletion to the current `Bool` selection API. Acquisition happens before the durable bookmark tombstone; failure retains the selected source. |
| `e89426355c2dec704af64d8b8005a0c58b5827d9` | Original interrupted search recovery error propagation and current-source UI failure reporting. |
| `65d0a2625b2aec09d8478b97ba9fc77d751742af` | The two existing cold-search ownership fixture call sites preserve actual lock failures after the API becomes throwing. No new copy of that suite. |

The existing `b4837c45a0748e0b88ecf785e12e0dea2e89cb7c` integrated producer source is the comparison point for the adopted product files. Before the separate Zayit recovery repair, the adopted `ITorahSharedContainer.swift` is byte-identical to it (SHA-256 `a56c6b804e48d936b7365cae216a802525fc95b295f7948af64f64d8d0984cba`), as is `ZayitSearchDistribution.swift` (SHA-256 `df06ccbbdf2c4c1ebe4b45ece1478dabb0b4ebc99057b24abafe795704535d4f`).

The adopted 41,574-byte source patch applied cleanly to R2, and `git diff --check` passed. These are source checks, not compilation or runtime acceptance. Original owner test receipts retain their original source attribution; they have not been relabeled as runs of this successor.

## Current upstream and file classification

Actual upstream main was read from the repository API at `4203de5fd77beb119e5826e039be1a61325f7be0` in [bismillah-100/Maktabah](https://github.com/bismillah-100/Maktabah/tree/4203de5fd77beb119e5826e039be1a61325f7be0). Its `Source` tree contains neither `Otzaria` nor `ZayitSearch`. The local graph contains that commit; the merge base with the isolated R2 baseline is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. No upstream sync was performed and no pre-existing user edits were present in the new worktree.

| Affected path | Ownership and preserved boundary |
| --- | --- |
| `Source/Otzaria/Storage/ITorahSharedContainer.swift` | Existing downstream shared container and publication journal. |
| `Source/Otzaria/Core/OtzariaDatabaseAccessController.swift` | Existing downstream selector; current R2 tombstone and source-retention behavior preserved. |
| `Source/Otzaria/Search/Distribution/OtzariaSearchArtifactInstaller.swift` | Existing downstream search installer; acquisition failure preserves prepared staging. |
| `Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift` | Existing downstream service; original cancellation/error path retained. |
| `Source/Otzaria/Search/OtzariaMagicDictionaryManager.swift` | Existing downstream lexical publisher; no new dictionary engine. |
| `Source/Otzaria/Search/OtzariaSearchIndexManager.swift` | Existing downstream search identity recovery. |
| `Source/Otzaria/Search/OtzariaTextSearchViewModel.swift` | Existing downstream search readiness UI. |
| `Source/ZayitSearch/ZayitSearchDistribution.swift` | Existing downstream Zayit producer; original engine and package validator remain the implementation. |
| `Tests/HQ/cold-search-ownership/OwnershipBoundary.swift`, `OwnershipCases.swift` | Existing downstream fixture callers, adopted unchanged from the original owner correction. |

No upstream UI, project file, entitlement, engine source, corpus bytes, or `OtzariaDatabaseInstaller.swift` is changed by this adoption. The original ability to install/read the database without installing search remains intact.

## Acceptance boundary

The exact PRO-02 specification says: “A01 one downloaded real seforim.db+Zayit generation used by all three signed apps on same iPad, no duplicate corpus downloads; A02 database/index manifests/checksums/profile mismatched rejected; A03 update while two readers, crash rollback”. The same paragraph says: “No mocked fixture counts as real corpus/device acceptance.” Source: `docs/unified-ai-torah-20261201/PRO-02-TORAH.md`, immutable blob `e913a4ad574ba6ddde57b8527e92770622a990c9`.

This adoption fixes real producer ownership/error propagation against the current R2 source. It does not supply an atomic database-plus-index generation publisher, a signed three-app device run, an installed real paired-corpus fixture, or an observed interruption while two real readers remain open. Those gates stay explicit and open.
