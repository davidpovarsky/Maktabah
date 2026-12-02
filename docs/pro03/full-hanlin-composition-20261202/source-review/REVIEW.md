# Independent 541 source ownership and lifecycle integration review

## Decision and scope

**SOURCE_ACCEPTABLE_FOR_ROOT_RESOLUTION_WITH_OPEN_NATIVE_AND_SDK_GATES.** No additional source blocker was found against the five conflict resolutions the root integrator specified: preserve TorahInspectorKit `96c94e6d730516982fc51bbdaaf78a0a2ce46963` in all three dependency files; keep the complete accepted MiniApps members and the incoming library-preparation method as separate members of ChatSession; retain the attributed Zayit provenance and limitations. This is an assessment of immutable inputs and an unresolved merge preview, not acceptance of an eventual resolved tree, executable, application, or release.

This reviewer performed read-only source, history, provenance, and retained-receipt inspection. No tests, compiler, installer, SDK materializer, package resolver, new Git network fetch, workflow, Apple operation, source edit, index write, ref write, or merge was run. The root alone owns the merge. OTZ-PRO-03 owns intermediate candidate intake and its one App executor. Unified Documents PRO-03 remains the sole final shared merger and three-app publisher.

| Role | Immutable identity |
|---|---|
| Actual merge base | `4e7262920401d3cc8766b116f854404f45bf0f63` |
| Accepted current source | `8f24ccff34e1b7f9bb7a86d96bde7d23a1949f4a`, tree `086eeebe458572148263cc69a50940082e691183` |
| Original incoming source | `541e120f0371385bc4e4f2eaa93915d22740b980`, tree `b88e2fdee9b89cbc44effe4432b23c1ccc039393` |
| Root's unresolved preview | tree `cd12b05087071ed0339b89dd3cc89485abe1d8e4` |
| Fresh upstream main, provenance only | `bismillah-100/Maktabah` `4203de5fd77beb119e5826e039be1a61325f7be0`, tree `84297735aae2abc831755c3bac57987ff07668a3` |

The current upstream ref and commit were read through the authenticated GitHub connector; raw responses are retained as `LIVE-UPSTREAM-MAIN-REF.json` and `LIVE-UPSTREAM-COMMIT.json`. No upstream synchronization was performed. All repository source reads used immutable commit/tree arguments, disabled lazy fetch and network protocols, and the authorized original owner context. No evolving root working file was read as a candidate.

The exact matrix contains **54 incoming paths, 29 overlaps, 21 paths already byte-identical to accepted 8f24, and 33 distinct incoming paths**. The 29 overlaps are 21 identical paths plus eight distinct paths: five conflicts and three automatic merges. Earlier progress prose said 22 identical/32 distinct; that was a manual counting error. `PROVENANCE-AND-MATRIX.json` and the final `OWNERSHIP-MATRIX.json` retain the actual per-path Git blobs and the corrected counts. No underlying source identity changed.

## Ownership and provenance

The controlling guidance was read from the original 8f24 task context: AGENTS `a746df4023f31a5ec05c8e03f9df3374c6f7ea2bde1f2bbb53805bbbedff4d62`, repository guidance `2c693a6e13a6c878c31bb249f40a01427e74dfc9e29d912a043f4c6dda6ed1c0`, and upstream policy `ce022884d2a28ae5e9186d2a5cddc3f2bf2f6be5a36076240b752c39742bcd63`. The actual exception register and legacy debt record were also read. Broad task authorization covers necessary narrow hooks; it does not make source provenance or native acceptance optional.

`OWNERSHIP-MATRIX.csv` and `.json` cover **every one of the 54 paths**, with base/current/incoming/preview/upstream Git identities, current equality, origin classification, integration owner, affected behavior, and acceptance boundary. The compact grouping below does not replace those exact rows.

| Path family | Classification and original ownership | Required handling |
|---|---|---|
| `Maktabah.xcodeproj/project.pbxproj` and its `Package.resolved` | Upstream-owned project files carrying shared integration seams; both paths exist in fresh upstream main | Keep only necessary downstream registrations/package composition. Preserve accepted app membership, resources, products and Kit96; do not wholesale replace with incoming files. |
| Root `Package.swift` | Downstream application/host harness manifest, absent from fresh upstream main | Resolve the exact intended original package identity and Kit96. This is not permission to upgrade unrelated packages or run the old harness. |
| HanlinHostAdapter files and tests | Downstream original app consumer/adapters; original HostAdapter introduction `5f1dea3215441abeb709713dd174aac3fa57cfd0`; ChatSession/Owner introduction `e75f88b9b03e3ec3835f618e2f43539f6f0b3f67` | Integrate the original producer's lifecycle/Inspector/ExternalBridge closure, keep the accepted MiniApps callbacks and note/read handling, and use the original SDK. No copied agent engine or replacement persistence layer. |
| Native routing Host and root-retirement primitive | Downstream original routing module; Host provenance `d337c60896c6ef24af277697e6012ae1595c0335` from the original handoff | Keep real window identity, synchronous revocation, retained throwing predecessor, and final current-window/source validation. Native3 covers only the original primitive's stated scope. |
| `Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift` | Shared integration seam with demonstrated downstream origination, colocated in the protected Reader family | Keep only original Sheet ownership/identity, AI tool binding and final dismissal hooks. No reader engine or rendering replacement. |
| ActionExecutor / contribution / controls | Downstream original shared ActionCore; original executor introduction `7060be466425ad052faffeef21c309708ac0e506` | Preserve native invocation retirement and integrate original source contribution/worker joins; do not create a parallel dispatcher or infer combined runtime coverage. |
| Otzaria Data/Domain/Reading/SharedCorpus/SharedZayit | Downstream original backend and adapter families | Most incoming bytes already equal accepted current bytes. Preserve the existing SQLite/corpus/reference semantics and original source attribution. |
| Vendor Zayit bridge paths | Protected vendored integration seam; repository bridge introduction `0985b29c6b1ad6d9945b0e3042387ce8853b37c9`, original engine remains external/pinned | These four incoming bridge bytes already equal current bytes. No vendored engine change or new pin is requested by this review. |
| Board, handoffs, source patch and harness | Downstream evidence/coordination and developer tooling | Retain attribution and NOT_RUN limits. A patch document is not another installed Composition; historical pins in a harness are not the current source contract. |

The Reader origin was checked beyond its directory name. Its path is absent from fresh upstream main. Original merge `66dfe13b9ffee428da7ac3fe40ba27d04e1a4b58` introduced blob `1a136ebdd29f8a4c46bbf59bc4b2a5a2bdf6d4f0`; neither parent `65ecf2972821e13047b21c9ce04fe6141ca9387f` nor upstream parent `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4` contained that path. This is evidence of downstream origination at the integration merge, not proof that every line in a later Reader file is independently authored. Its hook remains a shared seam to protect the original Reader interaction model. The exception register's older four-line `iOSReaderView.swift` exception applies to a different path and was not misused as blanket approval.

The new Reader hook keeps the actual outer Sheet owner and a per-presentation UUID; passes the real selected tool, presenter, source scope and original Reader state; acknowledges actual compact/native Sheet dismissal; invalidates the presenter on disappearance; and blocks existing native Inspector navigation while AI is selected. The chat and source-read implementation lives in downstream adapter files. Existing selection, note editor, TOC and source-preservation callbacks must remain intact. The rollback unit is the coupled Reader/Inspector seam and source scope, not deletion of existing Reader behavior.

## The eight distinct overlaps

### Five explicit conflicts

1. **PBX, Package.resolved, root Package.swift:** keep Kit96. Incoming 541 still names Kit968, and its old four-nested-package-to-one-root composition is a source proposal. Preserve the accepted current app's unrelated product/resource membership, including MiniApps, while adding original Inspector/ExternalBridge/TorahInstallation membership. Do not compile `ActionSourceTextContribution` twice: it belongs to original ActionCore package discovery, not the App source phase. Original one-root/full SDK materialization remains owned by the original SDK producer and the already reviewed application contract.
2. **ChatSession:** the conflict is an insertion-location conflict, not mutually exclusive behavior. Preserve all four accepted MiniApps members (`canOpenMiniAppsCatalog`, `openMiniAppsCatalog`, `validateMiniAppsCatalog`, `dismissMiniAppsCatalog`) and incoming `prepareOriginalLibraryBeforeCatalog` as separate complete members. Keep stored assistant services, the original library preparation callback, the once-attempted/once-completed guard, and the incoming revocation task.
3. **Zayit provenance document:** root has independently read the actual 2,711-byte binding `0ceaab9d…` and selects the incoming attributed evidence/limits. This reviewer does not turn that documentation decision into additional engine or app test credit.

### Automatic ChatView union

The preview preserves the existing MiniApps open control, sheet body and captured presentation-ID checks on binding changes and onDismiss. It also adds the original P3 bridge scene above local chat/Inspector sheets, a separate unavailable scene when no owner exists, explicit deployment observation, the modal/embedded presentation distinction, and a bridge-settings projection. No alternate chat renderer or SDK engine is added. The selected external deployment remains nil unless a verified original deployment owner supplies it; the view does not invent OAuth configuration or connection authority.

Keeping the bridge scene above sheets is necessary for its original external factory to survive local dismissal. Scene owner changes and deployment changes are handled by the original owner, not by copying credentials or transferring a live local SDK Session. This automatic merge still requires UIKit and original SDK compilation/acceptance after exact source composition.

### Automatic ActionExecutor union

The preview is byte-identical to incoming ActionExecutor (`6ea67f639b923df9c7fb605dea944ab0168c59dd1f36f67cdb48f346d5a95a00`). It preserves the accepted native invocation authority, calls/workers, retirementRequested, foreignUsage and quota guards. New per-request `activeWorkers` and waiters augment that lifecycle; they do not replace it.

`executeSourceTextContribution` is native-only, requires original `reader.getSection` with headless presentation, binds the exact executor/request/context, and scopes the callback through the original TaskLocal. The regular execution path still performs permission, work scope, capability, backend generation, budget, ledger, deadline and bounded result checks. A separate contribution UUID joins ledger replay identity so an ordinary replay or a replacement callback cannot inherit the original contribution. Nested ordinary requests do not inherit the consumed callback. Returned references must be unique, bounded, in the original numeric work/revision, and the complete payload remains bounded JSON.

`waitForOriginalWorker` is a join after admission is stopped and execute has been joined. It validates the retained original request and authority, then waits for that same ledger entry's workers. It does not cancel, fabricate worker completion, or reuse its wait as admission. `workerFinished` decrements the per-request count/resumes its waiters and the native invocation worker count before evaluating final native retirement. Because those mutations occur in one actor-isolated synchronous segment, a resumed waiter cannot interleave inside that segment. The existing native owner only drops its matching ledger/budget after calls and workers are both zero and foreign usage is absent.

**Remaining meaningful test gap:** the four new contribution controls cover policy/budget, nested/replay isolation, invalid/oversized return, and late-worker handoff, but use the internal-AI context rather than the native App Intent retirement lifecycle. The three host harness cases also do not qualify the combined native invocation accounting. A focused case on the final resolved exact source should join contribution + `.appIntent` budget ownership + cancelled/late worker + `finishNativeInvocation`, verifying both non-premature retirement and eventual capacity release. This review ran no such case and makes no runtime claim for it.

### Automatic ReaderSourcesInspectorHost union

The preview is byte-identical to incoming InspectorHost (`f35e345420da06bc87eff2c421592c8e005e94f0df3ea56d5376f715e84dd095`). It keeps the original Inspector repository/selection and note/close/new-tab callbacks and adds the original extensible AI capability. The captured source binds the actual Reader, session, repository, content ID, tab/book backend/work/path, backend generation, selected section/segment/line and original Zayit instance. Its validation repeats around caller callbacks and awaits. AI is unavailable for the original peek state, and changing away from a legacy tool explicitly revokes the existing native tool witness.

After original current-work consent activates, the original preparation callback obtains the exact retained provider registry. Numeric `book:<ID>` authorization remains distinct from backend-path corpus identity. A cross-book reference or out-of-range span is refused before registry read; the original Core independently validates the numeric work and returned source. This is original-provider composition, not a second source reader. It requires the original Kit AI capability/context APIs and actual SDK exports; source registration alone does not satisfy those requirements.

## Lifecycle and SDK contract joins

The complete incoming closure is materially larger than the previously reviewed five retirement files. Original ChatOwner, Session, HostAdapter, ExternalBridgeOwner, InspectorEmbedding and TorahInstallation are present in the 54-path set. The previous five-file-on-old-791 rejection must not be copied onto this coherent closure without comparing the actual current inputs.

- ChatSession first revokes UI/history/consent, cancels and retains the actual operation/navigation tasks, and retains one throwing revocation task. That task revokes the original composed host, calls actual SDK `invalidateAndDrain`, joins the retained producer/navigation tasks, then joins original ActionCore session workers. A cancellation request or timeout is not treated as completion. Failed drain stays a replacement barrier.
- ChatOwner keeps the same retained retirement task across repeated callers and publishes it before synchronous callbacks can reenter. Root retirement joins original bridge scene, external authority, local presentation, presentation completion, navigation and local handoff tasks. No successor is admitted merely because its predecessor is hidden.
- Original Inspector dismissal requires actual child removal and, for a continuation, the exact outer dismissal acknowledgement. UIKit containment, real window/scene, foreground state and weak captured ancestor identities detect same-window reparenting. A tool/context retirement without an outer-dismissal continuation does not manufacture that acknowledgement. Nested native sheets are dismissed before child physical detachment is acknowledged.
- Original ExternalBridge retains its original adapter/dispatcher and replay history across reconnects, captures opaque Composition source before local dismissal, then requires physical dismissal and original drains before creating a fresh session. The source comparator is identity-only; it does not issue a source revision, permission, or current-work grant. Unconfigured external deployment remains unavailable rather than fabricated.
- NativeRoutingRootRetirement uses the actual window as a weak identity key. It revokes synchronously, retains and joins every original throwing predecessor, rejects stale completion/reentrancy and keeps failed predecessor state across future replacement requests. Other windows have independent predecessors.

Required original APIs include Kit `TorahStudyToolID`, `TorahInspectorAICapability`/`TorahInspectorAIContext` and actions-based Inspector entry; SDK `HanlinAgentSession.invalidateAndDrain`, original Application/assistant services, ExternalBridge/UI and Torah tools; Composition's already reviewed opaque `prepareHanlinSource`, validation/retirement and identity comparator; adapter `installReadOnlyTorah`, `waitForOriginalSessionWorkers` and its retained execution records; and original Core `executeSourceTextContribution`/`waitForOriginalWorker`.

The current historical 9bc/38d binary route cannot be relabelled as this fuller application export. Coherent public SDK99 and its original selected14 source graph/application contract were reviewed separately; that is source/graph evidence, not compiled interface or consumer App acceptance. Keep Kit96 authoritative. The source owner must bind the eventual real package exports, source pins, code ownership and binary/admission evidence to the frozen resolved consumer. No SDK generation or producer was duplicated here.

**MiniApps limit remains open:** accepted f4 catalog source uses identity/generation and before/after-await fences to prevent stale return publication. Closing it retires the child and cancels its publication task. That does not prove cancellation/drain or rollback inside the original opaque launch. Original Library Open can use unstructured work; NativeScript/Expo/JSC may start before returning AnyView; the convenience transfer route can call the original global transfer directly. Retained process AssistantServices preparation is not child-owned work. Therefore the combined Chat/Inspector retirement gate must not claim MiniApps engine/transfer drain. This limit is preserved from the accepted independent consumer review `abc6e68492a83d5f9eed02d2d61b25e02562d4a4a2b094965ac13cb68138cae1`, reaffirmed by its original worker without another probe or test.

## Reused Native3 evidence: exact credit and limit

The original public packet is TorahInspectorKit commit `1c2d89b7c14aefb363977e3269975c406cd0edb5`, directory `docs/unified-ai-torah-20261202/native-root3-kit4-paired7`. Prior independent review and its 43-member manifest are retained at `/mnt/development/projects/evidence/otz-pro03-hanlin-20261201/root541-retirement-source-review-20261202`: REVIEW SHA `0407d6ce4d324735d3b61ab416f5ffe87a974fd5b67e84e76c04af0ab427f9b3`, manifest `4ad584122fbef0ed68968feeb320cb1dc568f689de24fd822e7c7af513c00458`. The original raw-custody addendum is `6551d57a94039212c5e40102cc621bdd4f75578131a8839163159e2c55bab952`.

This reviewer read and rehashed the actual original log, wrapper result, qualification, launch and custody metadata. The original log is 3,985 bytes / `e2df78cf1b2362e9155aface096f7384bde4368acf0d779c17809dae0d1c9464`. It reports a 41.01-second native package build and these three XCTest methods passing, with 0 failures/0 skips and 0.009-second selected-suite runtime:

1. `testFailedOriginalDrainStaysBlockingAcrossRepeatedRootReplacement`
2. `testHeldOriginalDrainBlocksReplacementButNotAnotherWindow`
3. `testStaleCompletionAndDisappearanceCannotPublishOrRetireSuccessor`

The genuine wrapper result remains **exit97**, SHA `bf7e76e57413d1f21f5770a3750751786c8ceb27b8efd7d5915f9feb12850a6e`, because the requested XCTest XML was absent. Qualification `77edcb5066dc6ff29ab5272ad3dcb46f7277bc913f4fd6761eedd14c2e46ca11` distinguishes native command success from collection failure. The alternate SwiftTesting XML contains zero cases and adds no credit. No XML was fabricated and no test was rerun.

The prior original 231-input audit already proves 231/231 equal to incoming541; it was reused rather than rerun. Current inspected primitive `2f213a663853944a92046201bf46ecc6af4a9e15b4deb564eef407db0cac6201`, tests `b95195bf350e3f4b61cac299f99de71cbc3de35d9767ddcf741c5811be9f9377`, and three original package manifest hashes exactly match the retained audit. This is reusable evidence for the unchanged primitive's real native package execution and the original compilation scope. It does not establish full current merged-package equivalence, because the larger consumer and related source tree differ.

The primitive imports Foundation/Observation only. ChatOwner is not among those231 inputs. The recorded native Host source sits in Integration outside package Sources. Consequently Native3 does not qualify actual ChatOwner/SDK drain, UIKit containment, Inspector Sheet continuation, ExternalBridge/OAuth, MiniApps engines, actual corpus/providers, signed-device behavior, or current App compilation.

The old host3 harness is a different boundary: it hard-pins f74 SDK and Kit968, and excludes HanlinApplication, app assistant facade, UIKit owner, ExternalBridge and Composition. Its source documentation says NOT_RUN. Replaying it on current source would be a pin regression, not a focused acceptance shortcut. The five newly added Inspector lifecycle tests are also not an executed UIKit/App receipt. Keep their actual original limits intact.

## Next concrete action and acceptance boundary

Root may resolve the five named conflicts and freeze the real resulting commit/tree, preserving accepted Library/Reader/Kit96/MiniApps source and the original incoming lifecycle closure. Then perform one final source join against that frozen result. The immediate useful focused control is the combined ActionExecutor accounting case described above; unchanged primitive Native3 and the21 identical-source rows do not need duplicate execution.

Before any eventual application acceptance, bind the complete original SDK source/export and single-provider ownership, original current-source/admission checks, actual UIKit/root/Inspector/ExternalBridge behavior, real read-consent/source citations, and original MiniApps engine lifecycle. A source-only review, the old38d Debug packet, or Native3 alone cannot close these gates. Root retains the execution decision and the original SDK owners retain production.

## Evidence handling

An initial large read-only source packet was truncated by the Sentinel transport even though its flag reported `output_truncated:false`; it is retained as incomplete and was not decoded/repaired or used as authoritative source. A second overlarge local-response guard failed before emitting its packet. The exact needed files were subsequently read in bounded immutable groups with original byte lengths/SHA validation. These transport failures are preserved alongside successful source custody; no permission, trust, source or acceptance gate was changed to bypass them.

The final manifest binds the ownership matrix, immutable source copies/diffs, live upstream responses, provenance commands and original native receipts. All conclusions above refer to those exact inputs, never to the root's evolving merge.
