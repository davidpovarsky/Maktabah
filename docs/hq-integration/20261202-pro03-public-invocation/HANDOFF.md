# Original public invocation and final native effect fences

## Outcome and intake status

This isolated source tranche preserves the original caller invocation, source predicate, deadline, scene and registration from the new public navigation entry point through the original Core/native path. It adds final checks at the original native setters, renderer calls and deferred field operations. It does not introduce a navigation engine, draft store, SDK copy, new grant or provider substitute.

The source is based on `4e7262920401d3cc8766b116f854404f45bf0f63` in branch `otz/pro03-public-invocation-20261202`. The canonical worktree is `/mnt/development/projects/worktrees/Maktabah-otz-pro03-public-invocation-20261202`. Candidate06 is the frozen seventeen-file product manifest `SOURCE.json`, SHA256 `bc7530589a62e3c302f659c591f30a2a335d25e1bcd5aeb9a02129e03da10570`.

**This is source-qualified work, pending original Apple/App acceptance.** No App, provider, simulator, device, archive, signing or release execution belongs to this tranche. Root remains the sole integrator and native queue owner. Its H2 source and outputs are separate; this branch has not been relabelled as an H2 build.

The original semantic Sefaria JS destinations remain explicitly blocked in the new opaque-caller overload pending a typed, originally captured caller source witness. Existing legacy APIs retain their prior behavior. Root is coordinating that producer contract with OTZ-PRO-01; this tranche does not claim those three destinations complete.

## Original API and ownership

The additive internal app entry point in `MaktabahNativeRoutingComposition.swift` is:

```swift
func open(public intent: PublicNavigationSpecV2,
          manager: iOSNavigationManager,
          invocation: ActionPortInvocation,
          origin: ActionOrigin = .deepLink,
          validateSource: @escaping @MainActor () throws -> Void)
    async throws -> UISceneAcknowledgement
```

It keeps the caller's exact request ID, backend snapshot and absolute deadline. It finds one already registered manager/session/binding/lease synchronously, retains only a bounded invocation object, waits for that exact window, and supplies the original snapshot to the existing private public-route path. It does not refresh authority after mounting.

The existing `open(public:manager:origin:until:)` body is retained byte-for-byte. Original system caller helpers `sessionForSystemNavigation(manager:until:)` and `systemNavigationSnapshot()` are narrow source donations from `7da04c7494e440e66c3dfe7292be4e3403b781ca`; their exact combined source hash is `fbbe1ed8ac1717639f1a51e1d4f56429c15ea1555fe6b1c39e3303a1fb9e8b0f`. No cumulative donor branch was merged. The three Menu/Spotlight/Reading caller files remain owned by OTZ-PRO-01 and were not edited here.

One stable forwarding driver belongs to each original registration lifetime. The original Session and bounded request are weak references in that driver. Registration, unregistration and cleanup use the same exact forwarding object. Default protocol operations still delegate to the original Session.

The existing Core reader sink binds the actual Core-delivered invocation only after the original pending scene/content/context checks. This accommodates the original Core deadline transport's millisecond rounding without substituting a new invocation. The caller's original absolute deadline remains mandatory independently of the delivered tuple.

## Effect ordering and original sources

The transient invocation has one-way phases for admission, apply, deferred first effect, original parent effect, terminal selection, completion and retirement. Validation-only callbacks do not consume the original source predicate. A real first effect consumes that predicate; subsequent statements in the same admitted original operation retain the caller deadline, backend, exact scene and context checks. They do not treat the action's own legitimate publication as an unrelated caller-source change.

The original Reader-tab/Workspace parent-then-selection operation uses the same preparation twice in distinct phases. A first parent effect cannot be reused, selection cannot precede its parent, and replay or caught recursive admission retires the request. The old pre-parent source predicate is not rerun after the original parent has legitimately published its result.

Final receiver hooks are additive to the original implementations:

| Original boundary | Placement and evidence |
| --- | --- |
| SceneBindings roots and Reader | Before the original State setters, selected-book/mode operations and Reader load/presentation calls. |
| Phone TOC | Before original reader parent literals and before the original registered TOC presentation callback. |
| Workspace | Before viewer selection, sidebar/chrome changes and the original owned setter allowance. |
| Saved results | Before the original publication permit and before the original result reveal. |
| Annotation controls | Before original scroll/focus; no AnnotationEditorVC, editor store or persistence rewrite. |
| Search input | Before original parent setters and actual field focus inside the original renderer. |
| TOC query | The original field's final validator is followed by the new fence before activation/focus becomes eligible. |
| TOC parent publication | The fence runs before the existing pure final latches and publisher arm. No new callback is placed between arm and the original literal. |
| Inspector | The new fence is followed by the original pure Reader identity check before the existing inspector-visible setter. |
| Native Sefaria root | Before the original surface lease acquisition; semantic JS ticket authority is explicitly separate. |

The final callbacks can themselves observe a backend publication. Therefore checking only pending identity after those callbacks is insufficient. Candidate05 closes the same original one-way observations at Phone, Search and SavedResults. Phone retains both its existing native source observation and the original TOC observation; Search retains its native observation and the original Combine match-mode observation; SavedResults retains its existing native observation. The TOC facade returns the same original `retainedClaimObservation`. Its capture/validation body normalizes byte-for-byte to the original body. No replacement observation is constructed.

Candidate06 carries the same original observations into the existing `NativeComponentRevealOwner`. Its additive optional `captureSourceWithObservations` tuple port preserves the prior `captureSource` API and calls only one source capture. Consuming generic fences require a nonempty original observation list. The original Settings, Library, TOC and Workspace profiles/overview factories supply those retained observations. Annotation, Search input and TOC query are explicitly validation-only at the generic owner because their deeper original leaf owns the actual consuming fence.

After the final generic callback, the owner checks the same presentation/view/pending identities and performs only the original mutex-backed observation `validate()` calls before invoking the original reveal. Phone and Workspace retirement invalidate the same exposed observations. Phone, Library and Workspace source files import the original module wherever they explicitly name its observation type.

## Executed controls and retained failures

The complete machine-readable index is `RECEIPTS.json`. It is derived from retained raw outputs; no compiler or test was rerun to repair a receipt. The canonical raw evidence directory is:

`/mnt/development/projects/worktrees/Maktabah-otz-pro03-public-invocation-20261202/build/artifacts/public-invocation-fence-20261202/`

All executions used the verified Google Swift 6.4.3 x86_64 toolchain and the original local ActionCore, UIRouting and Host modules. The only modified portable module source is the declared original `NativeComponentRevealOwner`. Original native fixtures and Core commands are source-pinned; synthetic State/manager/view collaborators are clearly identified. Extracted production methods are recorded with exact source and method hashes. These are not mock App acceptance or native UI evidence.

| Attempt | Actual selected scope and result |
| --- | --- |
| 01 | Original unfenced Core/orchestrator baseline: one method, six reproduced source/backend race failures. |
| 02 | Initial invocation fence: 14 methods, 13 passed; one real Core reader transport tuple mismatch failed. |
| 03 | Only that failed reader positive after the exact delivered tuple fix: passed. |
| 04 | Two new reader delivery/default boundary methods: passed. |
| 05 | Original parent-then-selection regression: one method, two failures after the parent effect. |
| 06 | Four new same-preparation parent/selection controls: passed. |
| 07 | Original generic renderer's inner validation race: one method, four failed assertions across immediate/deferred rendering. The initial fixture's descriptor mismatch is retained and disclosed. |
| 08 | That race with the exact original prepared descriptor and candidate04 fence: one method passed. |
| 09 | New leaf fixture compilation failed before tests: four missing MainActor annotations in synthetic fixture types. No product pass or test result is attributed to it. |
| 10 | Fifteen new exact-method leaf controls: fourteen passed; Phone/Search/Saved final-observation group failed with six assertions. |
| 11 | Only the failed group plus one new second-latch/positive group: two passed on candidate05. |
| 12 | Independent generic final-feature-latch finding reproduced through the actual original owner: one method failed, one reveal escaped. |
| 13 | Candidate06 generic owner: four passed, including the repaired race, legacy capture behavior, required-source admission and deferred second-latch retirement. |
| 14 | Ten new original Session/literal methods: all passed, using real original Core commands. |
| 15 | One original Core-to-render integration case rebound to the now-required genuine observation facet: immediate/deferred source races both blocked. This targeted repetition is due to the changed admission contract; no prior twenty-case suite was replayed. |

Across this retained development chain, 51 distinct focused methods have passed. This is **not** a claim that one 51-case suite ran on candidate06. Candidate06 directly executed the four generic methods, ten Session/literal methods and the one rebound Core/render method. Prior receipts remain tied to their original source snapshots; `REUSE.json` states the exact method/path comparisons and the narrower basis for reuse.

The final ten source files changed since candidate04 passed a Google Swift frontend syntax parse with the iOS target selected; seven unchanged files retain the earlier syntax receipt. This is syntax-only evidence. It does not prove UIKit imports, macro expansion, Apple SDK semantic compilation or App linkage. The new generic owner was actually compiled by the original portable Host module in attempts13–15.

Warnings are retained rather than hidden: earlier combined fixtures emitted two weak-variable warnings; attempt14 emitted one captured mutable Bool warning in a synthetic test fixture. The source controls are not described as warning-free as a group. No product compiler warning has been inferred from those fixture warnings.

## Independent review and open acceptance

Mini's immutable review of candidate04 and the narrow candidate05 repair is retained at:

`/mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-consumer-20261201/build/debug-consumer-controls-20261201/independent-public-invocation-review-20261202/closed/REVIEW.md`

SHA256: `51147a50e6a9ec7dec237e0af459714eeaf6c03587c803da4ee29fefb4400bda`.

It distinguishes the author-discovered three-leaf observation failure from its independent generic Settings scroll/source finding and Phone module-import finding. Candidate06 addresses those two latter findings. The SDK worker's completed independent review closes R2/R3 at the source level with no blocking finding in the eight-path candidate05-to-06 delta. Its exact review is preserved at `independent-review-06/REVIEW.md`, 11,598 bytes, SHA256 `4b77937e230cc2edd50e7b40b8e68103c888db85ea85a572d96c3640a3b806c0`, with its original facts alongside. The reviewer verified the current seventeen product postimages, original base hashes, exact diff and actual attempts12–15 receipts without rerunning them. Root owns intake and any remaining original Apple acceptance.

The new overload explicitly returns `public_semantic_source_latch_required` for `native.sefariaEmbedded.library`, `native.sefariaEmbedded.topics` and `native.sefariaEmbedded.learningSchedules`. The original semantic ticket consumes fixed runtime, root and original-component observations under locks. An opaque MainActor closure cannot be run there, and ticket preparation cannot be called an effect. Root has requested a typed caller-owned observation retained before the first binding/Core await. No semantic ticket code was changed. The nonpublic dedication destination is not claimed as a public target.

Required next gates are the original producer's typed semantic source contract, source intake by root, an actual Apple/App compile of the admitted combined candidate, and original native acceptance of the affected routes. Current saved source, Hanlin continuation, notes, SDK pins and first H2 release gates retain their separate ownership and receipts. No success state is inferred from a task checkbox or handoff.

## Reproduction and preservation

The committed `Tests/HQ/public-invocation-fence-20261202` inputs preserve versioned runners/templates, including the failed fixture version. Their base and source-packet guards intentionally prevent replay against arbitrary newer source. To reproduce a particular historical attempt, use a fresh isolated checkout of the recorded base, restore only that attempt's exact source packet and matching test inputs, and use its recorded command. A new candidate requires a new versioned receipt; never overwrite a retained attempt directory.

Raw logs, input/extraction manifests, source-candidate diffs and donor checks remain in the canonical Google evidence tree. The closed evidence archive and its restore/hash receipt are tracked separately from Git source and from native build artifacts. No evidence archive encryption, upload or restore is claimed until its actual receipt exists. No other agent's data, caches, source or artifacts were deleted.
