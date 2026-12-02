# Original MiniApps catalog consumer — source tranche

## Status and exact scope

This tranche implements the native catalog entry and its presentation lifetime in four downstream files. It is **source-only**. No Apple compilation, real app execution, SDK preparation, provider/model request, package installation or native acceptance was run for this change.

The isolated branch is `otz/pro03-miniapps-native-catalog-20261202`, based on immutable `8f52d792be1ee86bea003ccdb7e9593b7f54fb2b`. The two original Chat files were verified before editing against `3c7e639ff21e1ddf3f628bcdfaea1ac10b68d79677b7fc66f26a2b3cd9d78cae` and `531a38d8c8651b940b1c02710d1e4e0300c3dd3128ac27933aa6db13de433e66`. Their downstream origin is commit `e75f88b9b03e3ec3835f618e2f43539f6f0b3f67`.

The code requires the **full original Hanlin composition**, with the public APIs verified at `99cee455f07354153d12e5213e0be68b5bfc37ca`. It cannot be adopted into the current 38d AssistantCapabilities SDK profile: that profile excludes the original MiniApps provider/library composition. The active 016/38d App and its original MiniApps3/recovery1 acceptance remain a separate candidate and execution lane.

## What changed

| File | Change and ownership |
|---|---|
| `Source/ChavrusaText/MiniApps/OtzariaMiniAppsCatalogSession.swift` | New downstream presentation lease. Retains the exact existing assistant service and host identity, waits for its original preparation, then wraps the original public catalog/launch/package-management callbacks with the parent's current-owner checks. |
| `Source/ChavrusaText/MiniApps/OtzariaMiniAppsCatalogView.swift` | New thin mount of `HanlinMiniAppsLibrary(services:)`, with native preparation progress and a Close action. The original library owns discovery, package management, transfer UI and engine destinations. |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift` | Holds its own optional catalog lease, creates it only for the configured/current chat, compares exact service/session/presentation identity, and retires only that lease during parent revocation or service replacement. |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift` | Adds a Mini Apps action to the existing capability menu and an item-driven sheet with an exact captured dismissal identity. |

No engine, registry, grant store, persistence layer, editor or catalog was copied. No changes were made to SDK sources, pins, the Xcode project, ChatOwner, the conversation store, MiniAppsCoordinator or the native acceptance drivers.

The entry, Close action and initial failure message reuse existing English/Hebrew translations in `Source/Localizable.xcstrings`. The original library provides its own localized labels and inherits the normal layout direction and accessibility environment. The host adds stable identifiers `otzaria-hanlin-miniapps-catalog`, `otzaria-miniapps-catalog` and `otzaria-miniapps-catalog-close` for later actual UI acceptance.

## Original service and context binding

The existing chat already creates `HanlinAssistantServices.sharedRuntime(...)` and prepares it. The new child retains that exact instance. It does not call `sharedRuntime`, install a configuration, create a replacement application context or supply an empty tool catalog.

The original `HanlinApplicationProcessRuntime` retains the same process owner under its lock and rejects a different configuration, integration policy or model-container identity. The original `RuntimeLifecycleBridge.prepareApplication()` shares its preparation task. Those source contracts allow the child to await the borrowed service without replacing another window's process owner.

The provider comes only from the public `HanlinMiniAppsServices.connectedToHanlin()` extension. This factory composes the original host and platform. The child decorates the existing callback seam; its callbacks do not reconstruct catalog items, installed identities, package records, launch success or authority.

The wrapper checks the original parent before and after asynchronous preparation, catalog refresh and launch. The parent additionally compares the whole `HanlinHostSession`, the exact retained service with `===`, and the presentation UUID, then uses the existing owner/scene/source validation and `requireCurrent()` path. Synchronous package-management construction is checked on both sides as well.

Retirement is one-way. It invalidates the generation and removes the published service callbacks. A late completion cannot revive the retired child. A stale sheet binding or dismissal can clear only its captured UUID, so it cannot retire a newly opened catalog. The child does not call the chat's Close action, alter its draft/transcript/capability attachments or revoke shared runtime services. There is no `onDisappear` retirement that would mistake the original library's own full-screen destination for dismissal of the catalog.

## Precise SDK lifecycle limitation

These fences reject **stale return publication** at the public callback boundary. They do not provide an engine-side transaction or rollback.

The original non-Swift provider starts NativeScript, Expo or ScriptingJSC before returning `AnyView`. The original library's Open action uses an unstructured `Task`. Its convenience initializer also supplies the original transfer UI directly, outside the three wrapped callbacks. Package-management destinations retain the original platform as well.

The consumer therefore does not claim that cancellation or parent revocation undoes an already admitted engine launch, cancels an opaque original task, prevents every internal package/transfer side effect, or proves two-window runtime isolation. It deliberately does not issue a global stop/close call that could affect another window. The original producer must supply or qualify the scoped launch/lifetime/retirement contract; root owns that coordination. Actual two-window, held-launch and child-dismissal acceptance remains required before functional intake.

## What this tranche supplies, and the remaining product work

Once integrated with the coherent original exports, this entry can present the original installed-app catalog, its search/details, package management/import, transfer and real engine launch routes. These are existing original implementations, not new host-owned substitutes.

Package authoring and source-project editing still require the original public developer/authoring facade. This change does not expose internal `MiniAppAuthoringTool` or create a fake authoring interface. Typed MiniApp results in chat and the original in-app Bridge request/notes mount are also separate tranches. The existing external note receiver, atomic receipt and wrong-library recovery are unchanged; no new acceptance is attributed to them here.

## Verification performed

- Exact base commit, branch and two preimages were observed before mutation; the new worktree was clean.
- Source ancestry identifies both edited Chat files as downstream-owned. Only the four reserved product paths changed.
- The actual original public service, provider, library and process-runtime declarations were read and hashed. `API-PROVENANCE.json` binds those bytes and explicitly separates source existence from compiled exports.
- Git whitespace checks were run on the changed source. The initial `--no-index --check` calls for the two new files returned the ordinary difference status 1 with no diagnostics; they are not a test result. Final staged `git diff --cached --check` is recorded separately before commit.
- No mocked UI, alternative SDK, synthetic native receipt or mirrored implementation test was introduced. API compilation, UI and engine behavior remain `NOT_RUN`.

The immutable initial candidate and narrow correction are retained in the owned build evidence directory. Candidate02 makes the identity capture explicit, reuses the existing translated MiniApps error, and explicitly annotates the new SwiftUI mount `@MainActor`. The independent Hanlin review closed with no new blocking consumer finding; its full `REVIEW.md` is SHA256 `abc6e68492a83d5f9eed02d2d61b25e02562d4a4a2b094965ac13cb68138cae1`. `INDEPENDENT-REVIEW.json` records its exact scope and custody separately from the author checks. It grants no compiler, native or SDK-export acceptance.

## Root integration requirements

1. Keep this source on the future composition until the original SDK owner provides a coherent, source-bound full profile that actually exports these APIs and their transitive runtimes/resources. The selected14 source graph is not public-import or App acceptance.
2. Root alone adds the two new Swift files to the **Maktabah-iOS** Sources phase and joins the actual `HanlinMiniAppsUI`/`AI_Hanlin` product ownership. Do not add them to the system extension or macOS targets automatically. The project's membership is explicit.
3. Regenerate the original source/admission metadata for the actual combined candidate. The four-file delta must not be represented as part of an older build or xctestrun.
4. Resolve or qualify the original provider lifecycle boundary and run the focused real-app scenarios in `NATIVE-ACCEPTANCE.md` against that exact SDK/App. Root retains the single App executor and publication ownership.

The old snapshot's PBX contained ten Hanlin package-product declarations, not fourteen: HostContracts, AgentCore, ChatCore, ScriptUI, ChatUI, PresentationKit, RichUI, PlatformContracts, MiniAppsPicker and MiniAppsBridge. The separate selected14 SDK profile is a producer graph selection; it is not that historical PBX count.

## Evidence location

Owned raw evidence: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-miniapps-native-catalog-20261202/build/artifacts/miniapps-native-catalog-20261202/`.

The earlier source/export review remains immutable at `/mnt/development/projects/worktrees/Maktabah-otz-pro03-miniapps-20261201/build/miniapps-readiness-785-99cee-20261202/`; its `REVIEW.md` is SHA256 `84bc408883c8348583bdd5bd0b1235a9f5ca008330d544246c4dd9cb297e0621`.
