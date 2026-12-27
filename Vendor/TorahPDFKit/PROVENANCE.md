# TorahPDFKit source map

All imported paths below use the read-only [vreader revision bc04f2939979e735c7caec3cec1480d47429e47b](https://github.com/davidpovarsky/vreader/tree/bc04f2939979e735c7caec3cec1480d47429e47b).
The page text model, its reading order, spacing, glyph capture and their tests were then brought to
[1241239d453f71997ccc78e0af9a11a9a5d86e46](https://github.com/davidpovarsky/vreader/tree/1241239d453f71997ccc78e0af9a11a9a5d86e46)
(ReadrPDFJustifiedSpacing, ReadrPDFPageAssembly, ReadrPDFPageText, ReadrPDFPageMapping, ReadrPDFReadingOrder, ReadrPDFPageGeometry). The JSON files in
`Tests/PDFTextModelTests/Fixtures` come from its `vreaderTests/Fixtures/PDF` and hold synthetic text only.
Every filename in the tables has extension `.swift`. The source directories are relative to that revision.
An entry marked new was written for this package. The original API and package layout come from
`f101b139` in the host repository. See [LICENSES.md](LICENSES.md) for attribution.

## Sources/PDFTextModel

| File | Original under vreader/ | Adaptation |
| --- | --- | --- |
| ReadrPDFReadingOrder | Models/ReadrPDFReadingOrder | Package access and split word helpers |
| ReadrPDFReadingOrder+Words | Models/ReadrPDFReadingOrder | Word grouping and repeated gaps |
| ReadrPDFPageAssembly | Models/ReadrPDFPageAssembly | Package access and content initializer |
| ReadrPDFPageMapping | Models/ReadrPDFPageMapping | Package access |
| ReadrPDFPageText | Models/ReadrPDFPageText | Package access and glyph initializer |
| ReadrPDFPageScan | Models/ReadrPDFPageScan | Package access and worker entry for ordering detection |
| ReadrPDFNavigationTarget | Models/ReadrPDFNavigationTarget and Services/TXT/TXTOffsetMapper | Keep UTF-16 fields, exact text and destination checks. Omit host actions and use PDFDigest |
| ReadrPDFPageSource | Views/Reader/ReadrPDFPageSource and ReadrPDFSelectionSnapshot | Retain prepared geometry, store ranges and page-space rectangles, compare complete native ink coverage, produce hits and validate anchors |
| ReadrPDFSearchRanges | Services/Search/SearchTextNormalizer | PDF matching and snippet bounds only. Fold maqaf to space, check cancellation and retain the exact matched occurrence in the snippet |
| HighlightHitTolerance | Views/Reader/HighlightHitTolerance | Foundation geometry and package access |
| PDFReadingModels | Models/ReadrPDFCapabilities and new models | Public permission flags without titles or AI. Outline, selection and hit values |
| PDFLibraryModels | New | Public book, place, annotation, anchor, error and change values |
| PDFDigest | New | Streaming SHA-256 via CryptoKit or Linux swift-crypto |
| PDFImportStaging | New | Scoped file access, chunked copy, metadata and failure mapping |
| PDFLibraryFiles | New | Atomic publication, state recovery and persistence |

## Sources/TorahPDFKit

Source paths below use `vreader/Views/Reader/` unless stated otherwise.

| File | Original | Adaptation |
| --- | --- | --- |
| ReadrPDFPageGeometry | vreader/Services/Reader/ReadrPDFPageGeometry | Retain byte caches, sliced capture and native verification. Async callers retain prepared geometry directly and own cancellation |
| ReadrPDFEmbeddedTextScan | ReadrPDFPageSource | Extract original stream and nested form scanner |
| PDFPageProjection | ReadrPDFPageSource and ReadrPDFSelectionSnapshot | Bridge copied native ranges to the model worker and verify every page before paint |
| PDFSessionSurface | ReadrPDFNativeViewport, ReadrPDFViewConnection, ReadrPDFSelectionSnapshot and PDFViewBridge | Weak view, native events, first-layout restore, debounced place writes and selection capture |
| ReadrPDFNativeNavigation | ReadrPDFNativeNavigation | Page fallback, validated multi-page targets and session-owned navigation task |
| ReadrPDFOutlineSnapshot | ReadrPDFOutlineSnapshot | Iterative cancellable traversal and retained native destinations |
| ReadrPDFSearchPaint | ReadrPDFSearchPaint | Keep independent selection paint |
| PDFHighlightRenderer | PDFHighlightRenderer | Verify all segments before adding temporary PDFKit annotations and reconcile by UUID |
| PDFAnnotationBridge | PDFAnnotationBridge | Keep native highlight operations, use page coordinates and parse supplied hex values |
| PDFHighlightTapResolver | PDFHighlightTapResolver | Use portable tolerance calculations |
| PDFReadingSession | New | Public observable session coordinating document, store and surface |
| PDFDocumentSource | New | Open and unlock, keep a separate thumbnail and scan document |
| PDFSearchCursor | New | Demand-driven, cancellable page iteration |
| PDFLibraryStore | New | Serialize writes and multicast changes |
| PDFImportMetadata | New | PDFKit inspection, bounded Linux reader for uncompressed test catalogs |

## Tests/PDFTextModelTests

Paths use `vreaderTests/`. Fixtures are embedded in the Swift files.

| File | Original | Adaptation |
| --- | --- | --- |
| ReadrPDFReadingOrderTests | Models/ReadrPDFReadingOrderTests | Module import |
| ReadrPDFPageTextTests | Models/ReadrPDFPageTextTests | Module import |
| ReadrPDFPageScanTests | Models/ReadrPDFPageScanTests | Module import |
| ReadrPDFLayoutReviewTests | Models/ReadrPDFLayoutReviewTests | Module import and split extension |
| ReadrPDFLayoutReviewTests+Mapping | Models/ReadrPDFLayoutReviewTests | Mapping and replay cases |
| ReadrPDFNavigationContractTests | Views/Reader/ReadrPDFNavigationContractTests and ReadrPDFNativeNavigationTests | Portable quote and range checks only |
| ReadrPDFSearchRangesTests | Services/Search/SearchTextNormalizerTests and ReadrPDFSearchMetadataTests | PDF find, section and snippet cases |
| HighlightHitToleranceTests | Views/Reader/HighlightHitToleranceTests | Portable geometry imports |
| PDFPageSourceTests | New, including scenarios from Services/Search/ReadrPDFSearchMetadataTests | Digest, occurrence identity, Hebrew keys, cancellation, coverage and stale evidence |

## Tests/TorahPDFKitTests

Paths use `vreaderTests/Views/Reader/` unless stated otherwise.

| File | Original | Adaptation |
| --- | --- | --- |
| PDFAnnotationBridgeTests | PDFAnnotationBridgeTests | Native highlight cases only |
| PDFHighlightTapResolverTests | PDFHighlightTapResolverTests | Module import |
| ReadrPDFSearchPaintTests | ReadrPDFSearchPaintTests | Module import |
| PDFKitTestViewScope | ReadrPDFNativeNavigationTests and ReadrPDFThumbnailTests | Shared view teardown and release witnesses |
| ReadrPDFSelectionFixture | vreaderTests/Helpers/ReadrPDFSelectionFixture | Native generated pages |
| ReadrPDFTestColumns | vreaderTests/Services/Search/ReadrPDFGeometryIntegrationTests | Extracted words and visual fixtures |
| ReadrPDFGeometryIntegrationTests | vreaderTests/Services/Search/ReadrPDFGeometryIntegrationTests and ReadrPDFSelectionSnapshotTests | Async capture, searches, missing glyph, multi-page selection and textless page |
| ReadrPDFPreparationTests | vreaderTests/Services/Search/ReadrPDFPreparationTests | Cold capture and cancellation |
| PDFReadingSessionTests | New, adapting ReadrPDFNativeNavigationTests and ReadrPDFAnnotationNavigationTests | Public session, restricted documents, lifecycle, navigation and stale paint |
| PDFLibraryStoreTests | New | Generated PDF, durable storage, cancellation and recovery |

## Backports

No changes to the imported reading-order algorithms. Maqaf folding is a requested search policy for this package.

During integration, a page jump queued without a laid-out view could be dropped by close.
The session now queues the write immediately. `queuedNavigationSurvivesCloseBeforeLayoutAndWhileDetached`
covers both paths. This concerns the new session adapter.

The added maqaf rule also requires trimming after normalization. Otherwise a maqaf-only
query matches ordinary spaces. `maqafAtQueryEdgesBehavesLikeWhitespace` guards that extension.

In the new store integration, a change event could suppress a writer's refresh before
the event's snapshot arrived. Only an applied revision supersedes a refresh now.
`annotationLifecycleAndStaleQuoteFallback` checks immediate add, update and remove.

The new cursor now skips an unavailable page without ending the stream or renumbering
later hits. `unavailablePageDoesNotHideLaterMatchesOrRenumberThem` covers this case.
