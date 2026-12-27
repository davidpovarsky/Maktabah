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

## Library comparison A, 2026-12-27

Catalog14 counts page IDs and editions separately. The offline tools in `tools/library_gap*.py` audit the sealed reader archives, graph and semantic references, then group publisher metadata for a work-level comparison. Keep ambiguous matches out of missing counts and licensing holds out of acquisition recommendations. Preserve the original source IDs and import behaviour. The synthetic regression suite covers title variants, folder depth, rights holds and fragments.

## Library comparison A completion, 2026-12-27

The first pass counted individual literary records, notes and commentary sections alongside missing Torah works. Group commentary by base corpus and series, retain source records separately, distinguish unresolved rights from permission requirements, and use publisher author evidence for homonyms. Verify full metadata coverage and the pinned review ledgers before writing the report. Preserve all admitted source identities and import behaviour. Synthetic tests in `tools/test_library_gap.py` cover the boundaries.
