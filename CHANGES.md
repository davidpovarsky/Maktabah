# Maayanot changes

What was changed, why, and what must stay true. Read the entries of an area before changing it.
Nothing recorded here is undone without the owner's approval. Deliberate decisions are in `docs/FORK_DECISIONS.md`.

## PR 161, faults found in build 11309

### Notes and test targets

- **Notes sync tests** (`557232c0`). The native target could not compile a call to a Combine subject. Import Combine in the test file so the background-thread check stays buildable. Guarded by compiling `NotesSyncStoreTests.testAChangeOnAnotherThreadDoesNotStopTheApp`.
- **Open notes list** (`5ba6fc30`). The asynchronous loop dropped changes while handling the preceding event. Deliver them on the main queue so new notes appear without reopening the app. `AnnotationListEventsTests` checks the first event immediately after opening and all 40 events in order.
- **Maayanot module name** (`f00b8f82`). Two new test files still imported the old app module after the rename. Both must import Maayanot so the native target builds. Compiling `AnnotationListEventsTests` and `ShareFirstSearchTests` guards the imports.

### Sharing and search

- **Plain text in Find Source** (`cdbf1eb9`). Some providers return a string only through `loadItem`. Try it when `loadObject` fails so the window receives the text. Keep the size and time limits. Guarded by `ShareInputWaitTests.testAPlainStringFromAnotherAppIsRead`.
- **Quotation search** (`110919d3`). Exact searches missed passages because the reader appended a source line. Strip the final single-line attribution after a blank line and an em dash only from the initial query. Preserve the saved text and ordinary dashes. Guarded by `ShareInputWaitTests.testThePlaceUnderAQuotationIsNotSearched`.
- **Share colours** (`ac7ab0e7`). The extensions lacked the app's root theme, and tint alone left book names blue. Both share windows and the search palette now set accent and tint together. Preserve the default-theme choice. `ShareFirstSearchTests.testTheShareWindowsColourIsTheAppsOwn` checks the modifier in light and dark modes.
- **Slow first search** (`6348d10f`). A new extension process could exceed the two-second readiness check before searching. Allow eight seconds there, keeping the app's two-second default and time for the search itself. Guarded by `ShareFirstSearchTests.testASlowFirstAnswerIsNotAMissingLibrary`.
- **Empty search** (`6348d10f`). Sefaria can return a numeric zero without a relation. Treat it as exact so an empty result does not report an unavailable library. Keep rejecting inconsistent counts and inexact totals. Guarded by `ShareFirstSearchTests.testNothingFoundIsNotAMissingLibrary`.
- **Unfinished empty search** (follow-up to the entry above). An empty answer was taken as "nothing found" also when Sefaria said that it ran out of time or that a part of its index failed. The share windows now treat such an answer as unavailable. A finished answer with zero results must keep saying that nothing was found. Ordinary search in the app is unchanged. Guarded by `ShareFirstSearchTests.testNothingFoundIsNotAMissingLibrary`.
- **Long-press previews** (`e4d7f02b`, `8861d8a8`). The system narrowed cards after measuring their height, clipping the title or final lines. Use a 320-point width for measurement and display on iPad and iPhone. Keep the book name and last words visible. No direct automated layout test found.

### Reading and navigation

- **History title on iPhone** (`e144f047`). At accessibility sizes the bar's low height made the title tiny. Give it its own height at the first accessibility size and scale for width only. Keep the heading readable on one line. No direct automated sizing test found.
- **Library title on iPhone** (`e144f047`, `b9286fae`). Removed an ineffective large-title request. Forcing the mode also shrank normal titles. Preserve native scrolling and sizing. At the largest text size the first return from a restored book can still show a small title. No direct test covers this return. `LibraryListBarTests` uses a sample Notes tab.
- **Ask Navon after a width change** (`2eba69d5`, `8675a463`). A discarded measurement could leave a quotation one line high. HanlinSDK measures again when the width changes. Keep the full quotation visible after layout. The first commit records an SDK editor test without naming it.
- **Long passages and study links** (`8675a463`). The line-count fix and the app rename were on separate SDK branches. Pin HanlinSDK `803f167b` to include both. Count lines in the measured height so the last word remains visible, and keep study links on the registered `maayanot://` scheme. No direct app regression test found for either behaviour.
- **Saved books** (`76a83b56`). A failed restore flashed a server error before the library could confirm the book was missing. Keep loading through the lookup but show connection errors immediately. Retry after another failure and ignore stale answers. `ReaderLoadingStateTests` checks waiting, retry and offline errors. `MissingBookSwitchTests` guards saved tabs and reading places.
- **Saved books without a connection** (follow-up to the entry above). Only `URLError` counted as having no connection, but the Sefaria client turns it into `LibraryBackendError.unavailableOffline`. The page therefore stayed on its loading sign during the lookup, without the message and "Try Again". Both count now. Guarded by `ReaderLoadingStateTests.testNoConnectionIsSaidAtOnce`, which uses the error the client really throws.
- **Missing text** (`76a83b56`, then changed). A reader saw "HTTP 404". That commit gave every 404 the words "This text was not found in the library", so a wrong search address was also called a missing text. The words are now chosen only where a text fails to open (`messageForText`); the general error keeps its status code. Guarded by `ReaderLoadingStateTests` and `SearchServerErrorMessageTests`.

## PDF books

- **Screens for the reader's own PDF books.** The app could not open a PDF. Added a shelf on the iPad library's home, an item in the library list's menu, and a reader with contents, page pictures, search in the book, highlights and notes. The list's menu now always appears, because it is never empty. The rest of that menu and the shelves around the new one must stay as they were. Copying from a page uses the session's text, since PDFKit can return Hebrew words in reverse order. Guarded by `MaayanotPDFBooksTests`.

- **Hebrew columns in PDF text** (Asufot `ca8c3d36`, `59c0d84e`, `e448a424`). On a real PDFKit page, two justified Hebrew columns came out mixed: rows of both columns interleaved, joined words scrambled and spaces missing, so search lost hits and a drag lost lines. The model now settles the columns first, splits overlapping reversed runs and restores a space only with clear evidence on the page. Text that PDFKit already returns correctly must stay byte for byte the same; 884 recorded layouts guard it. Guarded by `ReadrPDFGlyphReplayTests` (two masked captures from a Mac), `ReadrPDFColumnLabelTests` and `ReadrPDFPreservationTests`. Asufot owns this model: take a further fix from there instead of changing it only here.

- **Reversed brackets in Hebrew PDF text** (Asufot `1241239d`). PDFKit on iOS returns the printed shape of a bracket, so "(פרק מו)" came out as ")פרק מו(" in copied text, and a search with brackets missed it. The model now turns only pairs that clearly face outwards around Hebrew, and keeps list labels, open intervals and correct text as they were. No offset moves. The same version also keeps raised references, short columns, tables and indexes together. `ReadrPDFPageSource.selection` now asks `needsRangeMapping`, not `isRepaired`, so that a page where only brackets changed keeps the selected spaces at the edges. Known limits are listed in Asufot's CHANGES.md, for example side commentary with its own line spacing can mix into the main text. Guarded by `ReadrPDFBracketTests`, `ReadrPDFGeometryIntegrationTests` (real PDFKit) and `PDFPageSourceTests.bracketCorrectionKeepsTheSelectedEdgeSpaces`.

## PDF library API (2026-12-27)

The iOS app had no shared PDF reader contract. Added the local TorahPDFKit package with public models and store
and session stubs so the screens can compile while the engine is developed. The iOS target links the package,
builds MaayanotPDFLibrary and picks up Swift files in PDFBooks/UI automatically. Keep the package independent
of the app, reuse one store under AppConfig.appSupportDir/PDFBooks after successful setup, retry failed setup
and preserve one result per input URL in order. The stubs do not import, display or persist PDFs.

## PDF engine (2026-12-27)

The first package exposed only stubs. TorahPDFKit now imports content-addressed copies, stores reading places
and annotations separately, and connects the reader to PDFKit. The shared text model repairs Hebrew order
and maps search and selection back to verified UTF-16 ranges. Preserve the existing public API, native page
order, copy permissions, cache limits, original PDF bytes and recoverable state. A stale quote stays listed
and permits only a page jump. The package includes portable regression tests and Apple-only integration tests.

Review caught lost pre-layout jumps, a refresh race after annotation edits, whitespace hits from maqaf-only
queries and premature search termination on an unavailable page. Persist queued jumps, allow only published
snapshots to supersede a refresh, trim after folding and keep later page indices intact.

PDFTextModel must import CoreGraphics on Apple systems: CGRect is Codable and Hashable only there, and Linux does not show the error.
