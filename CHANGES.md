# Maayanot changes

## 2026-12-27 — Mac target dependencies

Both Mac apps compiled Sefaria navigation without its routing package. Gate that code, embedded runtime storage and two reader properties with their iOS callers. Keep iOS code and the standalone navigation controls intact. Run `python3 Scripts/CI/check_macos_imports.py` for both Mac apps and their tests.

Both Mac targets also referenced the iOS Otzaria engine and lacked the shared search colour helper. Include the portable text helpers, keep the native library and Sefaria providers registered, and exclude the unused live action and occurrence code. Keep Mac downloads in `Application Support/Maktabah/SefariaOffline` without migration. The Direct host now includes reader chrome state. Mac tests compile the portable Hanlin dismissal state, check the stored tab mode directly and cover the original download path.

## 2026-12-27 — Extension targets keep the edition tables

The default edition table and the bundled Mishnah were in the four extension targets but not in the generator's manifest, so running the generator would drop them and the extensions would lose the permitted editions. Both are now listed for each target. A resource added to an extension must go into `targets.json` too. Covered by `Scripts/CI/test_system_integration_targets_idempotent.py`.

## 2026-12-27 — Mac marks across editions and Sefaria companion text

Mac jumps and hidden-vowel highlights could miss the quoted words. Cache placed and unplaced marks per reader and map both ranges from the matched segment. A chosen Sefaria edition now pairs with the first nonempty companion so an empty version cannot hide available text. Keep saved coordinates, ambiguous notes, unlisted works and explicit choices intact. Covered by `MacReaderEditionTests` and `tools/test-sefaria-commentary.sh`.

## 2026-12-27 — Commentary pages with audited editions

Opening a whole commentary page could bypass the edition checks for each group. The reader now checks source and translation separately in each group and credits the text shown, including downloads. Keep the full page, the search hit and the reader’s edition choice. Count only quoted marks that cannot be placed. Chapter notes stay in the notes list with their saved text and coordinates. Global search respects the reopened tab’s choice, and Otzaria identifies the bundled Mishnah by its displayed credit so empty notes cannot highlight unrelated lines.

## Mac reader notes and search (2026-12-27)

- **Before:** new notes lacked a segment, and search could replace the open work’s edition.
- **Now:** notes use the reader’s draft so the resolver can place them. Edits keep stored ranges. A chosen or restored edition wins for the same backend and work.
- **Do not break:** keep overlapping marks, other works’ search rules and a later hit’s ability to replace an earlier hit. Tested in `MacReaderEditionTests`.

## Source and licence in the book's details (2026-12-27)

- **Before:** the details showed no licence, and a source only for books of the Otzaria library.
- **Now:** the book's details have a third tab, "מקור ורישיון". From the reader it lists the editions drawn on the page;
  from the library, the book's editions. It names the edition, its publisher, and what the licence allows, with links.
- **Why:** David asked for source and licence in every book before the App Store release. CC BY and CC BY-SA require credit.
- **Marks from another edition:** the reader's "…" menu shows how many marks of this page could not be placed, and opens the
  notes list, where they are kept.
- **Do not break:** an unknown edition or licence is stated as unknown, and an unrecognised label is shown as written. Never
  fill in a licence. `BookCreditTextTests` guards the wording.

## 2026-12-27 — Audited defaults for Sefaria sources and English translations

- **Scope.** Only the Mishnah had a preferred source. David extended this to flagged defaults with permitted alternatives that cover the same addresses. `Scripts/import-default-editions.py` validates the survey and builds `DefaultEditions.bundledata` for the app and reading extensions. `DefaultEditionPolicy` checks work, role and audited section. Keep unlisted works, unaudited sections, explicit versions and restored tab choices intact.
- **Alignment.** Equal counts hid a different division of Pirkei Avot 6. Hebrew letter comparisons across all 524 bundled chapters identified that one failure. Keep its existing source and Bikkurim 4 under their own credits in both libraries. Keep Mishnah Shevuot 1 on its existing English translation. Otzaria still substitutes only confirmed Mishnah rows. Recognize the generator's exact project names as well as the CSV aliases, without guessing mixed or unknown rights.
- **Reading.** Server priority, old caches and inline link text could reinstate a flagged edition. Request both roles together without gap filling. Validate each edition and use a whole provider role on failure. Try online for missing package editions and keep actual downloaded credits offline. Never cache a temporary fallback as the preferred pair. Preserve refs, search evidence, study and link anchors. Resolve requested snippets from the same page provider.
- **Marks.** Page-wide matching could move a mark to unrelated words. Require one match on the stored segment for surveyed works, with exact words for English. Withhold ambiguity and expose unplaced marks. Never rewrite saved annotations. Regression tests exercise the importer, section scope, transport, caches, packages, embedded responses, credits and placement.

## 2026-12-27 — Mishnah editions, marks and book credits

- **Reading.** A provider's ranking, old cache or search hit could choose the Hebrew Mishnah. `MishnahEditionPolicy` now selects Romm, Vilna 1913 for the 63 canonical works. `Scripts/build-mishnah.py` verifies the exact public-domain source and builds the checksum-bearing read-only resource for app and extension targets. The source is unpointed. Keep explicit choices and saved tabs intact. The wider survey above governs other defaults, including English. Default reads must never borrow missing lines. The downloaded Bikkurim appendix retains its original edition.
- **Navigation.** Sefaria requests now separate Mishnah caches, disable filling and pair by exact ref. Embedded Swift uses the engine's own answer and strict selections. Root opens and missing downloads can use the bundle. Reader search entry points keep the hit's own label and open its original location in the default edition. Search terms can be absent there. Preserve links, previews, study anchors, cancellation and extension routing.
- **Otzaria.** The reader, inspector and study requests used SQLite words directly. Substitute only a confirmed book and full in-bounds mishnah ref. Recompute displayed ranges before selection, copy and annotation. Keep headings, opaque rows, IDs, indexes, refs, search records and database bytes intact. Count retained original words in cache costs. An older tab must still prove both the original row and the original rendering before discarding stale selection and scroll offsets.
- **Marks.** Whole-page matching could miss small spelling changes or find words in a different mishnah. Require one supported match on the marked segment, expose withheld marks, preserve saved words and coordinates on edits, and leave study records under their existing digest rules. No migration or alignment data.
- **Attribution.** Embedded pages lacked versions and work metadata alone could misidentify a line. Credits now follow the returned version, downloaded index, confirmed replacement or documented project terms. Keep unknown fields unknown, retain raw restrictions, and return a correction title of at most 200 characters only for an identified, visible source. Project attribution alone cannot establish a Sefaria edition.
- **Regression coverage.** `MishnahEditionTests`, `EmbeddedTextCreditTests`, `LibraryTextCreditTests` and `AnnotationTextVersionTests` cover these contracts. The portable stabilization script lacked the parser and its dependencies. Include those sources to exercise the same reader implementation on Linux.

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
- **Commentary pages in the older Sefaria library** (2026-12-27). Search opened one group and swipes moved one group at a time. Open the verified amud or chapter and focus the hit. Preserve segment locators, offline links and saved mark ranges. Account for extra lines shown for a hit and hide uncertain matches. Comma titles and embedded hits keep their old routing. Older apps can miss page marks. On Mac, restoring a different content ID or opening an old note may miss the exact spot. Guarded by `tools/test-sefaria-commentary.sh` and `SefariaOfflineCommentaryTests`.
