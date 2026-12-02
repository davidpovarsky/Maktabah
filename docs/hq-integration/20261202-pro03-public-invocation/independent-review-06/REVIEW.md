# Candidate06 public invocation fence: independent narrow source review

## Decision and scope

The candidate06 delta closes Mini's R2 generic post-callback source-latch finding and R3 Phone module-import finding. I found no blocking defect in the eight changed paths between candidate05 and candidate06.

This is an independent source review of a frozen, **uncommitted** 17-path snapshot on base `4e7262920401d3cc8766b116f854404f45bf0f63`, branch `otz/pro03-public-invocation-20261202`. It is not a whole-App compilation or native acceptance result. Root retains integration ownership. This review made no product changes, reran no controls, and started no native, provider, SDK, signing, or fresh-GET operation.

The author worktree is:
`/mnt/development/projects/worktrees/Maktabah-otz-pro03-public-invocation-20261202`.

The comparison authority is Mini's sealed candidate04/05 review:
`/mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-consumer-20261201/build/debug-consumer-controls-20261201/independent-public-invocation-review-20261202/closed/REVIEW.md`,
12,712 bytes, SHA256 `51147a50e6a9ec7dec237e0af459714eeaf6c03587c803da4ee29fefb4400bda`.

## Exact snapshot custody

The following files are under the author's `build/artifacts/public-invocation-fence-20261202/source-candidate-06/`.

| Artifact | Bytes | SHA256 |
|---|---:|---|
| SOURCE.json | 5,615 | bc7530589a62e3c302f659c591f30a2a335d25e1bcd5aeb9a02129e03da10570 |
| INPUT-PACKET.json | 34,778 | 806042df8139df8c5b85fb2e349f9b7c1539a2377c72d257f5f56e48ab63de54 |
| delta-from-candidate05.diff | 19,178 | 8e0fc5211b768c365f712839248eb558074b3b195aba1084e3081f519c9aba5a |
| source.diff | 115,896 | 379b5a201a9b8ea13ef8e9529bf309559e11766f083c7eaa67ee92bd6e6c3554 |

I independently checked all 17 physical postimages against SOURCE.json, all 17 declared base hashes against Git objects at the exact base, the exact 17-path changed product set, and the author's literal `git diff -- Source` representation against source.diff. All matched. Sixteen full local source copies were also matched to the same snapshot before review. The local CompositionFence.swift is an extracted fixture, not the full routing-composition source; I did not substitute it for the whole file.

The first comparison used `git diff --binary --full-index --no-ext-diff`, producing 116,916 bytes with SHA256 `7701724f8549aa76f025b018531761dae68e673fa6435614c0ebf92c0811c503`. That comparison failed only at the final representation check after all source hashes passed. The author confirmed the default abbreviated-index command, and the corrected comparison matched. The initial failure is retained in READ_ATTEMPT1.json rather than relabelled as a source failure or discarded.

Nine files are byte-identical to candidate05. Their previously reviewed behavior was not reviewed again. The eight changed paths and exact postimages are recorded in READONLY_FACTS.json and summarized below.

## R2: same captured observations reach the original consuming effect

### Generic owner

`NativeComponentRevealOwner.swift` now has an optional capture facet returning the original validator together with an array of `NativeComponentSourceObservation` references. `retainSource` selects that facet once, before the Core await, and stores the exact returned array with the original anchor and validator. The original capture-only facet and its default remain available.

`bindOriginalEffect` requires a nonempty retained array by default. A consuming callback therefore cannot silently fall back to an empty final observation set. The original pending/request/rendering/applied checks remain.

In `render`, the callback-bearing fence runs first. The code then checks the existing presentation revision, current view, pending request/view/render flags, and retained source anchor. Only after those checks does it call `validate()` on each stored observation, immediately before the existing reveal closure. It does not call availability getters, the feature validator, a source provider, or a capture closure in that interval. There is no await between those checks and reveal.

The array cannot be replaced by a fresh capture during that interval: `retainSource` requires an empty source map and no pending request, while the rendering request remains pending. Removing a retained source causes the post-callback anchor guard to fail. Replacing the presentation changes its revision. Existing retirement and pending checks therefore continue to reject these lifecycle changes.

Legacy rendering without the new effect hook keeps its original path. Existing callers of the consuming hook must supply retained observations, except the three deliberately validation-only deep routes described below.

### Factory and parent propagation

| Changed path | Same-source propagation and invalidation |
|---|---|
| NativeComponentRevealOwner.swift | Stores the pre-Core array; rejects an empty consuming array; validates that same array after the callback and before reveal. |
| MaktabahNativeSceneSession.swift | Only AnnotationControls, SearchEntry, and TOCQuery generic wrappers pass `requiresSourceObservations: false`; those wrappers use the validation-only fence, and their original deeper leaves retain the final consuming fence. Other generic owners require observations. |
| MaktabahNativePhoneTOCPresentation.swift | Borrows the existing active parent Source and its `finalEffectObservations`. It does not construct another reader/source proof. Setting that original Source's `valid` to false invalidates those same referenced observations. |
| MaktabahNativeTOCComponents.swift | Phone components return the already retained parent's array. iPad components return the existing capture's claim observation. Existing identity, selection, path, and availability validators remain. |
| MaktabahNativeWorkspacePresentationBinding.swift | Borrows the one retained parent entry and original proof. Its new claim accessor returns the same observation. Proof invalidation now also invalidates that same observation, including retained proofs held after public release. |
| MaktabahNativeSettingsComponents.swift | Keeps the original one-shot source capture and validator; additionally returns its existing retained claim observation. It does not capture a second observation. |
| MaktabahNativeLibraryComponents.swift | Keeps the original model/filter/backend capture and validator; returns the same observation through a new tuple facet. The original capture-only wrapper delegates to it. Its no-op reveal remains unchanged. |
| MaktabahNativeWorkspaceComponents.swift | Profiles forwards the parent's tuple; Overview wraps the existing validator and forwards the parent's same array. Neither factory reconstructs or refreshes observations. |

The pure-latch implementation was read directly from the original source:

- `Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentSourceObservation.swift`: 3,125 bytes, SHA256 `24ff00ddfc80351456bda7270ecb7a5bb48e2029fa9991721e3aa1d8d3a35e3f`.
- `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeComponentBinding.swift`: 8,386 bytes, SHA256 `67b734f8c1a5e2a28b95a5ee7a23625f565a23eee06449b41cd7834f47c47eaf`.

The existing `validate()` takes the Mutex only to read its one-way invalidation Boolean. `invalidate()` only sets that Boolean. Neither executes the caller or feature/provider code under that lock. The app observation's `retainedClaimObservation` returns its stored object, including the original backend publisher's cancellation connection. Candidate06's new render step calls these pure methods; it does not invoke the separate existing `claimIfCurrent` callback API. No new callback-under-lock path was introduced.

These changes address Mini's specific counterexample: the caller callback can invalidate the original feature observation without changing pending/view identities, and the renderer now refuses before Settings scrollTo or another original consuming reveal.

## R3: direct imports

Candidate06 Phone source explicitly imports `ChavrusaUIRoutingHost` within its iOS compilation block. That resolves the source-level missing-import finding for the newly named `NativeComponentSourceObservation` type.

Library and WorkspacePresentation also import that module where their new signatures explicitly name the type. TOC already imported it. This is a source closure conclusion, not a claim that the Apple compiler was run.

## Existing control evidence reconciled, not rerun

I read the actual retained RESULT.json files, checked their exact hashes, checked the original INPUTS.json and log hashes/byte counts, and reconciled their bound source packet. Candidate06 green receipts bind SOURCE06 `bc753058…` and the current generic-owner hash `6adb8825…`. The red receipt retains the candidate05 source packet `1647c928…`.

| Original owner attempt | Actual outcome | RESULT.json SHA256 |
|---|---|---|
| 12: generic-final-latch-red | 1 selected case failed; retained candidate05 baseline | 0d5042d5c6094cb3b97d75f9ef700d2554055bc5694c9e1d194a123a34de389c |
| 13: generic-source-observations | 4 passed: consuming empty-array refusal, legacy one-capture path, callback invalidation, second-latch/deferred-render refusal | 1aa340a3dffca768504a96050970a817faaae86a8c6c6c3ee64843c54c000bc6 |
| 14: session-literals | 10 new Session/literal controls passed | c47ce027a2ce6c007554859c05dc345208d0cd793479c17ecb0890f6a5618079 |
| 15: current-core-render | 1 changed-capture-contract Core/render control passed | 53bbed6fd986347e8d93ceb335d6068c0471daa566a8f75ce30dc4f79b3a3cf7 |

Attempt13's 3,049-byte actual log is `b030ecfa9f13a02c80e9cafd1552afaa77bd484d8f779e573765f49c3a8e436e`; its INPUTS.json is `10c1bf8bd07046d7ff915bfcf7c354e16b424f8f85421d4731805b4401bbe723`. All 17 listed source files match the candidate06 snapshot. Attempts14 and15 bind the same packet and original latch implementation. Their INPUTS/log identities are retained in READONLY_FACTS.json and the raw read receipts.

These controls used genuine original Core/Host or verbatim receiver methods with explicitly synthetic downstream collaborators. Their own receipts say App NOT_BUILT and native/provider NOT_RUN. They do not compile every iOS file in its actual App module, exercise UIKit, prove physical-device behavior, or qualify a provider. I did not rerun the prior unaffected 14 groups or the earlier 20 Core controls.

The bounded read wrapper initially failed because `rg` was absent in the normal ubuntu remote environment; no source operation had occurred. A normal `git grep` read retrieved the exact dependency sources successfully. Both read receipts are retained.

## Limits and next handoff

Mini's R1 same-source leaf findings remain supported by the earlier candidate05 review; this review did not broaden their scope or rerun them. The previously recorded refusal of three semantic destinations in the new public overload remains a separate, explicit integration prerequisite; candidate06 does not claim to implement those typed semantic-source latches.

The source snapshot should be committed by its assigned author without changing these reviewed bytes, then integrated by root against the current product preimages. The whole-file Apple compilation and affected native acceptance remain future gates. No native result can be inferred from this review or the portable controls.

The same-H2 Windows fresh-GET worker remains at `c7d5cbcef9201c0dfed5d6399b09089d37bb503a`. There was no new request or nonce during this review; the old 018814 request was not reused.

