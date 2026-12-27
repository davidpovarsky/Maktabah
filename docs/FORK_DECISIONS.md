# Fork decisions

Deliberate choices in this fork that differ from the original Maktabah or from what the code looked like
before. Read the entry for an area before you change or revert it. Add an entry with every new deliberate fix.

Each entry gives: what we do, why, what breaks if it is undone, where (file and symbol), the commit, and the
test that guards it. "Reason not recorded" means no commit, spec or note gives the reason; do not invent one.
Commits are on `codex/maayanot-integration-20261222` unless noted.

Guard tests written for this file are in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift`. They were written without a build; they are
first compiled and run in the second integration build. Until then they are unproven.

## UI fidelity

### Stay faithful to the original Maktabah
- **What:** The interface follows upstream Maktabah (bismillah-100/Maktabah). Its components, colours, titles,
  lists and toolbars are reused. Something new appears only where the owner asked for it.
- **Why:** Owner rule, 2026-12-21.
- **If undone:** Screens drift from the original and the owner rejects them.
- **Where:** `AGENTS.md`, "Standing UI rule"; `DESIGN_LANGUAGE.md`.
- **Commit:** 067f0d26ff.
- **Test:** none.

### Deviations the owner approved
- **Notes screen improvements.**
  - What: Place, quote, note and tags on each row. Group counts. Book, colour and kind filter chips beside the
    original tag chips. Short lists (30 notes or fewer) open expanded. Explained empty and no-match states.
  - Why: Owner approved after a mockup. Kept in its own commit so that it can be taken or dropped alone.
  - Where: `iOSAnnotationViewController`, `iOSAnVC+TagFilter`, `iOSTagFilterHeaderView`, `AnnotationContentView`,
    `AnnotationViewModel` (`selectedBookId`, `selectedColorHex`, `kindFilter`), `AnnotationTreeFilter`
    (`AnnotationKindFilter`), and the sidebar Highlights/Notes rows in `iPadLayout`.
  - Commit: 878cdf19bd.
  - Test: `MaktabahTests/AnnotationTreeDiffTests.swift`, suite "Notes list filters".
- **"Sort by place in the book" and "פרק" for whole-chapter notes.**
  - What: Notes order by reference (Genesis 1:3), where the printed page is 1 for every note. A note on a whole
    chapter shows "פרק א׳". Nothing stored changes.
  - Why: Owner request.
  - Where: `AnnotationTreeBuilder.referenceNumbers`, `AnnotationContentView`, `AnnotationListView`.
  - Commit: 291035a93d.
  - Test: "Notes list place order" in `AnnotationTreeDiffTests.swift`.
- **Add-ons and share icons in the editor's "Note" heading.**
  - What: The icons sit at the end of the original's Note heading, not in the toolbar or in rows of their own.
  - Why: Owner feedback. The form keeps the original's rows and fits without scrolling.
  - Where: `iOSAnnotationEditorSheet.noteHeader`.
  - Commit: 02fe38b5b6.
  - Test: `MiniAppsAnnotationAcceptanceTests` (UI).
- **"Report a problem" row (`settings-report-problem`).**
  - Why: Owner request. It uses the shared iTorahDiagnosticsKit (see Diagnostics report below).
  - Commits: 5ef0554cf3, 564d5e0ba1.
  - Test: no test for the row itself.
- **The "Assistant and add-ons" settings section.**
  - What: The Hanlin launcher (one picker: hidden or one of three styles) and the add-ons preferences.
  - Why: These are ours; the original has neither.
  - Where: `SettingsView.assistantSection`, `MaayanotHanlinLauncherSettingsRow`.
  - Commit: 5e58492f5b.
  - Test: no test.
- **Search result cards, panel cards, loading placeholders and the zoom from a result into the book.**
  - What: One card per book in search results; the study panel's card surfaces; placeholder cards while an
    online search loads (after 300 ms, for at least 400 ms); the zoom from the tapped result
    (built in the app since 2026-12-23, see "The iPad reader is never pushed").
  - Why: The design in `search-cards-design/SPEC.md`, which the owner approved on 2026-12-21 ("implement
    exactly"). The spec is kept outside this repository.
  - Commits: 1b755d39b2, cfd073b1f9, 024ffb104c, 22794bd24c.
  - Test: no test for the design itself. See also "No zoom on iPhone" and "The found line stays in place".
- **Link details shown inside the study panel.**
  - Commit: 219ca2c48d.
  - Why: reason not recorded.

### The study panel stands on the reader's paper
- **What:** The panel's background is the reader's paper (white, sepia, grey, dark brown or black), and its
  cards are a 5% shade of it. Its text, secondary text and accent come from `MaayanotPanelPalette`, chosen per
  paper, and its light or dark follows the paper, not the system. All of the panel's secondary text (commentator
  previews, counts, "אין הערות" and the like) uses the palette's secondary colour; Add Note is a capsule like the
  panel's other buttons.
- **Why:** The approved card design: the panel's surfaces are a shade of the page. The package's system
  background left the panel black beside dark-brown paper and white beside sepia (second integrated build). The
  system's secondary colour and 70% of the primary measured 3.0-4.1:1 and 3.75:1 on some papers, and the system
  bordered button could not reach 4.5:1 on grey paper with any tint (third integrated build).
- **If undone:** A black or white block beside the page; faint previews and counts on grey, sepia and white paper.
- **Where:** `MaayanotPanelPalette` and `maayanotPanel(paper:)` in `OtzariaReaderSourcesInspectorHost.swift`;
  in the kit, `TorahSegmentDetailView` uses `theme.secondaryText` and `TorahStudyCapsuleStyle`.
- **Commits:** ab17f31e0c, b7942c301f; kit 49d38b4, 3d6c052, 078bdce.
- **Test:** `MaayanotPanelPaletteTests` (every paper, system light and dark, 4.5:1 for text, secondary text,
  accent, capsule buttons and the current shortcut).

#
## Note editor

### The original form, restored
- **What:**
  - One Cancel and one Save in the toolbar: `annotation-cancel-toolbar`, `annotation-save-toolbar`.
  - Sections in the order Note, Style, Tags, Delete. Delete (`annotation-delete`) appears only for a saved note.
  - New notes open with the keyboard.
  - A changed note cannot be swiped away (`interactiveDismissDisabled` when `hasUnsavedChanges`).
  - The text view grows up to 260 pt.
- **Why:** Duplicate Save/Delete/Cancel rows and toolbar icons were added in the fork; the owner wants the
  original editor.
- **If undone:** Two of each control, and a swipe loses edits.
- **Where:** `Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift` (upstream-owned).
- **Commit:** 834f9859da.
- **Test:** `ProductionAnnotationEditorAcceptanceTests`, `HighlightAnnotationAcceptanceTests` and
  `NativeRoutingAcceptanceTests` (UI, by those ids).

### Opening an underlined note keeps its colour
- **What:** The underline switch is a binding (`underlineBinding`), not `.onChange` on the state.
- **Why:** `.onChange` also ran while the editor opened and repainted every underlined note.
- **Where:** `iOSAnnotationEditorSheet.underlineBinding`.
- **Commit:** 834f9859da.
- **Test:** no test.

### Fixed palette
- **What:** The five colours keep their order. A note with another colour shows it as one extra circle.
  Colours within 0.02 of each other, or that differ only by light/dark mode, count as the same circle.
- **Why:** The order moved with the last choice, and stored hex values made duplicate circles.
- **Where:** `UserDefaults.defaultHighlightColors`, `iOSAnnotationEditorSheet.isSameColor`.
- **Commits:** 02fe38b5b6, ee60aeb5d7.
- **Test:** no test.

### Plain colour names
- **What:** Simple colour names in the menu, on the circles and for VoiceOver.
- **Why:** The system's names repeated ("red" for both red and pink).
- **Where:** `AnnotationColorName`.
- **Commit:** a7e7247306.
- **Test:** no test.

### A new panel note starts on the first palette colour
- **What:** Uses `UserDefaults.defaultHighlightColors.first`, not the yellow #FFFF00.
- **Why:** That yellow is outside the palette and showed as a sixth circle.
- **Where:** `iOSReaderWorkspaceView`, the study panel's new-note presentation.
- **Commit:** f3a5e28fbd.
- **Test:** no test.

### The study panel's note sheet has one height
- **What:** No medium/large detents.
- **Why:** With two heights, the sheet jumped when the keyboard closed.
- **Where:** `iOSReaderWorkspaceView`.
- **Commit:** 4c6436f2a5.
- **Test:** no test.

### The editor column is attached only when a docked editor exists
- **What:** The window-wide `.inspector` for rich editors is attached only if a registered editor supports
  `.sidebar`. This is decided once per process (`hasSidebarEditor`), so the root view never changes.
- **Why:** Attached with no such editor, UIKit showed an empty ~255 pt column beside every iPad screen after a
  visit to the notes list, and kept it on every tab.
- **If undone:** The empty column returns. Making the decision change at run time rebuilds the root view.
- **Where:** `AnnotationEditorPresentationHost.hasSidebarEditor`, `AnnotationEditorSidebarColumnPolicy.isNeeded`,
  `AnnotationEditorSidebarColumn`.
- **Commit:** 3e1727d4c0. The rule was moved into `AnnotationEditorSidebarColumnPolicy` (same behaviour) so that
  it can be tested.
- **Test:** `AnnotationEditorSidebarColumnGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift`. It guards the rule, not the modifier:
  attaching `.inspector` without the `enabled` check would not fail it.

### One expand button opens the Notebook editor, without Anytype
- **What:**
  - The note sheet has one icon button, "Expand" (`annotation-expand`), beside the add-ons icon. It opens the
    Notebook editor full screen with the text already typed. No editor menu, format choice or conflict rows.
  - Notebook compiles, registers and opens without the Anytype framework. What both editors share is in
    `AnnotationEditorEntryShared.swift`. A build that has the framework keeps its editor chooser.
  - Text left without formatting returns to the sheet and is saved by the sheet's own Save. Only formatted text
    becomes a formatted note, which the sheet shows read-only, with its tags still editable.
  - The text kept beside the formatted body is readable text, not Markdown marks.
  - The bar above the keyboard is Notebook's own, limited to editing (`limitsWritingBarToEditing` in its SDK).
- **Why:** The owner chose Notebook alone, without Anytype, behind one simple button instead of technical menus
  (2026-12-23). An ordinary note stays ordinary because a formatted one cannot be edited in the sheet or in the
  Mac app.
- **Rejected:** Registering Notebook with all its display modes: `.sidebar` brings back the empty iPad column (see
  the entry above). Turning a formatted note back into plain text: the storage contract has no such save.
  Notebook's whole bar: its attachment, drawing and camera buttons need folders this app does not grant.
- **If undone:** The shipped builds, which have no Anytype framework, have no expanded editor at all.
- **Where:** `AnnotationExpandedNoteEntry.swift`, `AnnotationEditorEntryShared.swift`, the `Notebook` folder, and small
  `#elseif` branches in `iOSAnnotationEditorSheet.swift` (upstream-owned).
- **Commit:** fc39c0b497.
- **Test:** `NotebookExpandedNoteTests`, `NotebookAnnotationConsumerTests` in `Maktabah-iOSNativeTests`.

## Settings

### Hidden settings, and how to restore them
- **What:**
  - Choices the app can make itself are automatic and hidden. Every saved value stays in effect.
  - Development and qualification rows exist only in DEBUG builds:
    - search diagnostics (`settings-search-diagnostics`)
    - the active backend id and transition state
    - cross-platform sync and its worker address (`debugSyncSection`)
    - the editor presentation row
  - Editor type choices show only in DEBUG, or when an override is saved, so that it can be undone.
  - "Prepare existing notes" (`annotation-backfill-settings`) moved into the editor settings. It is hidden in
    ordinary builds and never runs by itself.
  - The one-row Advanced page is gone; its row is back in the notes section.
- **Why:** Owner: fewer technical rows; debug and qualification screens only in debug builds.
- **Restore:** Use a Debug build, or remove the `#if DEBUG` around the row. Stored keys were not renamed.
- **Where:**
  - `SettingsView` (upstream-owned): `helpSection`, `debugSyncSection`, the library source section.
  - `AnnotationEditorSettingsRows` in `AnnotationEditorSettingsUI.swift`.
- **Commits:** 5e58492f5b, 4c6436f2a5.
- **Test:** `UnifiedAnnotationEditorPreferenceAcceptanceTests` and `ProductionAnnotationEditorAcceptanceTests`
  (UI) cover the editor rows. No test for the other hidden rows.

### Full resync uses the normal action colour
- **What:** The full resync action is no longer red.
- **Why:** It fetches everything again and deletes nothing. Red marks a destructive action.
- **Where:** `SettingsView`, the notes section.
- **Commit:** 26afc83d9c.
- **Test:** no test.

### Settings switches use the original's orange
- **What:** `SwitchToggleStyle(tint: .header)`, not the app's green.
- **Why:** The original's switches are orange.
- **Where:** `SettingsPageStyle`.
- **Commit:** 4c6436f2a5.
- **Test:** no test.

### The assistant's screens use the app's colours
- **What:** `MaayanotHanlinAppearance` turns the app's theme into the SDK's `HanlinHostColors`: page, cards, text,
  secondary text, tint and text on the tint. `.maayanotHanlinColors()` puts it on the connection settings, the
  chat, the launcher, the add-ons catalogue, the share sheet's question screen and the status line. Everything
  they open inherits it.
- **Why:** Owner decision, 2026-12-22: the SDK inherits the host app's colours, in settings and every other
  screen. The connection settings showed white cards on beige, and the app could not reach those rows.
- **Details:** The system theme passes only the tint of the screen around it, as before, so the SDK keeps its
  system look and the original label colour on filled buttons. The reader's paper stays the
  conversation's background. Secondary text is darker than the system's, which is 3.0:1 on beige. Text on the tint
  is white where that reads at 4.5:1 and black otherwise. The tint itself as text is about 3:1 on light beige, as
  in the app's own Settings; it was left alone to match them.
- **If undone:** White cards and blue controls inside the beige app.
- **Where:** `Source/ChavrusaText/HanlinHostAdapter/MaayanotHanlinAppearance.swift`. The SDK side is in its own
  `docs/FORK_DECISIONS.md`, branch `codex/host-appearance-20261222`.
- **Commit:** 8206470cb3, on `codex/hanlin-host-appearance-20261222`. It compiles only with that SDK branch.
- **Test:** `MaayanotHanlinAppearanceTests`. Written without a build; not yet run.

### The Action and Share extensions use the same assistant colours
- **What:** The "Ask about a passage" screen uses `.maayanotHanlinColors()` in both extensions. It is the only
  Hanlin screen there, and the app itself does not compile it. Its privacy line uses the host's secondary text.
- **Why:** Owner decision, 2026-12-22: the colours are inherited everywhere. Build 4 failed because the extensions
  lacked the mapping, so 04802e0cd6 left them with the SDK's colours, white inside a beige share sheet.
- **Which theme:** The one chosen in the app. `useDefaultTheme` was already published to the existing App Group by
  `MaayanotSystemDefaults` and is copied when the extension opens. No group or entitlement was added. With no
  choice, or before the app has ever run, it is the app's default palette in the system's light or dark.
- **Shared files:** The mapping, `MaayanotCoverPalette` (moved unchanged out of `MaayanotBookCover.swift`, so the
  cover view stays out) and, for Action, `ThemeComponents.swift`, which Share already had. No settings owner.
- **Membership:** `Targets/targets.json` lists the files and `HanlinPlatformContracts`. That module was already
  linked through HanlinChatUI. Only these entries were added to the project: a full run of the generator also
  changes unrelated entries, because the project had already drifted from it.
- **If undone:** White assistant screen in the beige share sheet. If only the membership is undone, both
  extensions fail to compile.
- **Where:** `MaayanotHanlinSharePresentation`, `MaayanotCompactHanlinView`, `MaayanotCoverPalette.swift`.
- **Commit:** on `codex/hanlin-extension-appearance-20261222`.
- **Test:** `testTheExtensionsReceiveTheChosenTheme`. Written without a build; not yet run.

### Diagnostics report: contents and privacy
- **What the report holds:** OS version, app version and build as numbers, the active library, and plain states
  (ready, missing, needs repair, failed, unknown) for the books, the dictionary and the two search indexes.
  It also holds the library release number.
- **What it never holds:** Notes, searches, history, book names, paths, release tags or error text.
- **How it is used:** Each tap reads local state once, with no network, download or repair. The user sees the
  report and shares it from the system sheet; nothing is sent by the app. The file is `Maayanot-report.json`.
- **Why:** Owner request for a shared, private report. SearchDiagnosticsView stays debug-only and is not
  polished, because the kit replaces it.
- **Where:** `Source/ChavrusaText/Support/MaayanotDiagnosticsReport.swift`, `ReportProblemRow`. The adapter lives
  in the fork layer because `Source/Features` is upstream-protected.
- **Commits:** 5ef0554cf3, 564d5e0ba1, ef3a621ab0.
- **Test:** `Maktabah-iOSNativeTests/MaayanotDiagnosticsReportTests.swift`.

## Lists and direction

### Original row order in Hebrew
- **What:** The shared list row puts the arrow, icon and name in that order from the reading side, with the
  indentation on that side. Separators start under the name.
- **Why:** The row had been switched to the natural direction, but its subviews kept the forced left-to-right
  order. That reversed rows in Hebrew in the library tree, the search book filter, narrators and note groups.
- **If undone:** Hebrew rows read backwards.
- **Where:** `ListContentView` (arranged order, `indentConstraint`) and
  `BaseHierarchicalListViewController.setStandardItemSeparatorHandler`. Both are upstream-owned.
- **Commits:** 24c3dd20a7 (also 2ca84c3476).
- **Test:** `ListRowOrderGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift` (the arrow's side in right-to-left and left-to-right
  layout).

### A mark belongs to the text version it was made on
- **What:** Before a stored mark is drawn, the words it was made on (`context`) are compared with the text at
  its offsets, vowels and directional marks aside. On a match it is drawn there; if the words are elsewhere in
  the same text it moves there; otherwise nothing is drawn. A note whose words are only spaces (a whole-chapter
  note) draws nothing; a mark without stored words keeps its offsets. Stored notes do not change.
- **Why:** Owner/coordinator request after the third integrated app: a translation shares the content id, so a
  Hebrew mark was drawn on the same character offsets of the English text, on the wrong words (and the other
  way round).
- **If undone:** the user's own marks appear on unrelated words in another language's text.
- **Not done yet:** a quiet sign on the verse when the mark's own version is not shown (the request's example).
  It needs a render flag the reader does not have; for now such a mark is simply not drawn.
- **Where:** `CrossBackendAnnotationResolver.placed(_:in:)`, used by `annotations(forBookID:...)` for the marks
  stored with the content id.
- **Commit:** see `git log -- Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift` (2026-12-22).
- **Test:** `AnnotationTextVersionTests` in `Maktabah-iOSNativeTests/AnnotationTextVersionTests.swift`.

### English translations read left to right
- **What:** Text direction follows the first letter that has one, per paragraph. Hebrew and Arabic read right to
  left; Latin text reads left to right.
- **Why:** The reader forced right-to-left on any text in one language, a rule from the Arabic original. English
  was right-aligned, with its punctuation at the wrong end.
- **Where:** `ArabicTextRenderer.startsRightToLeft` and `iOSReaderView` (`_ReaderTextContentView`). Both are
  upstream-owned.
- **Commit:** 09cd30a06a.
- **Test:** `TranslationDirectionGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift` (the first-letter rule and the rendered
  paragraph direction).

## Search

### One sort control, and the original's book filter in the results header
- **What:** The round sort button is gone; sorting is the header's Sort chip (`global-search-header-sort`).
  The original's "filter by books" field (`global-search-result-filter`) sits beside the title, or under it on
  iPhone and at large text sizes. The header keeps its height when the keyboard opens.
- **Why:** The owner's own requests (commits dated 2026-12-22): one sort control, and a small search field that
  is the original's own filter field. The round button repeated the chip's menu; the magnifier opened a
  separate filter row the original does not have. At large sizes the keyboard squeezed the header, and the
  field covered the count.
- **Where:** `GlobalSearchResultsHeader`, `ResultsBookFilterField`, `GlobalSearchHeader`.
- **Commits:** df1c7af103, f4672c9338, 89e98d153c, 33fe678a8a.
- **Test:** `GlobalSearchNativeAcceptanceTests` (UI) uses the field and the chip.

### Search animation
- **What:** On submit, the main search field's magnifier travels a small circle without turning (3 pt sideways,
  4 pt up, 1.2 s a round, linear, in the tint colour) and glides back to its place in 0.22 s ease-out when the
  search ends, fails, is stopped or replaced, when the screen goes away or the app goes to the background. For
  300 ms nothing else changes: whatever was on screen at submit (results, "no results", an error, the history)
  stays until the placeholders or the answer arrive, so no other screen flashes in between. After 300 ms without an answer: the placeholder
  cards and the "searching…" header with Stop, shown at least 400 ms. After 5 s the same line says "still
  searching…". The results fade in once, 0.25 s, all cards together, over placeholders that stay solid until
  the fade ends; an answer within 300 ms replaces the old results at once. Reduce Motion: the magnifier does not
  move, and results appear at once. The results header's book filter field is not affected.
- **Why:** The owner approved this demo on 2026-12-22 (search-cards-design/search-animation.html).
- **If undone:** A blank or flashing screen on a quick search, no sign of life in the field while Sefaria
  answers, and cards that go pale while replacing the placeholders.
- **Where:** `SearchPlaceholderTiming` (the timing, as pure values) and `GlobalSearchContent.updatePlaceholders`;
  the magnifier in `GlobalSearchTextField.setSearching` (its leftView layer only, so text and cursor stay put);
  `heldResults` and `stillSearchingText` in `UnifiedSearchSessionController`; `SearchModeView` shows the held
  results unpaged.
- **Late answers:** a late answer of an older query cannot end the newer one: every submission runs
  `stopEngineWork`, which advances `searchGeneration`; the Sefaria observer and the Zayit task check it before
  they touch `isSearching`, and the Otzaria engine checks its own `searchGeneration` before `isSearching = false`.
- **Test:** `SearchLoadingTimingTests` (under 300 ms, over 300 ms, 5 s, stop, a replaced query, Reduce Motion,
  the magnifier's circle, the screen kept at submit).
- **2026-12-23, after measuring app 6 against the demo:** the old screen, the placeholders and the answer are now
  layers in one fixed order (`GlobalSearchMotion`, `SearchLayers`), each put in place before the one over it fades.
  The magnifier rests when the answer is seen, not when the engine ends. While only the words are edited the old
  results stay, dimmed and not opening. The same now holds for other books, engine or options, see "A changed
  setting searches again by itself".
- **Rejected:** choosing one screen at a time with an animated change between them. SwiftUI drew the history for
  25-40 ms while the kept screen was released, and a second, still empty copy of the placeholders under the answer.

### A changed setting searches again by itself (2026-12-25, approved by the owner)
- **What:** Other books, sort, mode or options run the search again 0.6 s after the last choice, or when the options or
  book sheet closes. Until then the old results stay, dimmed and not opening. The notice "the search settings changed"
  is gone. Edited words still wait for the learner, and a stopped search stays stopped.
- **Why:** The owner disliked the empty page with its "Search Again" button (2026-12-25).
- **If undone:** every change of a setting empties the page and needs another tap.
- **Where:** `configurationDidChange` and `searchAgainForSettings` in `UnifiedSearchSessionController`.
- **Test:** `SearchLoadingTimingTests.testChangedSettingsSearchAgainByThemselves`. Not yet built or seen on screen.

### "All the words" in Sefaria is one question (2026-12-25)
- **What:** Several words go to Sefaria's search in one request that allows them any distance apart in a passage. The
  words were asked one by one before, 100 results of each at a time, and only the common ones kept. A quoted phrase
  among the words still goes the old way. In the embedded exact search the next page starts after the rows that were
  read, not after the fewer rows left once editions of one passage were joined.
- **Why:** Two frequent words needed page after page to find a few results, for up to 6 s and more for every part; the
  exact search asked for rows it already had.
- **Measured (live server, 2026-12-25):** "לחתוך צנון": 10 results after four rounds and 8.8 s before; now the first
  100 of 293 in 1.6 s, with all 10 of the old ones among them.
- **If undone:** searches by several words take many requests again.
- **Where:** `SefariaRemoteStore.anywhereInPassage`, `SefariaEmbeddedSearchAdapter.executeSearch`.
- **Test:** `SefariaTextBeforeContentsTests.testAllTheWordsAreOneQuestion`.

### A search card has one long-press preview (2026-12-25)
- **What:** Touching the name, the place or the text of a result lifts one preview with all three, and the same menu.
  The name of a book with several places keeps its own menu, for deleting all of them.
- **Why:** The card is several List rows (below), and each lifted alone.
- **Where:** `SearchResultPlaceMenu`. Not yet seen on screen.

### The page takes the card's colour on its way (2026-12-25, approved by the owner)
- **What:** On iPad the page that shrinks back to its search result turns into the card's colour in the first moments,
  and a page that opens grows out of it. Library covers are unchanged.
- **Why:** A white reader over the brown results showed as a white sheet until it landed.
- **Rejected:** giving the results the reader's colour: one tab would then differ from the rest of the app.
- **Where:** `MaayanotReaderTransition`. Not yet seen on screen.

### Search cards open in rows
- **What:** Each found place is four List rows of its book's card: the place line and arrow; the lines before
  the found one; the found line; and the rest of the found line, the lines after it, the buttons and the
  edition. The found line is the same text folded and open (it starts shortly before the found words and holds
  about three lines; an open place shows what it leaves out above and below it), so its row never changes
  height. The rows above and below it are always in the list and grow from no height, with the spring, or at
  once under Reduce Motion. VoiceOver reads the whole found line once, on its own row.
- **Why:** While a List cell's height animates, UIKit keeps the cell's content centred, so a place drawn as one
  row showed its place line missing and its found line cut and offset in the first frames of opening, whatever
  the SwiftUI layout inside it (second integrated build, 2026-12-22). For one fix round (9c5c298be2) the row
  took its new height without animation; the approved design has the rows below move smoothly, so that was
  replaced. Rows inserted and removed instead of growing left a gap in the card while they faded in.
- **If undone:** The place line and found line are cut or misplaced while a result opens or folds.
- **Height by progress (2026-12-23):** a List row whose final height alone changes takes it in one step: in
  build 5 the found line and the cards below jumped at once and only the new lines faded in (measured frame by
  frame). The growing rows now show a fraction of their measured full height, driven by an Animatable progress
  that the toggle's spring moves, so the List gets a new height in every frame; in a stand-alone sample the
  found line and the card below then move together over the whole spring (about 16 steps instead of 1), and a
  line that arrives during the opening retargets smoothly. Inserting rows instead also moves smoothly but shows
  a gap while the new cell fades in; a ScrollView with a LazyVStack would lose the List's swipe actions. The
  per-place state is written only when a value changes. Folded, the growing rows are laid out for the open
  state (hidden from VoiceOver and taps), so their height is known before the first opening; text that loads
  while a place is open grows its row with the same spring; folding during an opening reverses from the
  current height.
- **Where:** `SearchResultPlacePart`, `SearchResultPlaceRow` and `SearchResultCardContent` in
  `SearchResultCard.swift`; `placeRows` in `SearchResultsListView.swift`; `defaultMinListRowHeight` 0 in
  `searchCardList`.
- **Commits:** 5a4518e1f5, 59e29cd057, 9c5c298be2, and the commit that brought these rows.
- **Test:** `SearchCardGrowthTests` (height by progress), `SearchFoundLineSplitTests` (the found line's three parts) and
  `SearchCardOpeningAcceptanceTests` (UI: opening and folding three places keeps the place line, the arrow and
  the places above where they were). The opening itself was checked in a
  stand-alone sample on the simulator (title on top, no gap, found line never cut); not yet in an app build.

- **The folded text is always the result's own (2026-12-24, replaces "the found line is the same text"):** after a
  place was opened, its folded text was the book's line and no longer the result's, with references the search
  index leaves out. Now the open line is the book's, cut at the words the folded card shows, never inside a
  short reference, with no "…" between its pieces. The found row can change height by a line where a reference
  stands in it. Rejected: the whole found line in one row, which would grow and be cut while it opens (above).
  Test: `SearchFoundLineSplitTests`.

### No zoom on iPhone
- **What:** On iPad a result zooms into the book. On iPhone a result opens with the standard push.
- **Why:** On iPhone, closing the book crashed. UIKit asserts that a zoom's source is in a window, and the search
  screen holding it had already left the window when the pop started. A stand-in source did not help.
- **If undone:** A crash on closing a book opened from search on iPhone.
- **Next step:** The zoom is off on iPhone only because of this crash. Try it again with a newer SDK.
- **Where:**
  - `iPhoneLayout`: no `searchResultZoom`.
  - `iOSMainView.adaptiveReaderPush`: no zoom argument.
  - `MaayanotReaderZoom` is used only from `iPadLayout`.
  - The `searchResultZoom` environment entry.
- **Commits:** 99f84ca2d6 (after a28a485088).
- **Test:** `iPhoneSearchZoomAcceptanceTests.testOpeningAndClosingAResultThreeTimesKeepsTheResults` (UI, iPhone
  simulator; skips with a message on iPad). It opens a search result and closes the book three times, and the
  app must still be running on the results. It uses the installed miniTest10 Otzaria fixture and the runner's
  `GLOBAL_SEARCH_TEST_QUERY`, like the other search acceptance tests, so it needs no network. A unit test
  would need the upstream-owned `iPhoneLayout`, `iPadLayout` and `iOSMainView` restructured.

### Exact-place lookup
- **What:**
  - A chapter or verse ("Genesis 1:3", "שמות כג:ד", "ברכות ב.") is answered from the local Sefaria library.
    Hebrew titles and numerals are read locally.
  - A whole section is proven by its section reference and its text. A single verse still needs a real segment
    reference.
  - The online resolver, used for other spellings, has an 8 s limit.
  - "Could not check right now" (`couldNotCheck`) is shown apart from "no such passage" and retries twice while
    the window is open.
  - The same lookup runs above the iPhone library's list filter.
- **Why:** Every chapter lookup was rejected as an invalid response, because the original offline content names
  segments by number only. Slow or offline lookups were shown as "not found".
- **Where:**
  - `LibraryPassageMatch` (`onlineLimit`, `Outcome.couldNotCheck`) in `LibraryCommandPaletteAdapter.swift`.
  - `EmbeddedHebrewReference` in `ActionBackendCoordinatorFacade.swift`.
  - `EmbeddedActionResponseProof`.
  - `iOSLibraryView`.
- **Commits:** 466c7f2bc5, 843a5f49f1, 3515af8ad9 (counts-only logs).
- **Test:**
  - `BackendSemanticsTests.testEmbeddedSectionIsProvenBySectionRefWithoutSegmentRefs` (section proof) and the
    existing strict segment test.
  - `PassageLookupGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift`: the 8 s limit, the time limit itself, "could not check" versus
    "not found", Hebrew numerals, addresses and titles. For the tests, `withTimeLimit` is no longer private,
    and the two "could not check" rules are now `LibraryPassageMatch.onlineLookupFailed` and
    `Outcome(matches:lookupFailed:)`; behaviour is the same.
  - The two retries are not tested. They are inline in two views, one of them upstream-owned
    (`iOSLibraryView`).

## Reader

### Loading state and retry on the page
- **What:** While a book's text has not arrived, the page shows the system `ProgressView` on the page's own
  paper colour, only after 300 ms. If loading fails, a short message with the error and "Try Again" replaces
  the error text that used to be drawn as page content.
- **Why:** Coordinator and owner rule, 2026-12-22: a tap must be seen to be received; online books can take
  seconds. A functional need, not a redesign.
- **If undone:** An opened book shows an empty page until its text arrives, and a failed load has no way to retry.
- **Where:** `iOSReaderView.swift`: `ReaderLoadingPhase`, `ReaderLoadingOverlay`.
- **Commit:** this entry's commit.
- **Test:** `ReaderLoadingStateTests` (the three states and the delay).

### The iPad reader is never pushed
- **What:** On iPad the open book (a `NavigationSplitView`) stands in place above the tab view, as a sibling of the
  screens' `NavigationStack`s. The zoom out of the tapped cover or result, and back, is built in the app: the page
  is scaled and moved from the card's frame. Without a card it slides in like a push; Reduce Motion fades it.
- **Why:** Since 867098da the split view was pushed into the library's stack, to get the system zoom. SwiftUI then
  sometimes laid out the reader and its toolbar without end. In a small sample with no app code, 20 runs each on a
  busy Mac (load over 100), the pushed split view looped in 16 runs, and 13 with a note editor over it; this
  structure in none of 20 and 20. In the original Maktabah the split view is the root of
  the iPad screen. That the push is the cause of the stall in the app itself is not proven yet.
- **If undone:** Opening a book on iPad can freeze the app while the device is busy.
- **Rejected:**
  - The split view in a `fullScreenCover` with the system zoom. No loop in 20 runs, but in the sample a sheet asked for by the screen
    below (here settings, book information, error messages) closed the book and did not appear.
  - In place inside the tab, with the tab bar hidden. The library dropped by one row for a frame on opening.
  - Removing the library while a book is open, as before 867098da: it loses its scroll place and open pages.
- **Differs from the system zoom:** no pinch to close the book, and no rounded corners while it moves.
- **Where:** `MaayanotReaderStage`, `MaayanotReaderZoom`, `MaayanotReaderTransition` in
  `MaayanotLibraryHomeView.swift`; `iPadLayout.body`; `MaayanotNativeRoutingWitness` measures again on landing.
- **Commit:** this entry's commit, on `codex/ipad-stall-fix-20261223`.
- **Test:** `ReaderStageTests` (iPad simulator only): the reader of the real layout is in no stack and no tab.

### The iPhone reader's bottom bar holds the original's buttons only
- **What:** On the iPhone the bar has the original Maktabah's buttons: place, back, forward, notes, contents. The
  assistant (sparkles) is the last row of the reader's "More Reader Actions" menu there. The place label gives way
  to the buttons: first without the book's name, then shortened in the middle. The header shows the full place.
  The iPad's bar is unchanged.
- **Why:** The bar stays faithful to the original (standing UI rule). The added assistant button, or a long place
  such as "ברכות דף קכ״ב", folded the contents button into the system's "…". In the simulator (iOS 27.2) that "…"
  opened nothing, in the app and in a sample with only this bar, so the contents were out of reach in portrait.
  Not tried on a real iPhone.
- **If undone:** The contents button disappears from the iPhone reader again.
- **Rejected:** Ordering the assistant last, so that it alone folds: it leaves a "…" that opens nothing. Shortening
  the label only by its middle: it cut the chapter or page.
- **Where:** `iOSReaderBottomToolbarView.placeLabel`, `MaayanotHanlinReaderMenuRow`, `iOSReaderView.moreActionsMenu`.
- **Test:** `ReaderBottomBarTests` (runs on an iPhone simulator only).

### The bottom bar and its slider name a paragraph only when one was chosen
- **What:** In an Otzaria book the place label of the bottom bar and of the slider's popover shows the page or
  chapter ("ברכות, דף ב."). A paragraph appears only while text is selected. Now on the iPhone too, and in the short
  label. A book whose contents name no page or chapter keeps the line's own reference.
- **Was:** The iPad had this rule since 60cc8583e; the iPhone showed the reference of the page's first line, such as
  "ברכות, ב., א", as if paragraph א had been chosen.
- **Why:** The owner asked for it on 2026-11-02 (Asana 1220120627071765); the bug check of 2026-12-27 found it still
  there on the iPhone.
- **Not changed:** the line under the book's name at the top still shows the full place.
- **Do not break:** VoiceOver reads the full label with the book's name, also where the short one is drawn.
- **Where:** `ReaderNavigationDisplayPolicy.label`, `ReaderNavigationDisplayLabel`,
  `iOSReaderBottomToolbarView.placeLabel`.
- **Test:** `ReaderBottomBarTests.testTheBarNamesAParagraphOnlyWhenOneWasChosen`. Not yet seen on screen.

### Library place lookup ends within a limit, even when nothing answers
- **What:** The place lookup behind the library search (iPhone row and iPad window) gives the local library 8 s,
  the online one 8 s, and the row a total of 12 s per attempt; after that it says "לא הצלחנו לבדוק עכשיו" and
  retries twice. `withTimeLimit` no longer waits for an operation that ignores cancellation. Each start, cancel
  and end is logged (counts and reasons only).
- **Why:** On app 5 (iPhone, clean install) the row stayed on "מחפש את המקום…" for good although the library had
  loaded: the local resolver waited for a session without a limit, and the old `withTimeLimit` (a task group)
  waited at its end for the resolver it had cancelled, so not even the online limit took effect.
- **If undone:** A lookup that never answers keeps the search screen on "looking" for ever.
- **Where:** `LibraryPassageMatch.find`, `LibraryPassageMatch.withTimeLimit`, `LibraryPassageLookupRow`.
- **Commit:** a0ff411b49.
- **Test:** `LibraryPassageLookupRowTests.testALookupThatNeverAnswersEndsInCouldNotCheckWhileTheListRedraws`.
- **Then (observed on app 5, 2026-12-23):** with the online library the place was found, but only after about
  25 s on a clean iPhone (the resolver runs the whole catalogue through the action engine), and on the iPad the
  first try answered "backend_unavailable" while the catalogue was settling. Sefaria's name service answers the
  same question in 0.2–0.4 s. `find` now runs both side by side (`firstPlaces`) and takes the first place found;
  within 8 s it answers "could not check" if neither found one. Test: `PlaceLookupRaceTests`.
- **Library on the device first (build 7):** with the embedded Sefaria library the name service is asked only if
  the local resolver has found nothing after 1.5 s or ended without a place. Typed text stays on the device when it
  can answer, and the device's reading ("Berakhot 2a") wins over the name service's ("Berakhot 2"). The online
  library keeps the race. Test: `PlaceLookupRaceTests` (no request after a quick local answer, one after the grace,
  offline still answers).
- **Catalogue projection kept (build 7):** the resolver's projection of the whole catalogue (about 25 s per lookup
  on a clean iPhone) is kept for the active library, keyed by library, coordinator generation and catalogue load,
  shared by simultaneous lookups and dropped on a reload or switch (`ActionCatalogProjectionCache`). Test:
  `ActionCatalogProjectionCacheTests`.

### Library place lookup: the path to the place
- **What:** While a typed place ("שמות כ") is looked up, the row in the library search (iPhone list, iPad window)
  writes the path to it: the book's small cover, then תנ״ך, a line, תורה, a line, שמות, a line and an empty circle.
  Nothing is shown for the first 300 ms; after 5 s it says "still looking". The answer fills the line and the
  circle, and 0.14 s later the row fades into the finished one (0.22 s): full name, path, first words. No answer:
  "לא הצלחנו לבדוק עכשיו" with "ניסיון חוזר". The magnifier in the field circles as in the main search.
- **Why:** The owner chose this design on 2026-12-23 out of four (magnifier and shimmer, leafing book, path,
  shelf; demo search-cards-design/library-place-animation.html).
- **Rejected:** the other three designs. Reason not recorded.
- **Rules that hold it together:**
  - The book comes only from the loaded catalogue and only when it is certain: the longest title the text starts
    with, one book of that name, followed by an address. Otherwise a plain placeholder, never a guess. An answer
    in another book does not fill the path; the row fades to that book.
  - One row height in every state, at every text size, so the books below never move. For the same reason the iPad
    window does not offer its loose spelling matches until the lookup has ended.
  - When the path does not fit, the categories give way before the book's name: one that only repeats the start of
    the name, then the middle one ("…"), then the first. The name is cut only when it does not fit alone.
  - A new letter in the same book does not write the path again. Every value of the movement follows from the time
    since the path began, so a redraw cannot restart it.
  - The lookup itself, its limits and its automatic retries are unchanged; "try again" asks for the same text once more.
- **If undone:** The row jumps between heights and texts while a place is looked up.
- **Where:** `LibraryPlacePath.swift` (the decisions, as values), `LibraryPlaceRow.swift`, `SearchFieldLens.swift`
  (the magnifier, shared with the main search), `LibraryPassageLookupRow`, `LibraryCommandPaletteAdapter`,
  `CommandRole` in the CommandPalette package.
- **Commits:** 564e24f1, 63f2d4db, 3972d2ea.
- **Test:** `LibraryPlacePathTests`, `StatusRowTests` (CommandPalette package).

### Online search server faults in plain words
- **What:** A 5xx answer from Sefaria's search (after the client's one retry) is shown as "השרת לא הצליח לענות
  כרגע. אפשר לנסות שוב." with the search screen's Try Again button, not "HTTP 500".
- **Why:** Coordinator, 2026-12-22, after a 500 on the iPhone that the Mac did not see for the same words.
- **Where:** `LibraryBackendError.errorDescription`. **Test:** `SearchServerErrorMessageTests`.

### iPhone library search: loading, asking again, and "not found"
- **What:** While the catalogue is still loading (first install), the search screen says "הספרייה נטענת…" and
  does not look up places; when it has loaded, the same text is looked up again without new typing. When neither
  a book nor a place matches, "לא נמצא" is shown as the list's empty state, also for text without a space. The
  lookup row uses the app's background, not the bar material.
- **Why:** Coordinator, 2026-12-22: on a clean install the screen stayed empty or said "could not check" and never
  recovered; nonsense text showed an empty screen; the row drew a white strip over the beige list.
- **If undone:** A first search after install looks broken until the user types again.
- **Where:** `iOSLibraryView.swift`: `LibraryPassageLookupRow` (`libraryLoading`, `listIsEmpty`, `shown`).
- **Commit:** this entry's commit.
- **Test:** `LibraryPassageLookupRowTests`.

### A shelf book opens in the same update as the tap
- **What:** `iOSNavigationManager.openBook` presents a book that has a backend locator at once; other books keep
  the asynchronous path.
- **Why:** Through a `Task`, the new tab waited for a free main actor, seconds right after launch, and the tap
  looked lost.
- **If undone:** Covers seem not to respond after launch or under load.
- **Where:** `iOSNavigationManager.openBook(_:options:)`.
- **Commit:** 4ad857eea2.
- **Test:** `LibraryOpenRequestTests`.

### The assistant reads the open book by default
- **What:** A new chat connects with access to the open book. The switch in the connection form stays, and
  "End book access" stays in the chat. Turning either off is remembered on the device for later chats, until the
  switch is turned on again. The sentences that asked for or announced this sharing were removed.
- **Why:** Owner decision: access to the open book is on by default, with no consent screen or notice. Before
  this, access was off and also switched itself off whenever the model or account in the form changed.
- **Limits:** Only `OtzariaHanlinCurrentWorkReadScope`: reading and searching the one open book. No
  selections, notes, navigation, other books or changes. Approval of assistant tools is unchanged, and so is the
  external connection, which refuses to start with this permission. Use by Shortcuts still needs its own switch.
- **Details:** With no readable book, or with a text-only model, the chat connects without access. Otherwise the
  default would make those connections fail.
- **If undone:** Users must find and turn on the switch in every chat before the assistant can read the book.
- **Where:** `OtzariaHanlinBookAccess` in `OtzariaHanlinChatSession.swift`, `OtzariaHanlinConnectionView`,
  `OtzariaHanlinChatOwner.endCurrentWorkReadAccess`.
- **Commit:** on `codex/assistant-book-access-20261222`.
- **Test:** `OtzariaHanlinBookAccessTests`; `HanlinConsumerAcceptanceTests` starts from an explicit "off". Written
  without a build; not yet run.

### The assistant's window: Hebrew strings, system font in the connection form
- **What:** Every string in the assistant's window has Hebrew, including errors and empty states. The connection form
  and its toolbar use the system font. The service address and the key read left to right; while a field is empty, its
  placeholder stands on the interface's side.
- **Why:** Seen on the iPad in Hebrew: 37 strings had no entry in `Localizable.xcstrings`, so they appeared in English.
  The form was in the reader's serif font, because the chat sets that font for everything under it
  (`hanlinHostSurfaceStyle`) and the connection sheet inherits it. The rest of the app's settings use the system font.
- **Limits:** The chat's own text, its toolbar and the list of saved conversations keep the reader's font. The "Hanlin"
  title comes from the SDK and stays. The new strings have English and Hebrew only.
- **If undone:** English words return to the Hebrew form, and the form is again in the reader's font.
- **Where:** `OtzariaHanlinChatView` (`.environment(\.font, nil)` on the connection sheet, `OtzariaHanlinLatinField`),
  `Source/Localizable.xcstrings`.
- **Commit:** on `codex/assistant-book-access-20261222`.
- **Check:** `python3 Scripts/check-assistant-hebrew.py` lists every string in `HanlinHostAdapter` without Hebrew and
  fails if there is one. No workflow runs it. The direction rule is in `OtzariaHanlinBookAccessTests` (not yet run).
  The font has no test; it needs a look on a device.

### The assistant reads the open book in every library
- **What:** Access to the open book works for Otzaria and for both Sefaria libraries. It uses the app's own read path:
  the active library's text, table of contents and search. When the open book can't be read, the form shows
  "The assistant can't read this book." instead of a switch.
- **Why:** Owner decision: the assistant can read the open book, whichever library it is from. The limit to Otzaria
  was technical, not a decision or a licence condition. The code said "Embedded search cannot scope by work", and
  since then the embedded engine learned to search one chosen book.
- **Limits:** The same as in Otzaria: read-only, the one open book, at most 20 actions and 32 KiB for each result.
  The embedded search accepts one book at a time, and a hit from another book is refused.
- **Details:** Sefaria can answer a request for a passage with the page that holds it; that page counts as the open
  book. If the library offers no reading tool when the chat connects, the chat says that it could not connect with
  the book. The Inspector's extra reading tools stay Otzaria-only; Sefaria uses the ordinary ones. Searching a
  Sefaria book needs a network connection in the older online library.
- **If undone:** With a Sefaria book open, the assistant can't read it.
- **Where:** `OtzariaHanlinCurrentWorkReadScope`, `hanlinCurrentWorkReadOffer`, `hanlinCurrentWorkReadSource`,
  `ActionSearchSemantics`, `EmbeddedActionRPC.search`.
- **Commit:** on `codex/assistant-book-access-20261222`.
- **Test:** `OtzariaHanlinBookAccessTests` (not yet run) and `BackendSemanticsTests`. No live check with a Sefaria
  book yet.

### A failed connection with book access keeps the chat
- **What:** When connecting with access to the open book fails after the chat reopened, the same conversation opens
  again without that access. It says so and offers "Retry" and "Continue without book access". If the book or window
  changed meanwhile, a message is shown after the chat closes.
- **Why:** The chat used to close without a word. With book access on by default, that became the usual path.
- **Details:** The failed connection's permission still ends, and a retry asks for a new one, so a permission is
  never reused with another address or key. Continuing without the book covers that chat only and does not store "off".
- **If undone:** A failed setup makes the chat vanish with no message and no way to continue.
- **Where:** `OtzariaHanlinSetupRecovery` and `recoverSetup` in `OtzariaHanlinChatSession.swift`,
  `OtzariaHanlinChatOwner.reopenAfterFailedSetup`, `OtzariaHanlinSetupRecoveryView`.
- **Commit:** on `codex/assistant-book-access-20261222`.
- **Test:** `OtzariaHanlinSetupRecoveryTests` covers the choices and what each does. The reopening itself has no
  automatic test. Written without a build; not yet run.

### Connecting with book access records the connection before asking the host
- **What:** After the chat reopens, its owner is checked, the connection is recorded, and only then is the host asked.
- **Why:** The host refuses a chat with book access until its connection is recorded. It was asked one line too early,
  so every connection with book access failed. Found with a debugger on 2026-12-24.
- **If undone:** Connecting always ends in "could not connect with access to the open book".
- **Where:** `OtzariaHanlinConnectionActivation`, used by `configure(_:)` in `OtzariaHanlinChatSession.swift`.
- **Commit:** this entry's commit.
- **Test:** `OtzariaHanlinSetupRecoveryTests.testTheHostIsAskedOnlyAfterTheConnectionIsRecorded`.

## Libraries and data

### Contents structures come only from the active library (no cross-library lookup)
- **What:** The contents screen asks the coordinator, which serves only the active library. A work of the other
  Sefaria library is not mapped to the active one for its contents, and `navigationItems(for:)` gets no extra guard.
- **Why:** Checked 2026-12-22 (StructurePickerTraceTests): with the online library active the coordinator passes
  every structure on (Chapters and Parasha for Exodus). A book of the other library cannot reach the reader:
  Recently Opened, history and favourites keep only the active library's entries (`History+Database`), and its text
  would fail first (`BackendCoordinator.section(at:)` refuses a locator of another library). A mapping would have
  no reachable case and would weaken the rule that only the active library serves reads.
- **If undone:** Adding a mapping or routing by the work's library lets a non-active library serve reads.
- **Where:** `BackendCoordinator.navigationStructures(for:)`, `tableOfContents(for:)`.
- **Commit:** this entry's commit.
- **Test:** `StructurePickerTraceTests` (coordinator with the online library active; fake provider refuses another
  library); `TOCStructurePickerLayoutTests` (the picker is shown and not under the bar).
- **Picker placement:** the Chapters/Parasha picker is the first row of the contents list. As a safe-area inset of
  the list it was drawn under the iPad sidebar's search field (seen on app 4, 2026-12-22: in the hierarchy at
  y 181–212, behind "Search Contents"), which is why Exodus seemed to have no Parasha structure.
- **Picker placement, third version (2026-12-23, replaces the previous line):** the picker is fixed above the
  scrolling rows. In the iPad sidebar `ReaderSidebarPager` draws it as an inset around the paged view, outside the
  pages; elsewhere (the contents sheet with its own search field) it is an inset of the list. Tried and rejected:
  - *Inset inside the sidebar's contents page* (app 4): content of a page can be laid out higher than the page
    itself and is then cut by the page's edge. Seen in app 4 (picker about 39 pt too high) and in a small model of
    the sidebar (the list 12.5 pt above its page).
  - *First row of the list* (app 6): the list opens at the current chapter, so with Exodus 20 the picker was
    scrolled off screen.
  - Test: `TOCStructurePickerLayoutTests` (list scrolled to a chapter far down, in the sheet and in the paged
    sidebar; not under the bar, not cut by an ancestor, not covered).


### Sefaria runtime follows a replaced session
- **What:** `waitForReady` throws `SESSION_REPLACED` as soon as the bridge epoch moves past the awaited one.
  Bootstrap then follows the newest epoch within the same deadline. Two counters in the app defaults record
  how often the runtime became ready and how often it followed a replacement.
- **Why:** Epochs only grow. When the React Native host attached or replaced its transport after the epoch was
  read (more likely under load), the library failed after 25 s with READY_TIMEOUT although the runtime was
  ready. Before the change, 3 of 4 cold launches under load failed.
- **If undone:** Intermittent READY_TIMEOUT at cold launch.
- **Where:** `SefariaJSRPCBridge.waitForReady`, `SefariaRuntimeManager` bootstrap, `SefariaRuntimeStartupCount`.
- **Commit:** 2f69164899.
- **Test:** `SefariaSessionEpochGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift`: a wait on a replaced session ends at once with
  SESSION_REPLACED, read-only against the live runtime the test host always has. **No working guard** for
  "a runtime that never becomes ready still ends in READY_TIMEOUT": the bridge is one shared instance with a
  private initializer, and the test host always has a ready runtime attached, so that test skips there (first
  unit-test run: skipped). Nor for the bootstrap loop that follows the newest session: it is inline in
  `SefariaRuntimeManager` and drives the real host. Both would need production code restructured.

### No reading log in release builds
- **What:**
  - Release builds neither write nor build the reader trace or timing log; messages are autoclosures behind
    `#if DEBUG`.
  - Debug builds keep them in Caches, capped.
  - The index log is written in all builds but sits in Caches, is capped, and keeps file names without folders.
  - On first launch the two old logs in Documents/OtzariaLogs are removed, and the folder too if it is empty.
  - The Sefaria bridge does not log whole events in release builds.
  - References, queries and tag names in logs are private.
- **Why:** The reader log recorded every tap with book, line and reference. It had no size limit and sat in
  Documents, which the Files app shows.
- **If undone:** Reading history is exposed in Files and grows without limit.
- **Where:**
  - `OtzariaFileLogger.log`, `OtzariaLogFile`, `OtzariaLegacyLogCleanup` (called from `MaayanotApp`, which is
    upstream-owned).
  - `OtzariaPerformanceTelemetry`, `OtzariaIndexFileLogger`, `SefariaJSRPCBridge`.
- **Commits:** 86fb089f66 (the change is complete only with 405fbb2ad1).
- **Test:** `ReadingLogGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift`: the cleanup removes only the two old logs, removes the
  folder only when empty, and runs once; logs sit in Caches and stay under their limit.
  `testReleaseBuildWritesNoReaderTrace` calls the trace and checks that no message is built and no file or line
  appears. It applies only when the app is compiled without DEBUG (`OtzariaFileLogger.isEnabled`, added for
  this); in a DEBUG build it skips with a message. The integrated test build is Release with testability on.
  The timing log goes through the same trace, so it is covered too.

### Book names resolved when shown; stored data not rewritten
- **What:** A shown name comes from the loaded catalogue, by backend and work key, before the stored title.
  Nothing stored is rewritten.
- **Why:** A stored title keeps the language of the run that saved it, so history, recent books and notes on
  older Sefaria books showed "Exodus" in Hebrew or "שמות" in English.
- **If undone:** Mixed-language names. Rewriting stored titles instead would change user data.
- **Where:** `LibraryCatalogStore.currentTitle(forWorkKey:backend:)`, `Annotation+LibraryResolution`,
  `MaayanotBackendAdapter`.
- **Commits:** 97fe5575c7 (also 879e0877bb).
- **Test:** `CatalogueTitleGuardTests` in `Maktabah-iOSNativeTests/ForkDecisionGuardTests.swift`, on `LibraryCatalogStore.currentTitleIndex`, which was
  moved out of `currentTitle` (same behaviour). It guards the name index, not the order of lookups in
  `Annotation.resolvedBookTitle` and `MaayanotBackendAdapter`, which use shared singletons.
- **Known gap:** Old Sefaria notes whose book is not in the catalogue can still show the stored English title.

### Rashi first among the commentators
- **What:** `LibraryStudyCommentator.known` lists Rashi first. The order of that list is the order on the page.
- **Why:** The commit says "Commentators follow the study order". The reason for Rashi's place: reason not
  recorded.
- **Where:** `Source/LibraryBackend/StudyLayout/LibraryStudyCommentators.swift`.
- **Commit:** 879e0877bb.
- **Test:** no test.

## Our own name (2026-12-25)

### No donation request, and Maayanot instead of Maktabah
- **What:** The iOS app has no donation card, sheet or prompt, and does not contain the link to the original developer's
  donation page. App Intent and Shortcuts texts say Maayanot / מעיינות. Exported notes are `maayanot_annotations.json`.
  Links are `maayanot://`, the icon file is `IconMaayanot`, requests to servers name Maayanot, and the original
  developer's catalogue, update and converter addresses are compiled only for macOS. Internal types, functions and files
  are named `Maayanot…` instead of `Maktabah…`.
- **Why:** Owner request before the App Store release: the app must not look like a copy of the original, which is on the
  App Store itself. The donation sheet asked our users to "Support Maktabah" after 100, 300, 600 and 1,000 openings.
- **Old links:** `maktabah://` is no longer registered with iOS, because the original app registers it too. Links saved in
  Hanlin conversations and in widgets still open: `NativeRouteURL.currentScheme` and `WidgetDeepLink` read the old scheme.
- **Kept on purpose:** the licence and source credit in `ThirdPartyNotices` and file headers. App Intent and entity type
  names, saved identifiers (`maktabah.work.v1.` and the like), `originatingApp` and the storage folders: changing those
  disconnects saved shortcuts, notes and downloads and needs a migration.
- **Product names:** the iOS app is built as `Maayanot.app` with the module `Maayanot`, and its extensions are
  `MaayanotShare`, `MaayanotAction`, `MaayanotSystemIntents` and `MaayanotSpotlightPreview`. Bundle ids, entitlements and
  App Groups did not change. The project file, the `Maktabah-iOS` target and scheme, and the macOS app keep their names;
  none of them is in the iOS app. Scripts that sign or check a build must look for the new product names.
- **Navon's SDK:** HanlinSDK is pinned to a commit that says Maayanot and uses `maayanot://` for "Open in Maayanot". With the
  older commit the button says the app is not installed. Our app does not route `maayanot://study` links to a passage yet.
- **If undone:** another product's donation sheet and link scheme return, and Shortcuts shows the original's name.
- **Where:** `iOSMainView`, `iOSHistoryView`, `HistoryFavoriteSections`, `DonationManager.donationURL`, the iOS target's
  sources and resources, `ChavrusaUIRoutingHost`, `Localizable.xcstrings`, `AppConfig`, `APP_URL_SCHEME`. An upstream merge
  can bring the donation parts back, and its files use the old type names.
- **Test:** `NativeRouteURLTests.testLinksWithTheOldSchemeStillOpenButAreNeverPublished`; `NativeRoutingAcceptanceTests`
  (UI) reads one of the texts; no test for the donation removal.

## Build

### TorahInspectorKit is pinned in five places that move together
- **What:** The same revision (now e856a2c) is named in five places:
  1. `Package.swift` (`inspectorDependency`)
  2. `Maktabah.xcodeproj/project.pbxproj`
  3. `Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`
  4. the `Vendor/HanlinSDK` submodule commit
  5. the `Vendor/NotebookEditorSDK` submodule commit

  Each submodule commit pins the kit itself.
- **Why:** The app and both SDKs must resolve one kit revision.
- **If undone:** Moving one place alone leaves two different revisions of the kit in one package graph.
- **Commits:** c51e23d16c (before it: 219ca2c48d, a4d6a7ea86, 53cb222175).
- **Check:** `python3 Scripts/check-torah-inspector-kit-pins.py` (add `--fetch` when the submodules are not
  checked out). It exits 1 when a pin differs. It also notes, without failing, the SDKs' own stand-alone
  `Package.resolved` files and the unused `Scripts/CI/prepare-swift-packages.py`, which name older revisions.
  No workflow runs it. Proposal, left to the owner: a step `python3 Scripts/check-torah-inspector-kit-pins.py
  --fetch` in the fork-owned `sqc-source-hygiene-guard.yml`. It needs the runner to have read access to the
  HanlinSDK and NotebookEditorSDK repositories, which is the owner's decision.

### DEBUG_INFORMATION_FORMAT=dwarf in local builds
- **What:** Local builds on the build Mac pass `DEBUG_INFORMATION_FORMAT=dwarf` on the xcodebuild command line.
  The project file is unchanged.
- **Why:** The Crashlytics build phase runs `upload-symbols` on every dSYM. On the build Mac those uploads kept
  running for more than a day. With dwarf there is no dSYM and nothing to upload.
- **Where:** Build commands only; not in the repository.
- **Commit:** none.
- **Test:** none.

### The assistant is called נבון / Navon, from one place
- **What:** The name is the value of `name.hanlin` in `Source/ChavrusaText/Naming/Names.xcstrings`. Sentences
  insert it through `MaayanotName.hanlin`. The SDK's own screens get it, with the app's name, from
  `MaayanotHanlinNames.giveToSDK()` at launch (`HanlinHostNames` in the SDK).
- **Why:** The owner saw the old name in the reader's menu and the panel's header, and asked for one variable so
  that the name can change again.
- **To rename:** change the two values of `name.hanlin`. Nothing else holds the name.
- **Still Hanlin on purpose:** type, file and storage names; the licence notice; Hanlin MiniApps and Hanlin AI
  where they name those separate apps (`name.addOnsApp` for the first); model provider names in the SDK.
- **If undone:** the old name returns to the SDK's screens, or a rename misses some sentences.
- **Test:** `AssistantNameGuardTests`; in the SDK, `HanlinHostNamesTests`.

### Icons come from one list, `MaayanotIcon`
- **What:** `Source/ChavrusaText/Naming/MaayanotIcon.swift` holds one line per meaning. Our own screens name the
  meaning (`Label("…", icon: .library)`). A line points to an Apple symbol or to a symbol set of our own.
- **Why:** The owner saw that each screen chose its own symbols, and wants to change one in a single place.
- **Kept apart on purpose:** the list starts with the symbols that were on the screens, so one meaning may still
  have two lines (for example `copyWithSource` and `copyWithSourceInPanel`). Joining them is the owner's choice.
- **Not in the list:** files of the original Maktabah, the person's own profile icon, and App Shortcuts, which
  accept only a literal.
- **If undone:** symbols are again chosen screen by screen.
- **Check:** `MaayanotIconTests` (every line is a real symbol) and `Scripts/check-icon-literals.py` (no new names).

### Icons stay Apple's symbols; three drawn styles were rejected
- **Tried:** three icon styles of our own (line, tone, scribe), on branch `codex/icon-styles-20261223`.
- **Decision:** today's family of Apple symbols stays. In the review by the owner's household it was the preferred
  one, and it is also clearer at small size. Do not merge that branch.
- **Doubles joined:** contents, filter, more, passage and copy with source have one line each in `MaayanotIcon`.
  Where the original Maktabah shows the same meaning on iOS its symbol is used. "Copy with source" is
  `doc.on.clipboard`, as the original's "Copy with reference", so it differs from a passage (`text.quote`).
- **Test:** `MaayanotIconTests`.

### Every menu row has an icon
- **What:** rows of menus, settings and option forms carry an icon; the same option has the same icon on every screen.
  A row that can be chosen in a menu is a `Toggle` or a `Picker`, so its tick does not take the icon's place.
- **Why:** the owner asked for icons in all menus, end to end (2026-12-27).
- **Words on purpose:** alerts, Cancel, Done, Save and Close in bars, segmented choices, and rows that are data.
- **If undone:** menus are again half words, half icons.
- **Check:** `MaayanotIconTests`, `Scripts/check-icon-literals.py`.

### The note sheet's editor has no code tool
- **What:** `.code` is left out of the commands given to the Notebook editor when it belongs to the note sheet.
- **Why:** The owner asked for as few technical things as possible in notes.
- **Kept:** a note that already contains code opens, shows and saves unchanged.
- **Test:** `NotebookExpandedNoteTests.testANoteWithCodeOpensAndSavesUnchangedWithoutACodeTool`.

### A pinch leaves only a book opened from a search result (2026-12-23)
- **What:** On iPad, pinching in shrinks the open book back onto its result and leaves the reader, exactly as the
  Back button does: the reader tab stays open. It follows the fingers, and spreading them again returns the page.
  A book from the library, History, a link or another reading tab does not answer a pinch. This replaces "no pinch
  to close the book" under "The iPad reader is never pushed".
- **Why:** The owner's decision: the reader is for study and must not close by accident.
- **Rejected:** A gesture set on the stage in SwiftUI (`UIGestureRecognizerRepresentable`): its recognizer never
  reached the window, and the pinch did nothing. The recognizer therefore stands on the window.
- **iPhone:** unchanged, and without a pinch: "No zoom on iPhone" still holds, so there is no system zoom there.
  UIKit offers one switch for all of a zoom's closing gestures (`interactiveDismissShouldBegin`), told where and how
  fast but not which gesture it is, and SwiftUI's `.zoom` offers none (iOS 27.2 SDK).
- **Where:** `MaayanotReaderPinch`, `MaayanotReaderPinchGesture`, `MaayanotReaderStage` in
  `MaayanotLibraryHomeView.swift`; `iPadLayout.pinchBack`.
- **Test:** `ReaderStageTests`, and `ReaderPinchBackAcceptanceTests` with two real fingers (iPad simulator, needs
  `READER_PINCH_QUERY`).

### Four long-press actions on a passage
- **What:** Selecting words offers "Copy with Source", "Search the Whole Library" and "Ask Navon", on the book page
  and in the study layouts. In Otzaria, the "(א)" inside the text opens the verse menu that Sefaria's verses have.
- **Why:** The owner approved these four on 2026-12-24. They existed only in some layouts or only for Sefaria.
- **Why the number in the text:** Otzaria's text already carries its numbers; a second one beside it would repeat them.
- **Why the search text is cleaned:** vowels, cantillation, verse numbers and punctuation make an exact search miss
  its own source. More than 12 words is a passage, so search is not offered.
- **Why the source follows the selection:** the reader's citation names the place the page opened at, so words
  copied from verse 2 were credited to verse 1. The chosen lines' own references are used instead.
- **Why the quotation waits for the chat window:** the chat refuses edits until it is on screen, so a quotation
  written while it opened was dropped and only an empty chat appeared (`draftAfterMount`).
- **If undone:** the actions disappear, or a search from vocalized text finds nothing.
- **Test:** `ReaderPassageTextTests`, `StudyVerseNumberMenuTests`.

### The iPad book opens with a motion that ends, not a spring (2026-12-24)
- **What:** The page grows out of its card with a 0.4 s ease-out, and its paper is drawn to the window's edges by the
  stage itself. The bottom bar's buttons come when the page lands.
- **Why:** In build 13 a strip of the library stayed beside the page. Frame by frame there were two causes: the
  spring's tail (15 pt and less, for about 0.3 s), and about 25 pt above the bottom edge that the page covered only
  once it stood exactly in place.
- **Rejected:** Showing the buttons at the spring's "logically complete": the strip was then still in sight.
- **Where:** `MaayanotReaderStage` (`move`, `paper`) in `MaayanotLibraryHomeView.swift`.
- **Test:** `ReaderStageTests.testThePageCountsAsLandedOnlyWhileItStandsStill`, `testThePagesPaperReachesTheWindowsEdges`.

### On the iPhone "Clear Search Highlights" is in the reader's "…" menu (2026-12-24)
- **What:** The first row of "More Reader Actions", only while search marks are shown. The iPad keeps the button.
- **Why:** The book's name must always show on the iPhone. As a fifth button in the top bar it left the name no
  room, and the system dropped the name and the place. The original Maktabah has no such action in its reader.
- **Also:** With four buttons the system still dropped a name, or a place under it, that was wider than what is left
  (57 pt on a 402 pt iPhone). The title is now limited to that room (`phoneTitleRoom`), so it is shortened instead.
- **Rejected:** a flexible frame, a smaller font: the bar asks for the title's own width and ignores both. A fixed
  small width also shortened the name in landscape, where there is room.
- **Where:** `iOSReaderView.moreActionsMenu`, `clearSearchHighlightButton`; `iOSReaderWorkspaceView.phoneTitleRoom`.
- **Test:** `ReaderBottomBarTests.testTheBooksNameStaysBesideTheSearchMarks`.

### One colour for each searched word in the reader (2026-12-24)
- **What:** Every find of a word has the same mark: the first typed word yellow, as on the search cards, the second
  pink, and so on. Another form of the word ("תפיליו" for "תפילין") has the colour of the word it is closest to.
- **Differs from the original:** upstream `highlightSearchText` gives each find the next of five colours, so one word
  comes out in five. Its reason is not recorded.
- **Why:** Owner request: the colours should tell which word was found.
- **If undone:** the colours carry no meaning again.
- **Where:** `SearchMarkColorOrder` (`String+OtzariaText.swift`), used by `highlightSearchText` (`TextStorage.swift`).
- **Test:** `SearchMarkColorTests`.

### The iPad sidebar's list fades out above Settings, and nothing is painted there (2026-12-24)
- **What:** The sidebar's list is masked above the pinned Settings row, and its bottom scroll edge effect is off.
- **Why:** The lighter block with a line that the system draws behind `tabViewSidebarBottomBar` is that effect
  (UIKit ties the bar to the list with a scroll edge container). `UIScrollView.bottomEdgeEffect` is its public switch.
- **Rejected:** a cover in the app's paper over the block (3795021b). The sidebar has a surface of its own, so the
  cover was seen as a darker block (build 14: 237,217,184 on 239,222,192). A matched colour would fit one theme only.
- **If undone:** the lighter block, its line and the blurred rows behind Settings return.
- **Where:** `MaayanotSidebarListFade` in `MaayanotSidebarAdaptableTabs.swift`.
- **Test:** `LibraryListBarTests.testTheSidebarsListFadesOutAboveSettings`. Not yet seen on screen.

### The last row of a search card is one pixel high when folded (2026-12-24, adds to "Search cards open in rows")
- **What:** The row below the last place of each card is not without height while folded, but 0.01 pt, which the List
  draws as one pixel. Its background is clear until it opens, so the rounded corners above it stay as they were.
- **Why:** UIKit does not measure a row without height again when it is the last of its section, unless that is the
  list's last section. The lines after the found one, the buttons and the edition came only after a scroll (build 14).
  Measured in a stand-alone Mac Catalyst list with the same rows: from 0 pt the row stayed at 0 after the toggle,
  from 0.01 pt it grew over the whole spring.
- **If undone:** a book with one found place, and the last place of every other book, open only down to the found line.
- **Where:** `placeRows` in `SearchResultsListView.swift`, `SearchCardGrowth.lastRowHeight`.
- **Test:** `SearchCardGrowthTests.testTheLastPlaceOfACardOpensWholeWithoutAScroll`. Not yet seen on screen.

### One choice of the found place for the folded card, the open card and the reader (2026-12-24)
- **What:** `SearchFoundSpot` chooses the marks that hold the most of the searched words closest together. A result
  carries the words around its find (`foundPassage`); the open card and the reader look for them in the book's text and,
  when the wording differs, take the best find of the whole paragraph. The reader first lands on the paragraph as
  before and, in the same pass, moves to the found words only when they are not in view.
- **Why:** each of the three took the first mark of its own text. In a paragraph of many screens ("מצוות תפילין" in Or
  Sameach, Talmud Torah 1:2) the open card showed a passage with one of the words, and the book opened with none in view.
- **Rejected:** always starting the folded card at the best find: a short result would lose its first words although
  all of it fits. It moves there only when the best find would not be shown.
- **Not covered:** the study layouts scroll by whole verses (`LibraryStudySourcePane`) and still land on the paragraph's
  start. A restored tab keeps its own scroll place.
- **If undone:** the card and the book lead to different places in long paragraphs.
- **Where:** `MaayanotSearchSnippetFormatter.swift`; `SearchPreviewSegment.around`; `iOSIbarotTextView.foundWords`.
- **Test:** `SearchFoundLineSplitTests` (long paragraph, equal finds). The reader's scroll itself has no test and is
  not yet seen on screen.

### The iPhone's lists end under the search field with the system's hard edge (2026-12-24)
- **What:** Library, notes and history on the iPhone use the hard top scroll edge. The iPad keeps the automatic one.
- **Why:** The automatic edge is hard on the iPad and soft on the iPhone. The soft one only blurs, so rows stayed
  readable behind the title and the search field.
- **Rejected:** painting a cover in the app's paper; a cover above the iPad's Settings showed as a block (see above).
- **If undone:** rows show through the title and the field again.
- **Where:** `iOSLibraryViewController`, `iOSAnnotationViewController`, `iOSHistoryView`.
- **Test:** `LibraryListBarTests.testTheListsEndUnderTheIPhonesSearchField`. Not yet seen on screen.

### UIKit hides the tab bar for the first frame of a restored book (2026-12-24)
- **What:** A marker in the iPhone's library tab hides the bar as the tab enters the window. SwiftUI decides after that.
- **Why:** SwiftUI applies `toolbarVisibility` only after the TabView's first frame, and that frame stays while the
  reader loads. Measured in a Mac Catalyst model of the same structure.
- **Rejected:** asking SwiftUI earlier or from every tab (24fae412, 44d88f7e): right from the second frame on only.
- **If undone:** the tab bar flashes at every launch with a book open.
- **Where:** `FirstFrameTabBarHider` in `iPhoneLayout.swift`.
- **Test:** `ReaderStageTests.testTheFirstFrameOfALaunchHasTheRightBar`. Not yet seen on screen.

### A Sefaria "Section" inside a chapter is a "סעיף" (2026-12-24)
- **What:** Under a level named Chapter, Perek or Siman, "Section" is "סעיף". Elsewhere it stays "חלק". A Hebrew name
  from the source (`heSectionNames`) still wins.
- **Why:** In Hebrew books "חלק" is a part or a volume. Owner request, on Peninei Halakhah.
- **If undone:** the passages of a chapter read "חלק א׳", "חלק ב׳".
- **Where:** `SefariaNavigationParser.hebrewSectionNames(of:)`.
- **Test:** `ContentsLanguageTests`.

### On the iPhone the search inside a book is in the reader's "…" menu (2026-12-24)
- **What:** The first row of "More Reader Actions", above "Clear Search Highlights". The iPad keeps the button.
- **Why:** Owner's decision. With four buttons in the top bar even "בראשית" was cut ("ברא...").
- **Differs from the original:** upstream has the search button in the bar on every device.
- **Cost:** one more tap to search inside a book.
- **If undone:** `phoneTitleRoom` must go back to `- 345`, or the system drops a long name altogether.
- **Where:** `iOSReaderView.moreActionsMenu`; `iOSReaderWorkspaceView.phoneTitleRoom`.
- **Test:** `ReaderBottomBarTests.testTheBooksNameStaysBesideTheSearchMarks`. Not yet seen on screen.

### The iPhone's list bars have the page's own colour (2026-12-24, replaces "the system's hard edge")
- **What:** Library, notes and history give the navigation bar the page's colour through `toolbarBackground`, as the
  contents always did. The pinned headings of history have the same colour behind them on the iPhone.
- **Why:** The system offers two edges and neither fits. The hard one is a lighter band with a line, also at rest
  (build 15: 249,225,183 on 237,217,184), and still lets blurred rows through. The soft one leaves rows readable.
- **Differs from the original:** upstream uses the system's automatic edge.
- **Not a cover:** it is the bar's own background, on a page that has one plain colour. The iPad's sidebar has a surface
  of its own, so it keeps its mask.
- **If undone:** the band and its line return, and card names show through the heading "היסטוריה".
- **Where:** `pageColouredBar` in `iPhoneLayout.swift`; `PinnedHeadingBackground` in `HistoryFavoriteSections.swift`.
- **Test:** `LibraryListBarTests.testTheIPhonesBarIsOneSurfaceWithThePage`. Not yet compiled or seen on screen.

### A missing book takes its own tab, not the library (2026-12-24)
- **What:** A switch of library or study group goes through when a saved book does not resolve. A book that is truly
  absent leaves a tab with a plain notice. Any other unresolved book opens as it was saved, as at launch. Both kinds are
  saved again word for word until their text is on screen, so the place is there when the book returns.
- **"Truly absent"** needs an index known to be whole (`LibraryCatalogSnapshot.isComplete`; for Otzaria, a database
  that answers). Loading, offline, an empty list, a downloaded copy, or the same book under another number: not absent.
- **Why:** One removed book refused the whole library, at every try. The reason for the old refusal is not recorded.
- **Rejected:** dropping the tab (loses the learner's place); treating every unresolved book as missing (offline the index
  lists only the downloaded books); saving the empty page's own state (it writes the top of the page as the place).
- **Still refused:** a session that mixes two libraries, an unreadable session, and the assistant's own choice of a
  group whose selected book is missing, because that command must end on a page with text.
- **If undone:** one removed book locks its library again.
- **Where:** `SavedBookStanding` in `BackendCoordinator.swift`; `resolveSavedBook` and `UnopenedSavedTab` in
  `TargetBackendBookResolver.swift`; `ReaderLoadingOverlay`.
- **Test:** `MissingBookSwitchTests`. The notice is not yet seen on screen.
- **Added 2026-12-26:** at launch the server's own answer ("HTTP 404") showed for seconds before the notice. A saved tab that
  fails to load now goes on showing the loading state until the library was asked about the book; having no connection is
  said at once. Test: `ReaderLoadingStateTests`.

### Navon's window has no close button, and closing it from inside works
- **What:** In the SDK's window the chat has no "Close" of its own, and since 2026-12-24 the window has no X
  either: it closes by pulling it down. The chat in the study panel keeps its button, because it cannot be pulled.
- **Why:** Owner request (2026-12-24): too many buttons. "Close" also did nothing: the window waited for the session
  to be released, and the session is released only once the window is gone. The same wait held every step that
  closes the chat first: another conversation, a source in the book, connecting with book access.
- **Side:** The window opens on the side of its button. That is fixed in HanlinSDK (its own `FORK_DECISIONS.md`).
- **If undone:** a dead close button, and those steps stay stuck on a chat that no longer works.
- **Where:** `MaayanotHanlinPresentationOverlay`, `OtzariaHanlinChatView.showsClose`.
- **Test:** `HanlinConsumerAcceptanceTests` closes by pulling the window down and reopens.

### What is ready is shown before what is slow (2026-12-24)
- **What:** A Sefaria book opens on the first section its own index record names; the contents (`/api/shape`, up to
  12.9 s measured) load beside it, are tried once for 20 s, and the last good copy is kept and shown first. A silent
  service is asked twice, not three times. The tab on screen loads before the hidden ones. The shelves no longer wait
  for the check of the downloaded books, a source switch no longer reloads the library it leaves, and one library that
  fails keeps the others' snippets. Downloaded books are installed without update dates when those cannot be read.
- **Why:** The text was ready within a second and stood behind the contents list, or behind a spinner of 91 s.
- **Rejected:** asking for the whole book instead of its first section: up to 2.7 MB, 400 for complex books, 504 for some.
- **Cost:** contents fetched without their shape are shown but not kept; books installed without dates are offered again
  at the next update check.
- **If undone:** opening a book, launching with several tabs and switching sources wait for the slowest answer again.
- **Where:** `SefariaRemoteStore.firstReadingUnit`/`workContents`, `SefariaHTTPClient.send`,
  `ReaderSessionRestoreCoordinator.loadOrder`, `LibraryViewModel.load`, `MaayanotTorahInspectorSession.answers`,
  `SefariaUpdateManager.snapshotIfAvailable`.
- **Test:** `SefariaTextBeforeContentsTests` (`Tests/HQ/sefaria-exact`), `LoadingWaitsTests`. Not yet seen on screen.

### Offline packages, downloads, word search and the share window do not wait for one slow part (2026-12-24)
- **What:** Only a package that the online list names can be removed, and "Apply" waits for that list. "Still preparing"
  ends after 10 minutes. Single books are checked for updates without the package list. A search by several words keeps
  what it found when a later part fails, and stops collecting after 6 s once something was found. An attachment gets 5 s
  in the share window. On a source switch the tab on screen loads first.
- **Why:** What is downloaded is known before the list, so comparing it with an empty list removed every package. The
  others were waits without an end, or one failure that hid what was ready.
- **Cost:** a page of a word search may be shorter; the next page goes on from there.
- **If undone:** "Apply" before the list arrives deletes all downloaded packages.
- **Where:** `OfflineLibraryManagementViewModel.removals`, `SefariaBundleDownloadService`, `SefariaUpdateManager`,
  `SefariaRemoteStore.searchOr`/`searchContains`, `MaayanotExtensionInputLoader`, `iOSNavigationManager.publishTransition`.
- **Test:** `LoadingWaitsTests`, `SefariaTextBeforeContentsTests`, `Tests/HQ/share-input`.

### Notes can pass to Maayanot on Linux through the iTorah account, and a book is found by its title (2026-12-24)
- **What:** Every exported or synced note also carries `bookTitle`. On arrival the book is looked up by title, and the
  note is placed only where its quoted text is; otherwise it waits (`NotesSyncState.missing`) and is tried again when the
  library changes. A note whose book this device cannot name is not sent.
- **Owner correction, 2026-12-27** Notes can use both channels together. SQLite queues a change for each enabled
  destination independently and retains deletion times after delivery. Saved results and history stay in iCloud.
  Existing account users get their old pending work in both queues, the missed iCloud deletions and notes, and a full fetch.
- **Why** Book numbers change between library versions. iTorah resolves a title and may correct the place at equal time.
  While both are on, iCloud must be later. Keep the local place for unchanged plain quotes and verify an iCloud
  quote in this library before sending a title. Moving only the place never starts a round trip.
- **Reader quotes** Study segments count ranges in a single line. Reader ranges span newline-joined plain lines.
  Without section boundaries, verify the quote within at most 64 lines starting at that book's content ID.
  Only a verified book number may become an iTorah title. Tags use the repository's trimming and case comparison.
- **Deletions** With iCloud alone, protect the unsent delete but allow a same-time reviewed restore after delivery.
  The deletion covers the version the deleter saw, through its last millisecond. A later unseen pending edit can
  survive an actual deletion of the older cloud version. When both run, a stale cloud copy may need another
  version-checked delete. The account's timestamped deletions and its incoming save fence stay independent.
- **Rich notes** A current account deletion removes the row, preserving the ledger body. Older cloud envelopes
  do not start new reviews. Same-text account changes can rebind colour, type and tags after a source check.
  A known limit remains. A change to the text or quoted context of a rich note through iTorah is ignored.
- **Retries** Isolate refused or stale records. Stop the run for fetch, account, ownership or network failures
  and uncertain writes. Splitting an offline batch into one request per note overloads the device.
- **Rejected** The 2026-12-24 pilot used one channel at a time because deletions came back through the other.
  Sharing a queue still lets an acknowledgement erase the other channel's work. Guessing an ambiguous place remains unsafe.
- **Turning it off** Cancel and await the old account run before signing out. Keep iCloud running with its own queue
  and token. Switching iCloud leaves the account cursor intact. A new account starts with all current notes.
- **State:** offered in the settings since 2026-12-25, when the owner approved opening the service. Off until the learner turns it on.
- **Differs from the original:** one more row under the iCloud one in the settings, shown only when there is a service.
- **If undone** A wrong book number can become a wrong title for every device, a stale save can resurrect a note,
  and a plain account edit can separate a rich preview from its original body.
- **Where:** `Source/ChavrusaText/NotesSync`, `AnnotationJsonSerializer`, `AppConfig.syncsNotesWithICloud`.
- **Tests** `Tests/HQ/notes-sync` exercises both channels over the actual SQLite repository and exchange ledger.
  See also `Tests/HQ/annotation-cloud-envelope` and `NotesSyncStoreTests`. The earlier simulator observation covered only Sefaria.

### Whoever listens to `AnnotationStore.events` does it with a `@Sendable` closure (2026-12-25)
- **What:** The listeners in the notes sync, the note editor and the reader's note menu are `@Sendable`, as in
  `LibraryStudyAnnotationCatalog` since 2026-12-20.
- **Why:** The store sends on the thread that wrote, often a CloudKit worker. A plain closure in a main actor type belongs
  to the main actor, and Swift stops the app when it is called elsewhere. Builds 11303 and 11306 closed this way within seconds of launch.
- **Rejected:** sending on the main thread from the store. The editor must learn of a change before the writer goes on.
- **Exception:** a plain closure is right after `.receive(on: DispatchQueue.main)`. An operator before it (`map`) is not.
- **If undone:** the app closes when a note arrives from another device.
- **Where:** `NotesSync.start`, `AnnotationOriginalEditorSourceObservation`, `ReaderAnnotationMenuSource`.
- **Test:** `NotesSyncStoreTests.testAChangeOnAnotherThreadDoesNotStopTheApp`.

### The iPhone's list bars: the system decides when the colour is drawn (2026-12-25, corrects "have the page's own colour")
- **What:** `pageColouredBar` still gives the bar of library, notes and history the page's colour, but no longer forces
  it to be visible. At rest the bar is transparent over a page of the same colour; once the title has shrunk, the
  system draws the colour behind the title and the search field.
- **Why:** On iOS 27.2 the large title is a view inside the list, below the bar's background. An always visible
  background covered it, and build 16 showed an empty space instead of the title.
- **Rejected:** `UINavigationBarAppearance` set on the navigation item from a view behind the list: the bar then no
  longer followed the list. The system's own edges, without a colour: rows are readable behind the search field.
- **Known limit:** while the large title is still shrinking, the first row can pass behind the lower part of the search
  field, as with the system's own bar.
- **If undone:** with `.visible` the large titles vanish; without the colour the readable rows return.
- **Where:** `pageColouredBar` in `iPhoneLayout.swift`.
- **Test:** `LibraryListBarTests.testTheIPhonesBarIsOneSurfaceWithThePage` now also looks for the title.

### A kept reading place answers UIKit's late correction (2026-12-25)
- **What:** After a found word, a tapped verse or a turn, the reader's text view keeps the place until someone scrolls,
  and every move that UIKit makes by itself asks for a layout pass that puts the place back.
- **Why:** Measured in the app: about 0.4 s after a turn UIKit replaces the text's estimated height by the real one and
  scrolls to the start of the paragraph on the screen, without a layout pass. Placing only in the passes of the turn
  came too early, however often it was done.
- **Rejected:** a longer time or more passes after the turn: no pass follows the correction.
- **If undone:** in landscape a long paragraph shows its first lines instead of the found words.
- **Where:** `iOSCustomIbarotTextView.bounds` and `keepPlace`.
- **Test:** `ReaderPlaceTests.testAFoundWordOutlivesTheLateRealHeight`, `testTheLineBeingReadOutlivesTheLateRealHeight`.

### The shared notes folder has one spelling (2026-12-25)
- **What:** `MaayanotUserDataStorage` compares folders by one path, without "/private", whether or not they exist yet.
  A note or an add-on that finds no open notes database says so and asks to reopen the app.
- **Why:** iOS reports the group container under `/private/var`, and Foundation drops "/private" only from a folder that
  exists. On the first launch after an install the folder is created during preparation, so the same folder got two
  spellings and preparation stopped ("Notes unavailable"), also on "Try Again". Until the next launch no note could be
  saved (`AnnotationLocalEditorError` 0) and add-ons said "The original note could not be found".
- **Rejected:** creating the folder before its path is read: an extension would then create it too.
- **If undone:** every fresh install starts without notes until the app is closed and opened again.
- **Where:** `MaayanotUserDataStorage.canonical`, `AnnotationLocalEditorError.errorDescription`.
- **Test:** `UserDataStorageAcceptance.swift`, "First launch and receipts accept both spellings". It needs a temporary
  folder under `/var`, as on a Mac.

### Mikraot Gedolot opens complete, and only on books that have it (2026-12-25)
- **What:** The layout is offered only for books that have a Mikraot Gedolot page on AlHaTorah. Its page appears once the
  first verses have their commentaries (at most 5 s), and the rest of the section is read ahead, from the current verse on.
  The commentaries of a verse appear together.
- **Why:** Owner request: the commentaries were seen loading one by one. Each comment was a read of its own that began
  only when its place was on the screen, three at a time.
- **How the reads are few:** the old Sefaria library reads a commentary's whole chapter at once, Otzaria reads all the
  lines of a commentary at once, and the embedded Sefaria engine reads the comments of a verse together.
- **Rejected:** showing the text first and the commentaries later: every arrival moves the verses. A count of
  commentaries instead of a list of books: the owner decided by the site.
- **Known limits:** Otzaria has no canonical name for a book, so it is matched by its Hebrew title. On a narrow screen or
  with very large text the parallel layout still stacks the commentaries under the verse, on any book.
- **If undone:** the page fills in piece by piece while it is read.
- **Where:** `LibraryStudyGedolotBooks`, `LibraryStudyTextBatches`, `LibraryStudyLayoutController.prepare`,
  `LibraryStudyLinkedTexts.versePlaceholder`.
- **Test:** `StudyGedolotTests`.

### The kept reading place is measured with all the text above it laid out (2026-12-25, completes "A kept reading place")
- **What:** Before the kept place is put back, everything from the start of the page to that place is laid out, not only
  the line itself.
- **Why:** After a change of width TextKit 2 only estimates the height of the text above. In Mishnah Avot 2 the estimate
  shrank from turn to turn, and at the second or third return to portrait the page stood on the early mishnayot while
  the found words were "measured" as in sight. The number of turns decided it, not their direction.
- **If undone:** a page of short paragraphs shows another passage after two or three turns.
- **Where:** `iOSCustomIbarotTextView.keptLine`.
- **Test:** `ReaderPlaceTests.testFoundWordsAreDrawnAfterEveryOfSixTurns`, `testFoundWordsAreDrawnAfterManyChangesOfWidth`.
  They need the real chapter (`AvotChapter`): invented paragraphs of about the same lengths did not show the fault.

### A page opened for a verse is first drawn at that verse (2026-12-25)
- **What:** The text view goes to the chosen verse, or to its found words, in the layout that first shows the text. The
  later step stays and normally finds nothing to move.
- **Why:** The page was laid out at its beginning and moved afterwards. When the text came late, after a relaunch, the
  beginning was on the screen for up to a second.
- **Known limit:** after a relaunch the page opens at its chosen verse, also if the reader had scrolled away from it, as
  before: loading a page clears its scroll place.
- **If undone:** the beginning of the chapter flashes before the verse.
- **Where:** `iOSCustomIbarotTextView.openPage(at:)`.
- **Test:** `ReaderPlaceTests.testAPageOpenedForAVerseIsFirstDrawnThere`.

### Notes and History open with the large title (2026-12-25)
- **What:** On its first visit a tab's bar is asked once for its full size (`navigationBar.sizeToFit()`).
- **Why:** With a search field that is always shown, the system opens the bar small on the first visit only. The field has
  to stay: the original's automatic one gives the large title but is not on the screen when the tab opens.
- **Rejected:** `.navigationBarTitleDisplayMode(.large)`, and a bar without the page's colour: both changed nothing.
- **If undone:** Notes and History open with the small title, Library with the large one.
- **Where:** `opensWithLargeTitle` in `iPhoneLayout.swift`; in front of the list, or the bar stops following it.
- **Test:** `LibraryListBarTests.testATabOpensWithItsLargeTitleAndStillFollowsTheList`.

### The library's search window finds its list of books ready (2026-12-25)
- **What:** The books are sorted once in the background, when the library is shown, and kept until its categories,
  or the books and names in them, change. The window builds its rows once, and none before something is typed.
- **Why:** The owner saw the window stall on opening, in the library and in the reader. Each opening sorted about 8,000
  titles on the main thread, and each redraw of the window built all the rows again.
- **If undone:** the window stalls on every opening.
- **Where:** `LibrarySearchBookIndex` and `LibrarySearchMatches` in `LibraryCommandPaletteAdapter.swift`;
  `CommandPaletteView` when it has a `style`.

### Opening the study-together window does not draw the reader again (2026-12-25)
- **What:** Whether the window is open is kept in `ReaderMeetingWindow`, which only the window reads. The study panes
  compare their inputs (`Equatable`), so a change around them does not reach every passage.
- **Why:** As a state of the reader it drew the whole page again, and in the study layouts every verse and commentary
  on the screen, before the window could appear.
- **If a new input is added to a study pane,** add it to the comparison too, or the pane will not follow it.
- **Where:** `LibraryStudyReaderHost.swift`, `LibraryStudySourcePane.swift`, `LibraryStudyCommentaryPane.swift`.

### Covers do nothing while they scroll (2026-12-25)
- **What:** A cover's shadow is the shadow of a plain shape behind it; a title is measured once; a card tells where it is
  only when a book opens or closes; the rows of its menu are made when the menu opens.
- **Why:** The owner saw the library stall when scrolling in books mode. All four were done for each cover that came in,
  or for each on every frame.
- **Where:** `MaayanotBookCover.swift`; `MaayanotReaderZoom` and `MaayanotBookMenuRows` in `MaayanotLibraryHomeView.swift`.

### The opening: the icon's books land on the shelf (2026-12-25)
- **What:** On a full launch the four books of the app's icon fall onto the shelf one after another, the last leans on
  the others, and the app's name appears: one second, then the app's own first screen. The launch screen has the
  opening's colour. A tap skips it. After 1.6 s "Preparing Library…" is added, and after 6 s the app's own screen takes over.
- **Why:** Owner request: an opening that suits each app, as in Nook. He chose to build this one first (2026-12-25).
  The library is prepared at that moment anyway, behind a white screen and a spinner.
- **Not played:** on return from the background; in a second window; when a link, a widget, a notification or a shortcut
  opened the app (only the launch screen's colour stays until the library is ready, in place of the white spinner); when
  tests launch the app with arguments (`-MaayanotOpening` plays it there too).
- **Reduce Motion:** the finished picture fades in, without movement.
- **Why a window of its own and Core Animation:** the original's screens stay untouched, and the preparation holds the
  main thread, where a SwiftUI animation would stand still. That work begins before UIKit's `didActivate`, so the
  movement starts at `willEnterForeground`; started on activation, it began only after the work.
- **If undone:** also return `LaunchScreen.storyboard` to the system background, or the launch screen stays burgundy.
- **Where:** `MaayanotOpening.swift`; one line in `MaayanotApp.init` and one modifier in `iOSBootstrapView`.
- **Test:** `MaayanotOpeningTests`. It reads the colours into four variables each: with `&array[i]` four times in one call the
  whole test bundle did not compile (2026-12-27).

### Learners suggest text corrections from the reader; the app never changes the text (2026-12-27)
- **What:** Holding a word of an Otzaria book adds "Suggest a Correction" to the menu. A small card opens beside the word
  with the words, a suggested correction when there is one clear answer, and Send. The kind of correction is found by
  itself; a photo, a note and "another version" are folded. The book stays open. Words that wait for review have dots
  under them, and a tap on them tells what became of them and offers to withdraw. "My Corrections" in the settings has
  the account, the credits, the rank and everything that was sent.
- **Why:** Owner request, 2026-12-26. He approved the sketch and an interactive demo of sending, and on 2026-12-27 asked
  to build the screens that way. This is a deviation from the original that he asked for.
- **State:** hidden everywhere. `TextCorrections.serverURL` is nil until the owner approves opening the service, and then
  neither the menu, the marks nor the settings row exist. The simulator can be given an address with
  `MAAYANOT_CORRECTIONS_SERVER`.
- **Who may send:** every iTorah account (the owner's decision, 2026-12-27; a closed trial was planned before). The server can
  still limit a library to appointed accounts and answers 403 to the others. The app then says that this account has no
  access to corrections, and does not suggest trying again. The server accepts only books that are in its library
  (`no_text`), and stops accepting when its storage is full. Each has its own words.
- **Edges of a line:** the reader puts invisible direction marks around every line. A selection of the last word of a line, or
  of a whole line, takes them along, and at first it had no "Suggest a Correction" (found in the simulator, 2026-12-27).
  `sourceLine(of:)` leaves the marks out. A selection that reaches into another line still has no such action.
- **My Corrections** opens from Settings and has its colours. At first it had the system's grey and white (seen in the
  simulator, 2026-12-27).
- **Icons:** the settings row, signing in and out, withdrawing and "another version" have icons, by "Every menu row has an icon".
- **Version:** a report can name the edition the learner read (`CorrectionTarget.version`), so a reviewer knows it when the
  text on the server differs. Both menus fill it from the `title` of
  `ReaderViewModel.displayedTextVersion(for:)` for the chosen line. When that is nil, as for a commentary beside the
  book, the edition is unknown, and the field is left out, never guessed.
- **Must not break:** the text shown is the text of the library file. Approved corrections are not applied here: notes and
  highlights are counted in its letters, and would move. What a proposal contains (whole words, the words around, one
  proposal for each change) is the same as on the website; change both together, or the same mistake is counted twice.
  Nothing on screen tells how many reviewers looked or whether they disagreed.
- **Only Otzaria books:** the server finds a place by the book's title and words in that library.
- **Exchanging credits:** the app only says that it will open later, and has no button. Apple's rules for giving
  subscription time are to be checked first.
- **Rejected:** a full screen form (it hides the book, and the demo was faster); the camera (the app has no permission text
  for it, and the photo picker needs none).
- **Where:** `Source/ChavrusaText/TextCorrections`, `CorrectionMark` in `LibraryStudyTextBlock.swift`, the menus of
  `iOSIbarotTextView` and `LibraryStudyAnnotatedText`. The sign-in is that of the notes sync, at a path of its own.
- **Test:** `Tests/HQ/text-corrections`, `TextCorrectionTests`.
### Commentaries below the text: buttons, a small box, and a name that describes it (2026-12-27)
- **What:** The layout that was called "מקראות גדולות" is now "מפרשים מתחת לטקסט" (Commentaries Below the Text). The
  saved value stays `integrated`. Each commentary there has buttons for a bookmark, copying with its source, and
  folding, beside the translation's. A long commentary stands in a box of about twelve lines that scrolls by itself;
  "הצגת הפירוש המלא" opens it in full height and "צמצום" returns it.
- **Why:** Owner request. AlHaTorah keeps each commentary in a scrolling box of its own; its site was read only through
  descriptions, so the buttons follow the owner's words and not a copy of the site.
- **The box is almost invisible:** no frame and no colour. The last line fades while there is more below, the first one
  while there is more above. A comment that fits after all stands without a box.
- **Bookmarks are a list of their own** (`LibraryStudyBookmarks`), shown under Favorites in History. A favorite is one
  star for a whole book, and starring or unstarring the book clears every star in it, so it cannot hold single comments.
  They are kept on this device only.
- **Folded commentaries** are kept with the folded verses in the tab (`collapsedSourceIDs`, key `comment|…`).
- **Unchanged:** the pane beside the text has no boxes and no new buttons; it scrolls by itself already.
- **Known limit:** in Otzaria a bookmark is a book number and a line, as its notes are; a new edition of the library can
  move the line.
- **If undone:** saved bookmarks stay in the device's settings but nothing shows them.
- **Where:** `LibraryStudyLinkedTexts` (`boxLimit`), `LibraryStudyCommentBox`, `LibraryStudyBookmarks`,
  `CommentaryBookmarksSection`.
- **Test:** `StudyCommentaryToolsTests`.
### Commentary pages in the older Sefaria library (2026-12-27)
- **What** — Open the verified page or chapter, keep the exact hit and follow page neighbors. A cached group
  can serve the hit. Preserve downloaded segment addresses and links across missing groups.
- **Why** — Removing one level left the reader inside a group. A title list misses works, and taking the first
  level blindly can open a volume. Check the response or download. Never fetch the groups one by one.
- **Marks** — Map the original group offsets past any line shown only for focus. Verify the words or require
  a unique quote in the saved segment or group. Hide uncertain matches. Empty context keeps valid offsets.
  Blank context draws nothing. Save edits with the stored ranges. Existing concurrent edit behavior remains.
- **Limits** — Comma titles and embedded hits keep their previous routing. Older group-only readers may miss
  page marks. Mac restores across content IDs and jumps from old notes can miss the exact position.
  Mac history still lacks focus presentation. Explicit editions still bypass downloads.
- **Tests** — `tools/test-sefaria-commentary.sh` and `SefariaOfflineCommentaryTests`.

## 2026-12-27 — Sefaria request lifetime and host startup

- Retire the old registration only after all throwing switch steps succeed and before publishing the selection. Otzaria has no cleanup. Online Sefaria cancels the current install task and clears transient stores while inactive. Embedded Sefaria can reuse one runtime across visits, so cancellation identifies the visit separately from the runtime epoch. A delayed sweep of either all registrations or all requests on the old bridge could cancel new work.
- Queue native callbacks in call order and check host identity when applying them. Keeping ready flags across attachment could admit a replacement host before it is ready. Preserve the session replacement retry and its original deadline. `SefariaLifecycleTests` covers both decisions.

### A narrow iPad window's library has the iPhone's bar (2026-12-27)
- **What:** In a compact window the library uses the iPhone's own search field below the title, and Settings stands alone
  on its side of the bar. "Show Shelves" moves into "…". The large search window stays in wide windows.
- **Why:** Owner's choice from drawings. The field in the bar lay under Settings, and there were too many buttons.
- **Rejected by the owner:** Settings as a tab; Settings inside "…"; only shortening the field.
- **Cost:** a window that crosses between narrow and wide builds the library's stack anew, so its scroll place is lost.
- **If undone:** the field lies under the buttons again.
- **Where:** `iPadLayout.hasPhoneBar`, `viewerTabContent`; `libraryShowsShelves` in `iOSLibraryView.swift`.
- **Test:** none for the narrow bar. Not yet built or seen on screen.
## 2026-12-27 — One Mishnah default, with the edition carried by what was read

- **Default and storage.** Server priority, the first packaged source and old caches could all disagree. Use the 63 canonical work keys and one edition constant in `MishnahEditionPolicy`. Regenerate `Source/LibraryBackend/Mishnah.bundledata` with `python3 Scripts/build-mishnah.py` after changing that constant. The script checks the [catalogue](https://www.sefaria.org/api/shape/Mishnah), requested Hebrew title, Public Domain declaration, source and addresses. The ZIP contains UTF-8 JSON and its SHA-256. Ship it with the app and reading extensions. A title prefix would include unrelated works. A second network read would fail offline. The subsequent catalogue decision governs other defaults. Never copy material from a different edition into holes. Romm ends at Bikkurim 3. An installed fourth chapter can be read under its own credit.
- **Paths and intent.** Use the bundled words at their unchanged refs in remote, hybrid, packaged and embedded reads, related sources and study. Keep the companion translation by address, reject old default cache keys for these works, and disable mixed-edition filling. Exact source selections and saved tabs keep their request identity. Search editions describe indexed words. Carry the locator into the reader even when no corresponding phrase survives. Preserve exact shared-source requests, original search evidence, stale-request fences and embedded silent failure handling. The existing JS facade already exposes the needed fields.
- **Otzaria identity.** Previously every displayed word came from the decoded line. The [generator](https://github.com/Otzaria/SeforimLibrary/blob/616b6ebb6efee4793d5c783a9321d394d7ec99a1/generator/sefariasqlite/src/jvmMain/kotlin/io/github/kdroidfilter/seforimlibrary/sefariasqlite/SefariaBookPayloadReader.kt#L1421-L1425) can give a full ref. Require the matching book title, exact chapter and mishnah, and an existing bundled row. Never infer an address from lineIndex or replace headings. Build the visual ranges and credits from the displayed text, including point, batch, preview and linked reads. Keep the original row fingerprint, cache accounting and corpus guards. A pre-change saved rendering must verify against the same original rows before its offsets can be cleared. Preserve bookmarks, history, links, database records and index results.
- **Annotation safety.** Vowel-insensitive page matching could cross lines or lose marks to punctuation. Restrict Mishnah placement to one exact segment locator and a unique whole-word sequence. Expand the rabbi abbreviation and allow an internal yod/vav variation only with two exact words of support. Reject ambiguity, missing addresses and unsupported changes. Expose unplaced marks on the reader. Only project ranges at display time. Keep note edits in the stored coordinate system and keep study-only annotations isolated. Never write an edition alignment table.
- **Credits and corrections.** Previously a section could list unused versions or none at all. Read the chosen source and translation metadata, preserve raw labels, and use the exact engine or package index when available. Keep work and visible credits separate. The corrections accessor must verify the current rendering and return nil for an unknown edition. Use Otzaria's stored project name and [publisher disclosures](https://github.com/Otzaria/otzaria-library/blob/962105f5db6ec6e5d96c5eb2cb3654f8fd7916c3/README.md), [Dicta](https://github.com/Dicta-Israel-Center-for-Text-Analysis/Dicta-Library-Download) and [Hebrew Wikisource](https://he.wikisource.org/wiki/ויקיטקסט:זכויות_יוצרים) only where stated. Do not infer rights from a shared title, a different release or the project's software licence. Unknown, noncommercial and copyrighted defaults require separate release review.
- **Checks.** Keep the parser and supporting source files in the portable stabilization build so it can compile the reader models. Native coverage lives in the edition, credit and annotation test suites. Exercise the actual title and ref formats on a device before claiming installed-library coverage.

## 2026-12-27 — Prefer permitted editions on audited Sefaria sections

- **Owner decision.** Provider priority could select NC, copyrighted or unknown editions outside the Mishnah. David extended the preference to audited replacements for both source and English. Keep a single section lookup in `DefaultEditionPolicy`. Apply it only to default reading. Preserve exact requests, saved tabs and the prior behavior of unlisted works. A permitted default does not establish distribution rights for the remaining text.
- **Rebuild.** Run `python3 Scripts/import-default-editions.py ~/evidence/text-credits/survey/catalogue/default-editions.json` with the matching `candidates.csv` and `section-audit.jsonl` beside the JSON. The survey supplies the Mishnah decisions in those companion files. Require Public Domain, CC0, CC BY or CC BY-SA. Convert both inclusion and exclusion lists to known passing sections with occupied counts so a new section cannot switch by accident. Keep exact edition strings, including the trailing space on Onkelos Genesis. Include the compressed table wherever the Vilna resource ships.
- **Boundaries.** Counts alone failed in Pirkei Avot 6. Comparing Hebrew letters, word order and adjacent addresses across the bundle confirmed that its eleven positions are unsafe. Keep that chapter and the absent Bikkurim 4 on the actual provider or installed text, including Otzaria. Keep the English exception in Mishnah Shevuot 1 independent. Otzaria has a single stored text per book. Apply no other substitutions there. Match [manifest names](https://github.com/Otzaria/otzaria-library/blob/962105f5db6ec6e5d96c5eb2cb3654f8fd7916c3/manual_links_packaging.py#L32-L48) to [documented terms](https://github.com/Otzaria/otzaria-library/blob/962105f5db6ec6e5d96c5eb2cb3654f8fd7916c3/README.md) only. An Otzaria-specific permission does not transfer to this app.
- **Transport and attribution.** Avoid a versions preflight. Ask v3 for the pair with filling off, and use strict embedded parameters for the named editions. Validate each role and retry unavailable roles with provider defaults. Prefer installed matches, then online access, retaining the actual local edition offline. Never combine fragments within a role or credit a requested title without matching text. Separate default caches by pair and scope. Keep generation checks. Search labels stay with indexed words, even if opening the same ref shows different words. Fetch deferred linked snippets through the section provider.
- **Mark safety.** Page-wide repair could cross segments and even languages. Require a unique whole-word match at the stored locator. Keep the supported Hebrew spelling rules, require exact English words and reject ambiguous columns. Report withheld marks without changing stored content, offsets, IDs or study ownership. No edition mapping or bulk rewrite.

## 2026-12-27 — One commentary request, separate edition checks

A page total can hide a short group, and fetching each group separately makes long pages slow. Request provider and listed editions together with gap filling off. Verify each group before joining it to the page. Use one edition per role within a group. Never use a named retry for unaudited groups or cache a temporary fallback as preferred. Allow one retry for missing editions and at most two extra requests in total, including fallback to the original group.

## 2026-12-27 — Mac annotation placement and selected Sefaria editions

Reuse the segment resolver and store edit guard. Cache its results per published reader and invalidate on store events. A shared content ID cannot distinguish two editions, and an event can lack the locator needed for safe drawing. Use full offsets for reverse-mapped selections and stripped offsets for hidden-vowel drawing. Never fall back to the stored offset for an unplaced jump. For a selected Sefaria edition, retain the exact choice and skip empty companion versions within each group.

## 2026-12-27 — Keep iOS dependencies out of Mac targets

Guard Sefaria semantic navigation as a unit because its tickets require the routing host’s observation type. Linking that package on Mac would add an unused dependency. The embedded runtime storage helper and the reader’s two Otzaria line properties also have only iOS consumers. Keep the portable controls extracting the original bodies. Check active imports against each Mac target’s links in the source hygiene job.

Keep Mac Sefaria downloads at `Application Support/Maktabah/SefariaOffline`. Neither Mac app has the iTorah App Group. Running the iOS migration against the container helper’s private fallback could relocate existing downloads without making them shared. Only iOS prepares shared storage.
## Working with other apps

### Buttons for other apps go through the iTorah shortcut
- **What:** The app sends one request (what to do, the words, the source, a link, and which half of the screen it is
  in) to the iTorah shortcut. The shortcut knows the learner's apps and opens the right one beside ours.
- **Why:** iPadOS lets an app open another app but not place it in a window beside itself; Shortcuts can. The
  learner chooses the notes app once for all our apps.
- **Ruled out:** opening the notes app directly by its URL (no side window, and a list of apps in every app), and a
  separate setting in each app.
- **If undone:** each app needs its own list of notes apps, and notes cover the book.
- **Where:** `MaayanotShortcutNote`; `AppActionRequest` in iTorahShortcutsKit.
- **Commit:** the one that adds this entry (`claude/note-button-20261227`).
- **Test:** `MaayanotShortcutNoteTests`. The side window itself is unproven until tried on a real iPad.
