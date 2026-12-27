# Maayanot changes

## Commentaries below the text · 2026-12-27

- **The layout's name.** "מקראות גדולות" is now "מפרשים מתחת לטקסט" (Commentaries Below the Text): the owner asked for a name that says what is seen. The saved value stays `integrated`, so open tabs and saved defaults keep the layout. Do not rename that value. Guarded by `StudyCommentaryToolsTests.testTheLayoutHasItsDescriptiveNameAndItsOldSavedValue`.
- **Buttons on each commentary.** The actions were only inside the menu of the name. Bookmark, copy with source, and fold now have buttons, also when one commentator is shown without its name on the iPhone. Keep the menu too. A folded commentary stays folded in its tab. Guarded by `testAFoldedCommentaryIsKeptWithTheTab`.
- **A long commentary scrolls in its own box.** It was cut after twelve lines until "Continue Reading". The whole comment is now in a box of that height, and can still be opened in full. The box has no frame, only a fade at its edges. Keep it out of the pane beside the text, which already scrolls. Guarded by `testTheBoxShowsWhatIsHiddenAboveAndBelow`.
- **Bookmarks of single commentaries.** A favorite holds one star for a whole book and clears the others, so bookmarks have a list of their own, shown in History under Favorites, on this device only. Never write over a list that cannot be read. Guarded by the bookmark tests in `StudyCommentaryToolsTests`.
