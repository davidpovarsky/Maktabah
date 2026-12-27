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

## Imported libraries and local search (2026-12-27)

- **Catalog link metadata.** The read-only catalog failed to prepare when an import lacked any of five book flags. Use the available flags and either direction of `book_has_links`. Keep books without hints, existing order, URL filtering and source bytes intact. Covered by `ImportedCatalogTests`.
- **Single-book proximity.** Repetitions could never fill the second slot and one prefixed word could satisfy two terms. Assign distinct positions, allowing a later word to free a slot. Keep unordered matching, the total gap rule and literal phrase mode. Covered by `SingleBookLexicalTests`.
- **Global fuzzy search.** The unified session sent zero allowed edits. Send one in fuzzy mode, leave exact at zero and use the learner's word spacing only for advanced mode. `OtzariaSearchDistanceTests` checks the encoded requests.
- **Abbreviation searches.** Smart quotation marks split an abbreviation in two inside an imported book. Ignore the same quotation forms as the title search while retaining spaces and maqaf as word boundaries. Covered by `SingleBookLexicalTests`.
- **Quoted daf numbers.** A quoted numeral followed by a dot or colon could lose its side in imported-library lookup. Normalize keyboard quotes and the marked numeral before creating the address tokens. Keep chapter and verse separators and stored keys intact. Covered by `ImportedAddressTests`.
- **Index-free matching cost.** Repeated-term proximity explored interchangeable positions and prefix checks counted characters even on misses. Track the last N matching occurrences for identical terms and reject suffix misses first. Keep prefix limits and exact gap boundaries, covered by `longRepeatedQueriesStillCountInterveningWords`.
- **Grouped result pages.** The reader offered more pages after consuming every group because raw hits include merged siblings. Use a valid group count for the paging bound. Preserve raw totals, offsets, partial responses and the empty-page stop. Covered by `OtzariaGroupedPageTests`.
- **Word order in imported-library search.** Advanced requests previously only supported ordered gaps. Added the optional `anyOrder` field to Swift and the native page, book, facet and highlight calls. Use one verified match set for unordered requests and suppress cancelled count responses. Missing or false preserves the original requests. Keep custom gaps, other modes, raw totals and group offsets intact. Covered by `OtzariaSearchDistanceTests` and the bridge's two-book test.
