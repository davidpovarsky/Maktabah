# Native acceptance source review — successor to bad1

This bounded successor leaves commit `bad1f5250e9320c6c7d41d8c938def7331edbacd` and its historical manifests/receipts immutable. It changes only newly authored acceptance setup/metadata. The original Apple oracle is not rebuilt. Native XCTest SDK typechecking and actual UI execution are still NOT_RUN.

## Empty iPad workspace route

The original enabled iPad composition is sufficient without first opening a book:

- `Source/UI/iOS/Views/iPadLayout.swift`, `workspaceViewerTabContent`, places the detail `VStack` and `iOSReaderTabView` under `Exact9401ViewerToolbar` (lines 145–182). The toolbar modifier has no active-book condition.
- `Source/Features/Reader/iOS/iOSReaderTabView.swift` (lines 28–65) selects either the existing Reader or the original empty `ThemeView`. That conditional only changes the inner content.
- `Source/ChavrusaText/ReaderHost/ReaderSidebarPageCoordinator.swift`, `Exact9401ViewerToolbar` (lines 216–228), always declares the original `reader-tabs-overview` Button. It is disabled until `workspace.attached` is true and the original sidebar exists.
- The same file's `Exact9401WorkspaceLifecycle` attaches the scene workspace without requiring any book. The normal lifecycle awaits the original adapter attachment.
- The original library launcher is the actual Button with identifier `reader-command-palette-launcher` (lines 233–253).

The new setup-only `openOriginalReadyGroupOverview()` waits for the original toolbar or its original native overflow, then waits for that exact overview action to be enabled and hittable. It creates no book, route, app hook, persisted file or accessibility identifier. It retains the old `originalToolbar` helper and every historical test assertion unchanged. Native hittability is still an execution requirement; source composition does not claim a runtime pass. This route is for the existing landscape iPad Inspector selector, not empty-phone acceptance.

## Canonical palette result identity

`Source/ChavrusaText/ToolbarSearch/LibraryCommandPaletteAdapter.swift` (lines 13–23) builds the real library commands from the original book lookup. The command ID is the actual book's backend locator persistence key. The original Sefaria catalog gives Genesis/Psalms a work-level canonical reference equal to their title:

- `Source/Sefaria/Network/SefariaRemoteStore.swift`, `mapCatalog` (lines 877–884).
- `Source/Sefaria/Reading/SefariaHybridCatalogStore.swift` (lines 93–110).
- `Source/LibraryBackend/LibraryBackendModels.swift`, `TextLocator.persistenceKey`.

`Source/ChavrusaText/Dependencies/CommandPalette/Sources/CommandPalette/Views/CommandPaletteView.swift` (lines 203–212) puts `command-palette-row-` plus that canonical command ID directly on the original Button. The setup therefore selects:

- `command-palette-row-sefaria|Genesis|ref:Genesis`
- `command-palette-row-sefaria|Psalms|ref:Psalms`

The Hebrew title remains the user's actual query. The selector no longer assumes that SwiftUI combines the row's image/title/optional subtitle into an exact title-only AX label. `PaletteComponents.swift` (lines 100–143) has no explicit row label proving that assumption. Persisted work/group/new UUID and nil `selectedTextVersion` checks remain unchanged.

## Exact highlighted range versus target viewport

The two new edition selectors prove complete native UITextView bytes, exact source-qualified section, original highlight range coverage, exact edition/session metadata, and a nonempty visible Reader view. **They do not prove that Psalm 35:17's first character or glyph is inside the viewport.** Their attachment now explicitly records `focusViewportPlacement = NOT_PROVEN_BY_THIS_SELECTOR`.

The inspected original passive diagnostics are insufficient for that separate claim:

- `Source/ChavrusaText/Testing/ReaderRenderedHighlightInspector.swift` reports rendered highlight ranges/locator/generation, without glyph rectangles or viewport intersection.
- `Source/UI/iOS/Wrappers/iOSIbarotTextView.swift`, `updateViewportAccessibilityMetadata` (lines 174–179), publishes only first-visible source/offset/object.
- `Source/ChavrusaText/Testing/ReaderViewportAcceptanceObserver.swift` preserves that first-visible anchor and optional original UIKit selected-range observation. It has no target-focus intersection field.

A trustworthy focused-glyph check already exists internally: `ReaderNativeTextVisibility` in `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneProjection.swift` (lines 365–454). It validates the original source and rendered text, the source-to-display mapping, the first target character/glyph, the original viewport, window and clipping ancestors. `hasRenderedReaderEvidence` (lines 344–361) binds it to the actual focused segment. Its callers are original native-routing/session admission; it is not exposed in the existing passive Reader AX/report used by these selectors. Invoking a routing action to obtain a route receipt would change the search-to-Reader journey under examination.

**Separate open gate:** original-app target viewport/scroll placement, including after edition replacement and cold restoration, must be validated through an independently coordinated existing native routing/glyph receipt or actual UI procedure. No new hook, screenshot inference, weak source-anchor surrogate or product change was introduced here.

## Preserved evidence and boundaries

All original GlobalSearch bytes remain the exact unchanged prefix. The historical default Inspector oracle and every original content/mode/focus assertion remain unchanged. The actual fresh test-owned group is still created only through original UI, prior groups' ordered tab UUIDs are checked unchanged, and no existing group or tab is deleted. The original 79 controls, old runtime suites, original Apple oracle and production corpus are not rerun or modified. The next Apple validation is a single SDK typecheck of the exact existing 37-file XCTest closure with only these two files overlaid; it is not native UI acceptance.
