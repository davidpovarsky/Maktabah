# R4 — isolated Spotlight and native Quick Look stage

## Immutable handoff and scope

Working tree: `C:\Users\DAVID\Code\Maktabah-system-stage4-20261130`.
Branch: `codex/system-stage4-20261130`.
Final base: the clean, pushed R3 handoff `591f6bdf4995890ecaef78c80feda2c19e9f5048`.
The worktree was initially created from `4457de8ec012d165d3e855f88fa30901d7df958a`,
including the exact TOC acceptance correction and its separate SDK receipt, then
the unpublished R4 checkpoint was rebased onto the final R3 handoff. The inherited
R3 source contains the exact shared compiler correction `4c3aea0f6`: the unchanged
CleanedTextResult value model and its original consumer memberships, original
LibraryStudyLayoutPreferences membership, and the SDK's Expo launchOptions label.
It also inherits `38ea83e3`: original ReaderDestinationResolver membership and the
verbatim OtzariaDatabaseStorage extraction with every original consumer retained.
The R3 input-control receipt remains independently source-bound to its own inputs.
Cumulative implementation reference: `903b53ba936dff2b9db677769d34e930d426cd72`.
Its Source, Vendor, Podfile, Scripts and Xcode project trees were verified equal
to the initially mapped `ed22f1bd5790e960eb79d31d0bf3be66a721568a`.

The live maintained upstream remains
`bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`;
merge base with the R3 handoff is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
The tree was clean before this ownership note and the scoped implementation.
AGENTS.md, PROJECT_AGENT_GUIDANCE.md, upstream integrity guidance, the existing
Spotlight/routing ownership records, and the R3 handoff were read before edits.

This stage adds complete catalog indexing, the cold Quick Look preview target,
association with the existing book App Entity, and exact receiving-window work
and category routing. It retains the R2 Intents and R3 read-only Action host.
It does not add the R5 note/favorite intents, mutation service, note editor,
cross-process write publication, or Share target. The inherited R2 files under
`Writes/Storage` remain prerequisites for the original shared identity owner;
their presence does not enable native write actions.

## Ownership recorded before application edits

| Paths | Ownership / origin | Necessary change and preserved owner | Validation |
| --- | --- | --- | --- |
| `Source/ChavrusaText/SystemIntegration/Spotlight/**` | DOWNSTREAM_OWNED; exact cumulative R4 source, originally `543749bc3`, `f5d53b249`, `3baaef6b4`, `f5b8c1968` | Reuse full catalog projection, bounded incremental reconciliation, read-only preview cache, native Quick Look adapter and original-route orchestration | Exact Git-object comparison; existing component controls; actual app/OS gates remain separate |
| `Background/Intents/MaktabahBackgroundEntities.swift` | DOWNSTREAM_OWNED | Apply only existing IndexedEntity conformance and metadata initializer; same original identity/query as the seven read-only shortcuts | Narrow diff; app/Intents membership and no mutation declarations |
| `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeLibraryQueryBinding.swift`, `MaktabahNativeRoutingComposition.swift` | DOWNSTREAM_OWNED; existing canonical native routing owners | Reuse original exact-manager mount continuation, original category planner/setters and original query service; no title matching or persisted UI UUID | Existing R4 identity controls; source diff and actual receiving-window acceptance pending |
| `Source/LibraryBackend/LibraryCatalogCategoryIdentity.swift`, `MaktabahBackendAdapter.swift`, `Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift` | DOWNSTREAM_OWNED; shared extraction of existing adapter encodings | Preserve exact original category IDs while making them available to the native owner; inherit every original adapter consumer | Exact source identity; generated memberships and existing encoding/path controls |
| `Source/UI/iOS/MaktabahApp.swift` | SHARED_INTEGRATION_SEAM; present in pinned upstream | Three lifecycle calls only: start, foreground activation, suspension. Indexing stays in the downstream owner | Exact hunk review; original startup/CloudKit/storage behavior retained |
| `Source/UI/iOS/Views/iOSMainView.swift` | SHARED_INTEGRATION_SEAM; present in pinned upstream | Retain scene-local downstream router, forward public searchable-item activity and cancel its lifetime | Exact original R4 hook; no first-window lookup; actual cold/two-window OS delivery pending |
| `Source/iOS-Info.plist` | SHARED_INTEGRATION_SEAM; present in pinned upstream | Export the exact custom catalog UTI used by index attributes and Quick Look; no generic text/file association | Plist and target-resource checks |
| `SystemIntegration/Targets/targets.json`, `engine-sources.txt`, Common catalog | DOWNSTREAM_OWNED | Append only Quick Look, R4 app sources, shared category identity and six R4 strings from the complete four-language catalog | Existing generator; no R5 target or behavior; all inherited target closures preserved |
| `Maktabah.xcodeproj/project.pbxproj` | SHARED_INTEGRATION_SEAM; present in pinned upstream | Regenerate only the reviewed manifest delta with the unchanged original project generator; new scheme is downstream | Parsed exact memberships/settings and original-target preservation; the sole rebase conflict was resolved from the final R3 project by the same generator |
| `Tests/HQ/system-integration/spotlight/**`, this directory | DOWNSTREAM_OWNED | Retain existing source-bound controls/history and record this exact assembly separately | Historic receipts remain historic; no relabeling as native execution |

The original maintained engines, native dependency overlays, Pod/CLI adapters,
per-request text cancellation, app Objective-C++ setting and signing identities
are inherited unchanged from R3. The new Quick Look target explicitly uses the
same Objective-C Swift importer mode as R3 Action; its actual Swift source closure
uses the original Objective-C/C and Apple SDK APIs, while native C++ Pods retain
their original compiler settings. No new dependency version or certificate is used.

## Required verification and evidence boundaries

The separate assembly receipt records exact copied/source-hook Git objects, target
closures, package/resource sets, localization coverage, preserved R2/R3 inputs,
and actual commands/results. The existing projection tests exercise original
models and SQLite with a recording system sink. Routing component tests exercise
the original identity/path/waiter code with explicit publication fixtures.
Neither is actual indexed-content, original hosted-provider, or UI acceptance.

Required native evidence remains: complete real Spotlight indexing/update/delete;
long-press system-hosted Quick Look with the containing app cold; exact work and
category activity delivery to the receiving scene; source switch/stale/error
handling; original renderer language/RTL/compact layout; actual app/extension
linking, signing, and TestFlight processing. Those outcomes remain **NOT_RUN**
until independently observed on the exact assembled source and genuine products.
The separate English menu cases do not establish Hebrew/RTL Spotlight behavior.

Rollback removes this stage's additive module, target, metadata and narrow hooks.
The derived Spotlight projection can be rebuilt from original complete catalogs;
no original corpus, annotation or favorite store is replaced.
