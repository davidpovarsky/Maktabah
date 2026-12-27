# Maayanot changes

## Embedded Sefaria after a library switch

- **First request.** Delayed cleanup could cancel the first request in the library just chosen. Both switch paths now retire only the library being left. Embedded Sefaria cancels requests from that visit even if the reader switches back immediately. A failed switch must leave current requests alone. The two switch tests in `SefariaLifecycleTests` cover this.
- **Returning during a download.** A quick return could leave the old online install running or let an old embedded removal cancel new reads. Cancel the online install at the switch. Finishing a retired embedded operation must leave the new visit alone. `SefariaLifecycleTests` holds a removal open across both switches.
- **Runtime startup.** Installing the transport late could erase the listener and ready signals. The bridge now processes native calls in order, stops reporting ready while a replacement waits and ignores callbacks from a replaced host. A new host must complete its own handshake within the existing deadline. `SefariaLifecycleTests` delays registration and sends stale callbacks after replacement.
- **No alert over the page.** When a text failed to load, Sefaria's own alert covered our page, also the page of a missing book, and the request waited for its button. The reader now asks silently (`failSilently` in `SefariaEmbeddedTextAdapter`), so only our page speaks. The table of contents did the same and never answered after a failure; `loadTextToc` in `chavrusaRPCFacade.js` now asks silently and returns the failure. Keep the downloaded index first. The vendored code is unchanged. `StudyLayoutEmbeddedOracleTests.testContentsOfAMissingBookAnswerWithoutSefariasAlert` covers the contents; the text has no direct automated test.
- **Plain words.** The page showed the runtime's technical English, such as "[READY_TIMEOUT] ...". `ReaderViewModel.failureText` now says that the server could not answer and offers another try. Guarded by `ReaderLoadingStateTests.testAFailureOfTheEmbeddedLibraryIsSaidInPlainWords`.

Open, all older than this fix and accepted for this version (found by reading the code, not seen in use):

- **Returning during a start-up.** A caller that comes back quickly can join the previous visit's start-up, search or package preparation and fail with it (`SefariaRuntimeManager.swift:93-95`, `121-123`, `149-151`).
- **Downloads after a switch.** Ending an embedded download in Swift does not stop its JavaScript side, which may go on writing (`SefariaJSRPCBridge.swift:413-418`, `596-601`, `635-644`).
- **Calls from a replaced host.** A late call can still invalidate the current page's surface token, although readiness is protected (`ChavrusaSefariaBridgeModule.swift:82-92`, `161-171`).

## Icons in every menu (2026-12-27)

- **Before:** many menus, settings rows and search options were words only, beside others that had icons.
- **Now:** actions, submenus and fixed options in menus, long-press menus, the iPad menu bar, swipe actions, settings
  and option forms, and "Try Again" style buttons show an icon of the app's family. New meanings are in `MaayanotIcon`.
  "Close Tab" has one icon everywhere, and the "Models" rows no longer show the assistant's.
- **Why:** David asked for icons in all menus, end to end.
- **Selection in a menu:** the search mode, search sort and "Display by" rows are `Toggle`s, so the tick stands
  beside the row's icon. Do not return them to a `Button` whose icon is the tick.
- **Words on purpose:** alerts and confirmations (iOS shows no icons there), Cancel, Done, Save and Close in bars
  (an icon there replaces the word), segmented choices, and rows that are data.
- **Do not break:** `Scripts/check-icon-literals.py`; `MaayanotIconTests` checks that every icon is a real symbol and
  that options standing side by side do not share one.

## PR 161 · d5c52dbd..2a1bdb84

### Notes and test targets

- **Notes sync tests** (`557232c0`). The native target could not compile a call to a Combine subject. Import Combine in the test file so the background-thread check stays buildable. Guarded by compiling `NotesSyncStoreTests.testAChangeOnAnotherThreadDoesNotStopTheApp`.
- **Open notes list** (`5ba6fc30`). The asynchronous loop dropped changes while handling the preceding event. Deliver them on the main queue so new notes appear without reopening the app. `AnnotationListEventsTests` checks the first event immediately after opening and all 40 events in order.
- **Maayanot module name** (`f00b8f82`). Two new test files still imported the old app module after the rename. Both must import Maayanot so the native target builds. Compiling `AnnotationListEventsTests` and `ShareFirstSearchTests` guards the imports.

### Sharing and search

- **Plain text in Find Source** (`cdbf1eb9`). Some providers return a string only through `loadItem`. Try it when `loadObject` fails so the window receives the text. Keep the size and time limits. Guarded by `ShareInputWaitTests.testAPlainStringFromAnotherAppIsRead`.
- **Quotation search** (`110919d3`). Exact searches missed passages because the reader appended a source line. Strip the final single-line attribution after a blank line and an em dash only from the initial query. Preserve the saved text and ordinary dashes. Guarded by `ShareInputWaitTests.testThePlaceUnderAQuotationIsNotSearched`.
- **Share colours** (`ac7ab0e7`). The extensions lacked the app's root theme, and tint alone left book names blue. Both share windows and the search palette now set accent and tint together. Preserve the default-theme choice. `ShareFirstSearchTests.testTheShareWindowsColourIsTheAppsOwn` checks the modifier in light and dark modes.
- **Slow first search** (`6348d10f`). A new extension process could exceed the two-second readiness check before searching. Allow eight seconds there, keeping the app's two-second default and time for the search itself. Guarded by `ShareFirstSearchTests.testASlowFirstAnswerIsNotAMissingLibrary`.
- **Empty search** (`6348d10f`). Sefaria can return a numeric zero without a relation. Treat it as exact so an empty result does not report an unavailable library. Keep rejecting inconsistent counts, inexact totals, a count object without a relation, and a search that timed out on the server or in which a part of the index failed. Guarded by `ShareFirstSearchTests.testNothingFoundIsNotAMissingLibrary`.
- **Long-press previews** (`e4d7f02b`, `8861d8a8`). The system narrowed cards after measuring their height, clipping the title or final lines. Use a 320-point width for measurement and display on iPad and iPhone. Keep the book name and last words visible. No direct automated layout test found.

### Reading and navigation

- **History title on iPhone** (`e144f047`). At accessibility sizes the bar's low height made the title tiny. Give it its own height at the first accessibility size and scale for width only. Keep the heading readable on one line. No direct automated sizing test found.
- **Library title on iPhone** (`e144f047`, `b9286fae`). Removed an ineffective large-title request. Forcing the mode also shrank normal titles. Preserve native scrolling and sizing. At the largest text size the first return from a restored book can still show a small title. No direct test covers this return. `LibraryListBarTests` uses a sample Notes tab.
- **Ask Navon after a width change** (`2eba69d5`, `8675a463`). A discarded measurement could leave a quotation one line high. HanlinSDK measures again when the width changes. Keep the full quotation visible after layout. The first commit records an SDK editor test without naming it.
- **Long passages and study links** (`8675a463`). The line-count fix and the app rename were on separate SDK branches. Pin HanlinSDK `803f167b` to include both. Count lines in the measured height so the last word remains visible, and keep study links on the registered `maayanot://` scheme. No direct app regression test found for either behaviour.
- **Saved books** (`76a83b56`). A failed restore flashed a server error before the library could confirm the book was missing. Keep loading through the lookup but show connection errors immediately, including the online library's own `unavailableOffline`. Retry after another failure and ignore stale answers. `ReaderLoadingStateTests` checks waiting, retry and offline errors. `MissingBookSwitchTests` guards saved tabs and reading places.
- **Missing text** (`76a83b56`, corrected after the review of PR 161). The reader page showed HTTP 404. It now says that the text was not found in the library. Only the reader says so (`ReaderViewModel.failureText`): in a search a 404 is a fault of the service, so the shared error keeps its status. `ReaderLoadingStateTests.testASavedBookKeepsLoadingUntilItIsKnownWhetherItIsMissing` and `SearchServerErrorMessageTests` guard the two sides.

## PDF books

- **Screens for the reader's own PDF books.** The app could not open a PDF. Added a shelf on the iPad library's home, an item in the library list's menu, and a reader with contents, page pictures, search in the book, highlights and notes. The list's menu now always appears, because it is never empty. The rest of that menu and the shelves around the new one must stay as they were. Copying from a page uses the session's text, since PDFKit can return Hebrew words in reverse order. Every row of its menus has an icon, by the rule of "Icons in every menu" above. Guarded by `MaayanotPDFBooksTests`.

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
