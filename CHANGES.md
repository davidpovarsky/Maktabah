# Maayanot changes

## Ask, task and more actions for selected words, still hidden (2026-12-27)

- **Before:** the iTorah shortcut could be asked only for a note.
- **Now:** the menu of selected words has "More Actions": a question in the learner's AI app, a new task, and all of the
  shortcut's actions. Each sends the words, the source and the link, as the note does. "Choose Notes App" in the
  settings will be named for all three apps.
- **Hidden on purpose:** iTorah 3.0 answers these actions with an error. They appear only when `releasedShortcut` in
  iTorahShortcutsKit is raised to 3.1 and its new revision is pinned here. In a debug build or a simulator,
  `-maayanot.shortcutActions.preview YES` shows them.
- **Original files touched:** `iOSIbarotTextView.swift` (one block after the note's, and the icon of "Ask Navon") and
  `SettingsView.swift` (the row's title now comes from `MaayanotShortcutNote`). The menu of selected words is built there,
  so the rows cannot be added from outside. After an upstream merge, check that the menu still shows the note and the
  assistant. Everything else is in our own files.
- **Why:** David asked for the menus planned in Asana, after the note button.
- **Do not break:** the AI app gets the words by copying and the learner pastes them, so no text may say "sent". Which app
  opens is chosen in the shortcut only.
- **Guarded by** `MaayanotShortcutNoteTests`.

## One icon for "Ask Navon", taken from Navon's app icon (2026-12-27)

- **Before:** "Ask Navon" had a sparkle in the reader's "…" menu and chat bubbles in the menu of selected words.
- **Now:** `MaayanotIcon.assistant` is the shape of Navon's own app icon, in every place that shows it: both menus, the
  toolbar, the settings row and the share screen. It follows the text's colour.
- **Why:** David asked for one icon that is derived from Navon's, kept in one variable, so that a new Navon icon
  reaches every place by itself.
- **How:** `NavonAppIcon` cuts the shape out of HanlinSDK's `applogo` while the app runs. A new icon arrives with a new
  HanlinSDK revision, with no change here.
- **Do not break:** do not draw a copy of the icon in our own assets. An icon without a transparent background gives no
  shape, so Apple's sparkle is shown and `MaayanotIconTests` fails. The floating button is HanlinSDK's own view and
  still has the SDK's sparkle.

## A private kit in the public project (2026-12-27)

- **Before:** the source hygiene check forbade iTorahShortcutsKit in the project file. The note button needs that kit, so the check failed on every new pull request.
- **Now:** the check allows iTorahShortcutsKit and still forbids the other private repositories on its list.
- **Why:** David chose to keep the kit private and make this one exception. Other people cannot build the app from the public code alone.
- **Do not break:** add no other private repository without David's decision. `Scripts/CI/check_source_hygiene.py` holds the list.

## Concurrent notes sync review (2026-12-27)

- **Before** an account change could never delete or retag a rich note. A section quote could wait forever.
  A failed batch could issue one request per note while offline. A queued deletion could lose to an old echo.
- **Now** keep the immutable body when deleting the row. Rebind same-text colour, type and tag edits to the original
  body after verifying the prior source. Text edits from the plain account still cannot rewrite a rich body.
  Check ordinary quotes within the reader section, isolate only record failures and compare normalized tags.
- **Why** a CloudKit-only deletion covers the last version the learner saw. Remember the observed version underneath
  a pending edit. An unseen later edit survives, and an offline copy older than a delivered deletion is removed again.
- **Upstream connections** `AppConfig.swift` owns the startup alert. Keep queue configuration outside the database
  error path and excluded in extensions. `AnnotationRepository.swift` passes its active repository into the import hook
  for the original tag comparison and replacement. Check both hooks after a merge.
- **Do not break** the two-channel deletion fence, iCloud-only reviewed restores, rich source bytes or the exact ACK.
  Run `Tests/HQ/notes-sync` including the seeded four-device cases and `test_app_config.py`.

## Notes through iCloud and the iTorah account together (2026-12-27)

- **Before** one switch silenced the other channel. Sharing a queue lost acknowledgements and let deleted notes return.
- **Now** each note transaction records iTorah work separately. A real incoming change goes to the other queue.
  Deletion times survive delivery. The first upgrade copies outstanding work, restores missed iCloud work and replays the zone.
- **Why** a learner can use both Apple devices and Maayanot on Linux. Their libraries can number the same book differently.
- **Do not break** the original CloudKit pending rows, the rich body and its ledger, the title and quote checks, or the
  iTorah wire format. The switches are independent. Results and history retain their original queues.
  After reconnecting, offer a missed deletion only for an older record supplied by that account.
- **Upstream connections to check after a merge**
  - `AppConfig.swift` owns the iCloud switch and database startup. Restore the queue settings there before either channel runs.
  - `CloudKitSyncManager.swift` owns deletion dispatch and the zone token. Keep the annotation preflight and finish replay only after the last successful page.
  - `AnnotationRepository.swift` opens the database for every writer. Keep the trigger install, local purge bypass and transactional import hooks. Preserve a newer clock even for identical fields.
  - `AnnotationStore.swift` owns cache updates and events. Route account changes through that same path once per transaction.
  - `Maktabah.xcodeproj/project.pbxproj` lists sources per target. Keep `AnnotationSyncQueue.swift` beside the repository in all five source phases, including extensions.
    `Targets/targets.json` lists it too for the share and system-intents extensions; without it the generator removes the file from them.
- **Tests** include the multi-device SQLite cases in `Tests/HQ/notes-sync`, the cloud-envelope controls and `NotesSyncStoreTests`.

## Annotation sync checks on Linux (2026-12-27)

- **Before** the standalone tests could not compile the current repository or locate the ledger and pending-delete SQL.
- **Now** the controls supply the missing localization, lifetime and logging boundaries and compile the identity source.
  The Linux envelope tests use their existing OpenSSL digest for legacy IDs as well as UUIDs.
- **Why** the two-channel tests need the original SQLite repository and exchange ledger.
- **Do not break** the original pending ACK, immutable rich source or the production Apple digest.

## A note in the learner's own notes app (2026-12-27)

- **Before:** a note could be written only inside Maayanot. The app did not tell Shortcuts where its iPad window is.
- **Now:** "Note in Notes App" is in the menu of selected words (book page and study panel) and in the reader's "…"
  menu. It hands the words, the source and a link back to the iTorah shortcut, which opens the notes app the learner
  chose there: beside the book on iPad, in its place on iPhone. "Choose Notes App" in the notes settings opens that
  choice. The app also gives Shortcuts two actions, the window's place and its details.
- **Why:** David asked for the buttons planned in Asana, starting with this one.
- **Where:** `MaayanotShortcutNote`; the request itself and the window reading are in iTorahShortcutsKit
  (`AppActionRequest`, `AppWindowMonitor`), shared with Navon. `WindowActions.swift` is generated by the kit's
  `HostIntegration/install-window-actions.py`; change it there.
- **Do not break:** the envelope's keys and limits are a contract with the shortcut. The words go whole or not at all
  (over 3,000 characters the action is disabled). The link opens a new tab, and one that is too long gives up its line
  before it is left out. The notes app is chosen in the shortcut only, never kept a second time here.
  The window is taken from a view inside it, because two iPad windows can be active together.
- **Shortcut name:** the button asks the shortcut named `iTorah` (`iTorah Beta` until 2026-12-27; three shortcuts became one).
  The name is written only in iTorahShortcutsKit, so a rename is a new kit revision here.
- **Fixed with it:** "Copy with Source" in the study panel credited a commentary without a Hebrew name to the book it
  comments on. It, and the note, now keep the commentary's own reference.
- **Guarded by** `MaayanotShortcutNoteTests`, `MaayanotIconTests` and the kit's own tests. Where the windows land
  can be checked only on a real iPad.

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

## First-run source screen (2026-12-27)

- **Before:** on "בחירת מקור לספרייה" the names and descriptions in the two buttons were light blue on a pale fill:
  2.64:1 and 1.68:1 in light mode. The grey lines above them were pale too.
- **Now:** names use the label colour, and descriptions, the badge and the explanation use the quieter label the notes
  list has (`BootstrapSourceText` in `BootstrapView.swift`). The explanation on the Sefaria confirmation does too.
  Icons, arrows, fills, sizes and layout are unchanged.
- **Why:** David asked for readable text there, 4.5:1 or more, without changing the original look.
- **Original files touched:** `BootstrapView.swift` is an original file, but only the two source screens the fork added to
  it changed; no original line did.
- **After an upstream merge:** nothing special. If these screens move to a file of their own, `BootstrapSourceText` goes along.
- **Do not break:** inside a bordered button `.primary` and `.secondary` mean shades of the tint, so the colours must be
  given outright. `BootstrapSourceTextContrastTests` checks both appearances and both themes.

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
