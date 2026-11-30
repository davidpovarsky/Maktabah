# R1 native system menus

## Source and ownership

The implementation starts from `914ac2e359a9430999638235dc99e74f4fd951ff` in the isolated Windows branch `codex/system-menus-20261130`. The integration owner separately observed upstream `4203de5fd77beb119e5826e039be1a61325f7be0`; that observation is not a claim that this worktree contains it. This worktree has no `origin/main` ref, so a merge-base against that name cannot be reported.

Before editing, the agent read `AGENTS.md`, `PROJECT_AGENT_GUIDANCE.md`, `docs/architecture/UPSTREAM_INTEGRITY_POLICY.md`, and `docs/ai-team/BRANCH_INTEGRATION.md`. The new `Source/ChavrusaText/SystemIntegration/Menus` module and this evidence directory are downstream additions. The assigned writer does not own or edit the application entry point, original views, navigation manager, PBX project, original localization catalogs, or engine providers.

The unchanged original inputs are `BackendCoordinator.catalog`, `LibraryCatalogNode`, `LibraryPresentationPolicy`, the scene's `iOSNavigationManager`, its selected original `ReaderViewModel` and `BookTOCViewModel`, and `MaktabahNativeSceneSession.retainOriginalWindowObservation`. Opening a catalog work first reuses `QualifiedLocatorStore`, `LibraryReadingUnitPolicy` and the original coordinator's `navigationItems` to select the original saved or initial bounded reading unit. It then uses `ReaderDestinationResolver`, `ActionAppIdentityBridge`, and `MaktabahNativeRoutingComposition.open(public:manager:origin:until:)` with `.inApp`. TOC, paging, tab selection and tab close invoke the original native handlers. There is no parallel catalog, engine, renderer, synthetic book identity, or global first-window lookup.

## Integration hooks owned by the integration agent

1. Add the Swift files and `SystemMenus.xcstrings` to the iOS application target using the existing project-generation convention. The resource table name is `SystemMenus`. No extension target needs these UI files.
2. The app delegate must be a `UIResponder`. The non-Expo branch currently inherits `NSObject`; its narrow integration change is `UIResponder`. The source audit verified the installed `node_modules/expo/ios/AppDelegates/ExpoAppDelegate.swift` declares `ExpoAppDelegate: UIResponder` in the release workspace, so the same hooks apply there. An NSObject-only delegate is not a supported substitute for the responder methods.
3. In each supported responder app delegate, forward the methods below, preserving `super` and existing behavior:

```swift
override func buildMenu(with builder: any UIMenuBuilder) {
    super.buildMenu(with: builder)
    MaktabahSystemMenus.buildMenu(with: builder)
}

@available(iOS 26.0, *)
override func provider(for element: UIDeferredMenuElement) -> UIDeferredMenuElement.Provider? {
    MaktabahSystemMenus.provider(for: element) ?? super.provider(for: element)
}

override func validate(_ command: UICommand) {
    super.validate(command)
    MaktabahSystemMenus.validate(command)
}
```

4. Add the zero-layout registration to the original `iOSMainView` content **inside** the environment provided by `MaktabahNativeRoutingHost`, for example alongside the existing mini-app scene background, before `.modifier(MaktabahNativeRoutingHost(...))`:

```swift
.background(
    MaktabahSystemMenuSceneRegistration(manager: navigationManager)
        .frame(width: 0, height: 0)
)
```

The registration observes that view's window and the existing routing session from its environment. It does not rehost SwiftUI, take first responder, enumerate connected scenes, or fall back to another window.

## Behavior and limits

On iPadOS 26 and later, the Library menu exposes the real book tree through deferred, uncached submenus. The Reader menu exposes the selected reader's original table of contents, including alternate structures. Tabs lists the original tabs of the exact focused window. Static native key commands remain in the menu hierarchy for discoverability and are validated against the focused owner.

Each sibling array is partitioned into at most 40 menu elements. Wide arrays use range submenus; nothing is silently truncated. Child elements are created only when their submenu opens. The original coordinator may return the full catalog because that is its existing API; this change does not claim incremental backend retrieval.

An unknown, ambiguous, replaced, detached or inactive window produces an unavailable item. Content actions retain the original window observation and backend generation. Reader actions additionally retain original tab, book, reader, mode/book publication revisions, and TOC node paths. A source replacement or backend change invalidates old menu content. Actual two-window routing still needs the runtime acceptance below: the normal UIKit target/action probe is a supported dispatch mechanism, but an SDK typecheck does not prove which responder iPadOS uses while a menu is open.

The original TOC loader is reused. Its deferred menu waits up to eight seconds for an already-owned load; after that it shows a localized loading row. A failed original load exposes Retry. Reopening requests fresh content. No callback used by the original TOC screen is replaced.

macOS's existing AppKit menus are not modified by this iOS module. Devices below iPadOS 26 retain their existing UI.

## Verification

`main.swift` is a portable test of the exact presentation partitioner. It verifies contiguous coverage, bounded fanout, boundary sizes, shifted indexes and integer overflow extremes. Windows Swift 6.3.3 compiled it and passed **320,361 checks**. It is not a replacement for an Apple build or UI test.

The Apple audit agent compiled the actual `usingFocus(identifier:shouldCacheItems:)`, `UIDeferredMenuElement.Provider`, `provider(for:)` and `.uncached` skeleton against the installed iOS 27 simulator SDK using Swift 6. This writer also typechecked the **complete unchanged menu Swift files and the intended delegate hook bodies** with Swift 6 against that real SDK, using narrow app contract doubles. This checks UIKit/SwiftUI signatures, actors and availability, and does not prove the actual application graph, behavior or responder selection. The isolated SDK harness is `/var/folders/gc/cfct9cdj5y3fydcmx_32wmjc0000gn/T/maktabah-menus-sdk-wtzafgzm` on the verified Mac. The integration owner's actual application build and native acceptance below remain required.

Required native acceptance before calling R1 delivered:

- Open Library → Book Tree before visiting the library screen; expand several nested categories and a wide range group. Open a real work in each enabled engine, including a non-first catalog entry.
- In two foreground app windows, keep different active books and multiple tabs. Switch the active window with a text field focused and without a text field focused. Verify tree selection, TOC, paging, tab selection and keyboard shortcuts affect only that exact window.
- While a deferred provider is waiting, switch engine, close its scene, replace its original root/session, or move focus to the other window. Old entries must not act on the replacement owner.
- Verify the original selected TOC structure, nested nodes, loading, empty and retry states. Reload or change structure while a submenu is open and verify old node actions are rejected.
- Verify original settings, library, search, history and annotations routes use their normal presentations and exclusions, including an existing modal/editor.
- Verify Hebrew labels, RTL system layout, English labels, keyboard discovery, VoiceOver and pointer interaction. Labels and titles must use the app's selected localization.
- Archive, validate and upload the integration commit. Record the actual TestFlight build and processing status separately from source/test results.
