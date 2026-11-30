# Library Spotlight and native preview

## Source ownership

Baseline: `914ac2e359a9430999638235dc99e74f4fd951ff`.
Verified upstream: `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`.
Merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.

| Paths | Ownership | Change and reason | Original alternative | Verification |
| --- | --- | --- | --- | --- |
| `Source/ChavrusaText/SystemIntegration/Spotlight/*` | DOWNSTREAM_OWNED; absent from pinned upstream | Catalog projection, bounded reconciliation, derived cache, native preview adapter | No prior Spotlight integration exists | Focused actual-source acceptance and Apple SDK typecheck; host/system gates below |
| `Source/ChavrusaText/SystemIntegration/Presentation/LibraryCompactTextView.swift` | DOWNSTREAM_OWNED; absent from pinned upstream | Small shared extension composition | Reuses original `LibraryStudyTextBlock` and `LibraryPresentationPolicy`; no copied renderer | Integrated target compilation and hosted UI required |
| `Tests/HQ/system-integration/spotlight/*` | DOWNSTREAM_OWNED; absent from pinned upstream | Deletion, identity, crash/retry, batching and concurrency acceptance | Real `LibraryBackendModels`, no parallel source model | `python3 Tests/HQ/system-integration/spotlight/run.py` on Mac |

This module makes no changes to upstream-owned files. App entry, PBX, entitlements,
localization and lifecycle integration are owned by the root integration task and
must be recorded there. Reverting the module and those small hooks removes it;
the derived `LibrarySpotlight/projection-v1.sqlite` can be rebuilt from the catalog.

## Model and index contract

`SpotlightCatalogProjection.make(backend:roots:)` accepts a **complete** source
catalog. Its input is the original `[LibraryCatalogNode]`. Source failures and
resource-limit violations throw; they never become an empty or truncated tree.
Work identifiers combine the exact source and canonical `workKey`, independent of
category occurrence, localized title and reader position. Category identifiers
contain the full path of original node IDs. Every tree node is projected explicitly.

`SpotlightCatalogIndexer.reconcile` serializes overlapping requests. It writes at
most 200 system rows per batch (configurable, capped at 500), skips unchanged
fingerprints, and removes records absent from that source's complete snapshot.
It checkpoints successful batches. A failed or interrupted OS call remains
eligible for idempotent retry, including when the process dies between OS success
and local acknowledgement. Force reindex ignores the durable unchanged marker.
System reindex requests first clear acknowledged fingerprints durably, in the
same serialized writer queue. If a source is offline, the next ordinary refresh
still rebuilds it; acknowledging the request cannot lose that pending work.

The app-specific App Group stores only derived public catalog metadata in SQLite.
WAL transactions let the Quick Look process make an exact indexed lookup without
loading or walking the entire tree. Preview readers use a separate read-only
connection. Only the main app contains `MaktabahSpotlightCoordinator`, the writer.
The original corpus files, annotation/history databases and user query text are
not stored or modified. A missing App Group fails instead of silently creating a
private fallback. Unsupported cache schema versions are rejected.

`MaktabahSpotlightCoordinator.shared.refresh(backend:)` loads a complete catalog
through `MaktabahBackgroundLibraryService.shared.catalog(for:)`, projects outside
the main actor, and reconciles it. Hook this into **successful** catalog publication,
catalog replacement/install/remove and launch. `refreshAll()` leaves an unavailable
source's previous index intact. `removeCatalog(backend:)` is only for explicit
complete catalog removal, not an unavailable corpus or temporary network failure.

For Spotlight taps, handle `CSSearchableItemActionType` and read
`CSSearchableItemActivityIdentifier`. Decode
`SpotlightLibraryIdentity(searchableIdentifier:)`, then fetch
`MaktabahSpotlightCoordinator.shared.item(identifier:)`. Use the original routing
service with that item’s `locator`, or category IDs with its explicit backend.
Never resolve a title or use whatever source/window happens to be active.

## Native preview and compact shared presentation

`MaktabahSpotlightPreviewController` is the cold extension principal. It implements
the SDK’s actual `QLPreviewingController.preparePreviewOfSearchableItem` callback,
loads the exact derived item and asks `textPreview(at:maximumSegments:)` on the same
background source service for at most 12 segments of its first bounded reading unit.
Its explicit `isTruncated` flag is displayed even when the service already capped
the returned section. The source service enforces a
64 KiB text payload cap and cancellation. Offline/unavailable content keeps the
original catalog metadata visible with its localized source error. Category
previews show at most 24 children while retaining the actual child count.

`LibraryCompactTextView(section:highlightTerms:maximumSegments:isTruncated:mode:selectionActions:)`
is shared with Share/Action UI. It composes `LibraryStudyTextBlock` and the original
presentation policy, keeps original typography/direction/text selection, and
creates no reader state. Quick Look supplies no application actions and presents
no additional controllers. The host owns its preview gestures and size; the
extension supplies an adaptable preferred size rather than enforcing full screen.

## Target integration checklist

- Main app membership: identity, projection, store, indexer, sink, storage and
  coordinator. The main app does not need the preview principal/view.
- Preview membership: identity, projection/item models, store, storage, preview
  controller/view, shared compact text component, the original text renderer’s
  dependency closure, and the same background provider composition as App Intents.
- Share/Action membership: shared compact text component and its original reader
  dependencies; no copied reader implementation.
- Link `CoreSpotlight`, `QuickLook`, `UniformTypeIdentifiers`, `CryptoKit`, `SQLite3`
  as needed by each target. Mark extension targets `APPLICATION_EXTENSION_API_ONLY`.
- Use `Preview-Info.plist` as the extension Info source. Xcode 27's **iOS** Quick Look
  template confirms `com.apple.quicklook.preview`, `QLSupportsSearchableItems`,
  `QLSupportedContentTypes`, `QLIsDataBasedPreview`. Set searchable items true and
  data based preview false, with the principal class instead of the storyboard.
- Add an exported UTI to the containing app: identifier
  `com.davidpovarsky.chavrusatext.library-item`, conforming to `public.content`.
  Its exact identifier matches indexed attributes and preview Info. Do not
  associate generic text/file UTIs or fabricate files for database records.
- Reuse existing App Groups and signing identities for main app + extension.
- Include original colors/fonts and localized strings in the extension target.

New localization keys (root owns the catalog):

| English key | Hebrew |
| --- | --- |
| This library item is no longer available. | הפריט הזה אינו זמין עוד בספרייה. |
| The library catalog could not be indexed completely. | לא ניתן היה להשלים את אינדוקס קטלוג הספרייה. |
| The library preview is not available right now. | התצוגה המקדימה של הספרייה אינה זמינה כעת. |
| Preview — open the book to continue reading. | תצוגה מקדימה — להמשך הקריאה יש לפתוח את הספר. |
| More items are available in this category. | פריטים נוספים זמינים בקטגוריה זו. |

## Acceptance boundaries

The focused test uses actual source models, projection, SQLite and reconciliation,
with a recording system sink. SDK typecheck can establish only API correctness.
Neither proves the following required product gates:

1. New, updated, removed and duplicate-path books appear correctly in real Spotlight.
2. A result opens the exact source/book/category through normal system activity delivery.
3. Long press on a real Spotlight result invokes this extension on the current iPadOS
   runtime, including cold main app, category, offline, source switch and RTL cases.
4. The system-hosted compact original renderer behaves under Dynamic Type, narrow
   widths and cancellation; app main process does not need to open for preview.
5. Signed archive contains the extension, its resources, UTI and matching App Groups.

Those gates stay NOT_RUN until direct evidence exists. A preview controller shown
inside the app is not evidence of system-hosted Spotlight preview invocation.
