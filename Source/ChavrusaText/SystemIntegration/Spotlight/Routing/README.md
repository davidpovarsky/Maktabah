# Original native navigation from Spotlight

## Ownership recorded before edits

Worktree `Maktabah-system-spotlight-routing-20261130`, branch
`codex/system-spotlight-routing-20261130`, immutable base
`f5d53b249486c439e9941c8107bedbf47a184161`. The initial tree is clean.
Live maintained upstream HEAD was rechecked as
`bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`;
merge base is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.

| File | Classification | Necessary edit and alternative | Verification |
| --- | --- | --- | --- |
| `Source/UI/iOS/Views/iOSMainView.swift` | SHARED_INTEGRATION_SEAM, upstream UI foundation | Receive the public searchable-item activity in this exact scene, retain its downstream router, cancel on disappearance. All parsing/navigation stays outside the original view. | Source diff; exact-window/cold original native acceptance remains required |
| `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift` | DOWNSTREAM_OWNED | Expose the existing exact-manager mount wait and reuse the original library query service factory; no alternate route/executor. | Existing service contracts; integrated native target |
| `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeLibraryQueryBinding.swift` | DOWNSTREAM_OWNED | Resolve a canonical backend/node-ID path using the original unfiltered planner and create a fresh original scope record; use original view/filter setters. Transient UUIDs and translated titles cannot be durable identities. | Exact-path component cases; original query visible acknowledgement |
| `Source/LibraryBackend/LibraryCatalogCategoryIdentity.swift` | DOWNSTREAM_OWNED, additive extraction | Share the existing category-ID encodings of the original source adapters with the original native category owner. | Portable exact encoding/decoding and collision tests |
| `Source/LibraryBackend/MaktabahBackendAdapter.swift` | DOWNSTREAM_OWNED | Call the extracted existing generic category-locator encoder. | Byte-identical identifiers; original adapter target compilation |
| `Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift` | DOWNSTREAM_OWNED | Call the extracted existing Otzaria node-ID encoder. | Byte-identical identifiers; original adapter target compilation |
| `Source/ChavrusaText/SystemIntegration/Spotlight/Routing/**` | DOWNSTREAM_OWNED | Activity lifetime, live catalog validation and original native route orchestration. | Focused source-bound component/SDK gates |
| `Tests/HQ/system-integration/spotlight/routing/**` | DOWNSTREAM_OWNED | Focused routing identity and lifetime acceptance, with explicit boundaries. | Actual source hashes and results |

`git ls-tree` of the pinned upstream contains only iOSMainView among the existing
affected paths; its upstream blob is `ec4d54c3eeb2272a79d8be3bbe843d943368d222`.
The native query/composition paths trace to the existing downstream canonical
category work (`d20002472`, `9549e85f6`). This task does not extend unrelated
legacy divergence in the original root view. The root integrator owns targets,
PBX, metadata, localization catalog, Spotlight indexing and Quick Look lifecycle.

## Required behavior

- Parse only the canonical source-qualified Spotlight identifier and read its
  original derived projection record. Resolve the work/category against the
  live original catalog before navigation.
- Retain the exact receiving manager, mounted native session and UIKit window.
  Cold activation uses the original manager-bound mount continuation. Never
  select a first connected scene or a different foreground window.
- Switch sources through BackendCoordinator's original checked asynchronous
  transaction, with a current-request/window guard before its commit.
- Work navigation uses original bounded reading-unit and section/focus policies,
  then the original public/Core reader route.
- Category navigation matches every canonical node ID in its complete path.
  The original Library planner supplies exact CategoryData objects. The final
  action is the original empty-query/category-scope operation and must receive
  its own visible acknowledgement; preparatory library-root navigation is not
  category success.
- Source/window/request changes, missing categories, ambiguous repeated paths,
  stale projection, and unavailable content produce bounded failure. No title
  matching, persisted native scope UUID, duplicate tree or alternate engine.
- The request has a 30-second original monotonic deadline. Replacement cancels
  and awaits the older receiver operation; disappearance/backgrounding retires
  it. Readiness subscribes to actual Observation publications and the original
  BackendCoordinator Combine publisher, including its will-set ordering.

## Integration contract

The original view retains `MaktabahSpotlightRouter` and forwards only
`CSSearchableItemActionType` through `receive(_:manager:)`; `cancel()` ends its
scene lifetime. The small root view hook contains no parsing or backend logic.

The original composition exposes `sessionForSystemNavigation(manager:until:)`,
`systemNavigationSnapshot()`, and `originalLibraryQueryService(sceneID:)`.
Existing native intents use the same service factory without a scene filter.
The query owner adds `prepareCanonicalCategory(backend:path:validateRequest:)`,
returning its fresh original `ScopeRecord` and a source/window validator. The
caller waits for that owner's actual list publication, then calls the original
service. A ScopeRecord is ephemeral and is never persisted into Spotlight.

Target membership: the three Swift files in this Routing directory belong only
to the main application. `LibraryCatalogCategoryIdentity.swift` belongs to every
target compiling either original source adapter, including the existing system
extensions. The owned edits do not change targets or PBX membership.

New localization keys, both in table `SystemIntegration`:

- `Unable to Open Library Item`
- `This library item could not be opened in this window. Try again.`

## Focused verification

`Tests/HQ/system-integration/spotlight/routing/run_identity.py` executes eleven
groups using the actual catalog models, identity encoder, path resolver and
waiter. Cases cover repeated category names/paths, moved or missing categories,
byte-exact Unicode identity, repeated works, limits/cancellation, original
Observation readiness and original Combine will-set publication. Publication
fixtures exercise the wait mechanism; they are not native owner/provider proof.

`run_sdk.py --package-source-root <original-source-root> --core-module
<qualified-OtzariaActionCore.swiftmodule>` emits the actual original UI-routing
modules and typechecks the new router, projection store and original reader
policies against the iOS 27 simulator SDK in Swift 6. The explicitly named
`NativeSpotlightRouterSDKBoundary.swift` contains nonexecuted declarations for
unrelated app owners. Full query-binding/composition/root-view compilation is
the integrated application's gate, not this focused qualification.

The separate immutable-source validation receipt records input Git blobs,
source/log hashes, SDK identity, commands and the precise acceptance boundaries.

## Evidence limits

Portable identity/algorithm tests and SDK qualification do not prove a hosted
Spotlight tap, complete extension/app linking, actual original native category
visibility, device behavior or TestFlight delivery. Those remain separate gates
on the integrated immutable source.
