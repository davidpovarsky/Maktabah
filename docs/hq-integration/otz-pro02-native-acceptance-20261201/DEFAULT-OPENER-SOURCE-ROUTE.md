# Original default Inspector opener: source and ownership contract

Selector: `SefariaInspectorModeAcceptanceTests/testSameTabInspectorHonorsSourceTranslationAndBothAcrossCloseAndReopen`.

Status: **AUTHORED_NOT_RUN**. This is a corrected setup for the existing default
source acceptance. The default oracle and its body, metadata, mode, same-tab and
focus assertions are preserved. An additional nil-edition requirement tightens
the contract.

## Why a new owned group is required

`MaktabahUITestBase.launchWithTier(.production)` uses the ordinary
application workspace; its testing namespace is applied only to non-production
tiers. The existing Inspector case also expressly forbids that namespace.
The helper therefore treats every pre-existing group/tab as unowned.

The revised opener creates a fresh UUID-named empty group through actual user
controls. It reads the original workspace only to verify ownership and effects.
It never writes a saved file, closes a pre-existing tab or deletes any group.

The baseline snapshot is captured after the original overview has appeared and
performed its normal synchronization. The new group must have a new UUID, the
exact generated name, no tabs, no active tab and the current scene's group ID.
Every prior group's ordered tab UUID list must remain identical.

## Observed original controls and code

| Step | Source-backed original control and behavior |
|---|---|
| Open overview | `reader-tabs-overview` / original All Tabs action. Existing faithful Reader tests use this while books are present and after an empty group is restored. |
| Create empty group | `StudyGroupsOverview.swift` uses `study-group-actions-menu`, `קבוצה ריקה`, the `שם קבוצת הכרטיסיות` alert, and `שמירה`. Its action calls `workspace.createGroup(name:fromCurrent:false:manager:)`. |
| Empty Reader library command | `FaithfulReaderUIAcceptanceTests.testNewEmptyGroupAndRelaunchPersistence` establishes that `reader-command-palette-launcher` remains available without an open book. Its reusable launcher helper requires a unique, visible native button. |
| Canonical unqualified open | `LibraryCommandPaletteAdapter.swift` builds commands from the actual canonical library membership and calls `manager.openBook(book)` with no selected edition. The real palette is `reader-library-command-palette`. Its original Clear search action is sourced in `CommandPaletteView.swift`; the helper never appends to an uncleared retained query. |
| Keep existing tab-control assertion | Open Genesis, then Psalms, in the fresh group. `FaithfulReaderUIBase.openSecondOriginalBookAndReturn` documents that the original document strip mounts only with multiple books. The existing Inspector assertion must still bind the Psalms UUID to that actual control. |
| Open TOC | `reader-more-menu` → `reader-toc-toggle`. `FaithfulReaderUIBase.exerciseOriginalBottomTOCAction` establishes that this same action selects the original Contents page on iPad. The compact route also uses the original action. |
| Select primary structure | `SefariaRemoteStore.navigationStructures` calls the original navigation parser. `SefariaNavigationParser.structures` names its primary structure `פרקים` in Hebrew. When the original `toc-structure-picker` is present, its unique primary button is selected and must report selected state. |
| Select chapter 35 | `SefariaNavigationParser.chapterDisplayTitle` / `hebrewNumeral` produce `פרק ל״ה`. `TOCNodeRow.nodeLabel` puts that original title on its button and gives it `toc-row-<actual LegacyIdentityRegistry ID>`. The helper queries the unique visible original label within `toc-content-list` and records the ID actually observed. It never computes or invents an ID. |
| Bound scrolling | `SefariaEmbeddedAcceptanceTests.showOriginalTOC/selectStructure/row` supplies the existing original-UI precedent for scoped row-label queries and bounded real list swipes. The corrected default helper searches toward the first chapter, then forward, accommodating genuine recent-location restoration without a forced locator or arbitrary sleep. |

After each book opens, the ordinary workspace must show the owned group,
correct canonical work, a UUID absent from every pre-existing group and
`selectedTextVersion == nil`. Psalms must have a different UUID from
Genesis. After actual chapter navigation, the same Psalms UUID and nil edition
must remain, and the group must contain exactly the two test-opened documents.
Every subsequent existing Inspector mode assertion also requires nil edition.

## Preserved source expectations

The historical default response is the actual unqualified request with
`version=source&version=translation&fill_in_missing_segments=1`.
Its default English version is **THE JPS TANAKH: Gender-Sensitive Edition**.
The default oracle SHA-256 remains
`288876d0fcb903298bc0b4c9bcfe95047f4f520ea0ce9476fe008650baa3e224`.

The new selected-edition tests use their separate original Apple body/range
oracle. No selected-edition expected text replaces any default expectation.

## Practical native boundaries

The original actual catalog must contain canonical Genesis and Psalms, ordinary
group creation must complete, and the real API must provide the TOC and default
text. A missing or changed native control, inaccessible row, stale group
projection or live-content drift fails with the retained original hierarchy and
screenshots; no provider/fixture fallback repairs it.

The new test-owned group remains in the owned Simulator as evidence. Existing
groups and tabs are preserved. This authored route has not yet been executed,
and it is not an offline, physical-device or release acceptance claim.
