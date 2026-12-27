# Maayanot changes

## External library metadata (2026-12-27)

- Preparing the native SDK writes a Widget receipt and an installation record, which previously stopped the bridge even for a verified install. Check their exact published bytes, installer ownership and complete source validation. Reject any other SDK edit, incomplete installation or missing Node host input. Covered by two portable controls.
- The project and package lock used iTorahAccountKit `f25c8406`. Pin both to `93b94d5e` for the shared revocation and account-switch fixes. Keep the gateway corrections from the previous revision and the existing app screens. The portable pin test checks both files.
- The native Hanlin connection had no default deployment. It now uses the active shared iTorah account and the original native scene, revalidating identity on every credential request. Keep explicit OAuth deployments, exact-session teardown and account isolation.
- Siri and Shortcuts can call the same four metadata actions through the existing Hanlin dispatcher. The open-book switch remains local. Do not publish selections, notes or trusted native mutations through this grant.
- The app SDK had newer presentation fixes and lacked the gateway transport. During Pod preparation, verify the four reviewed bridge sources and compose one ignored SwiftPM tree over the pinned SDK. Preserve all other SDK sources, native inputs and UI. The portable composition controls and OtzariaHanlinBookAccessTests guard these boundaries.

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

## 2026-12-27 • Signed device enrollment

The account bridge previously supplied an installation label without proof of possession. Use AccountKit 920a9883c9b71efe6d5afc109edfbb921946eb99 to sign the issuer's challenge for the exact live namespace and scene. The same device digest must reach gateway registration. Preserve the app's own active-account checks, consent, dispatcher and unrelated transports. No screen or entitlement changes.

## 2026-12-27 • Check Maayanot bridge projection for duplicate module definitions

The existing four-file projection shared native code, but lacked a regression check for duplicate SDK targets. Exercise the real pinned manifests, module maps, Objective-C and Swift witnesses and the four bridge replacements on Linux. Keep the existing projection, native inventory and admission checks unchanged. Keep the host revision and each package product and module unique. Run `python3 -B Scripts/CI/test_maayanot_bridge.py` with the locked Hanlin Git objects in a sibling clone. An unsigned simulator build remains pending.
