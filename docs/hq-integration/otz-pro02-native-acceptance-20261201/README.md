# OTZ-PRO-02 — Original native Reader edition acceptance

## Delivery state

This is an additive native acceptance extension at baseline
`bd00d8d5812c2c59442c001811986c864efe9939`.
It does not change product code, providers, rendering, storage, Xcode membership,
existing acceptance assertions or gates.

Two XCTest methods are added to the existing original GlobalSearch test file. The existing default Inspector selector is corrected to use a fresh unqualified Reader in a test-owned group.
**The original Apple content oracle compiled and executed successfully under root ownership. Apple XCTest type checking and original-app native UI execution remain NOT_RUN in this handoff.** Google syntax/source checks are authoring evidence only. Root/OTZ-PRO-03 owns the final application and release evidence.

The independent product review covered the iOS edition candidate later committed
as `7418804067d5b8824e4d7d4b9fdcd54c51a76804`.
The review found no additional concrete iOS callback defect after inspecting
navigation reuse, the owned raw-content cache, publication tokens, text-mode
preparation, existing workspace/group/session carriers and Study readiness.
That source review is not native acceptance. The candidate deliberately leaves
the original synchronous macOS restore body unchanged; actual macOS edition
restoration remains a separate product boundary.

## Exact additive selectors

| Selector | Original user journey and assertions |
|---|---|
| `SefariaFullSearchContextAcceptanceTests/testThreeActualSefariaEditionsOpenDistinctNativeReaderBodiesAtExactFocus` | Existing production Sefaria bootstrap, query **soul**, canonical Psalms filter, original 100-result pages at offsets 0/100, and original grouped edition menu. Open JPS 1917 → Rashi Ketuvim → Koren → JPS 1917 into the actual Reader. Require all native TextKit body bytes/UTF-16 lengths, section locator, independently mapped Psalm 35:17 highlight coverage, persisted exact title/language, and the same original tab/group UUID. |
| `SefariaFullSearchContextAcceptanceTests/testExactSefariaEditionSurvivesNativeTextModesAndColdSessionRestore` | Hebrew UI, original selected Koren edition, actual Source/Both/Translation controls in the same Reader. Require the complete correct body for every mode and the original mode action's deliberate removal of transient segment focus. Background/checkpoint, terminate and launch the actual app, then require the same ordinary tab/group, exact edition, complete translation and restored Psalm 35:17 focus. |

The pre-existing test file prefix is **196,969 bytes**, SHA-256
`054a6cdaf282164a0b1995e89b31619def32c026e1537a177895afc201fd86da`.
It is preserved byte-for-byte; all new declarations are appended after it.
The existing preview acceptance, original 79/79 source evidence, default oracle,
production full-v40 corpus and historical receipts are retained. The 79 controls
were not rerun.

These cases reuse `launchPsalms`, `appendSecondPage`,
`OriginalSearchContextUI` and original controls. They add no
application launch route, observer, provider fixture, alternative content engine
or accessibility identifier.

## Independent source and render oracle

The existing `SEFARIA_SEARCH_CONTEXT_ORACLE` checks all 28 preview segments
per edition and the exact search hits at global offsets **98, 99, 100**.
Its byte seal is
`759e939ff99a27b58e3ddea7505855ff18ca8b80416bf1e12f3d24440cf66890`.
It does not contain the complete Reader display body or display-range mapping,
so the new cases require a separate original-content oracle.

All source inputs were already retained from successful real API responses on
2026-11-26; no fresh fetch or response substitution was performed.

| Retained response | Bytes | SHA-256 |
|---|---:|---|
| psalms35-jps1917.json | 29,652 | fdf3636978eb8c561d183939e44ae6ed9d8bb6c5962460f1d8c9aed2f6b2e8e5 |
| psalms35-rashi.json | 29,686 | 786d5916a0f44be048b2660dd6a079709916d8af0688e7a96f23fd27a8c04ea0 |
| psalms35-koren.json | 29,143 | 547b7394d5437541632f0ed6012899e3d0e1f32bddc7b05fae6cbf35cb04eb53 |

The exact acquisition receipts, URLs, observed times, version titles, language,
source/translation markers and license metadata are included unchanged.
The primary Hebrew version is **Miqra according to the Masorah**. Each response
contains one exact English edition and the same full 28-segment chapter.

The closed Apple oracle uses the original baseline:

- Whole `LibraryBackendModels.swift`, `SefariaModels.swift`,
  `SefariaDTOs.swift`, `String+Arabic.swift` and
  `ProcessedArabicContent.swift`.
- Exact source fragments for the original Arabic renderer's
  `buildProcessedArabicContent`, honorific processing, source/display
  range mapping, complete relevant original cleaning extension, original font
  preference accessor/constants and original `CleanedTextResult`.
- A standalone call bridge which exposes that unchanged private processing
  method only to this source oracle. It is never compiled into the application.
- The original attributed-string publication methods retained as source evidence:
  the original renderer constructs the attributed string from
  `content.displayText` and then changes attributes, not body characters.
- Hashes of the original native wrapper, Reader selection-range source,
  highlight inspector and selection-background implementation.

The driver decodes the original DTO and uses the original
`SefariaSection.asLibrarySection()` and
`LibraryReaderRenderModel`; it rechecks all existing per-segment
source/translation hashes. It then invokes the unchanged original content
processing and range mapping. It requires body/focus invariance across the
original two harakat choices and three relevant font/bracket preferences.
No HTML, directional-text, range or provider algorithm is reimplemented.

The complete native value is compared without normalization, trimming, bidi
stripping, sentinels or preview-body substitution. Real selection highlight
ranges come from the existing `reader-rendered-highlight-diagnostics`.
The original selection background fills only uncolored portions, so the assertion
allows original search/annotation colors to split the focus, constrains every
selection-colored run within the independently mapped target range, and requires
complete coverage of that range. It does not assert scroll-pixel accuracy or
physical-device viewport behavior.

## Frozen Apple package and exact execution

Final Google path:

`/mnt/development/projects/otz-pro02-20261201/native-acceptance/Tests/HQ/otz-pro02-native-acceptance-20261201/original-reader-edition-oracle-appkit.tar.gz`

- Size: **51,221 bytes**
- Archive SHA-256: `49c97dc7fb6fac7365748035ce8f4ebefcb330e3d61f4c7ba2e8640735a11f64`
- Final INPUTS.json SHA-256: `a72e7aa7d9490c15984331bf4ef37c123c8f9521c353c5cb3bbe87dd700e1022`

Root verified these bytes and executed the capsule on its coordinated Apple host. The retained reproducible entry is:

```bash
bash run-original-reader-oracle-macos.sh "$PWD/oracle-inputs" "$PWD/apple-run01"
```

The included script records the exact compile command, installed Swift/SDK
versions, compile/run logs, output oracle and binary/output digests. It refuses
to overwrite an output directory. Compilation is:

```text
xcrun swiftc -swift-version 6 -strict-concurrency=complete -parse-as-library
  -enable-bare-slash-regex -sdk <xcrun macosx SDK>
  -target <actual host architecture>-apple-macosx15.0
  <nine sealed Swift input files> -o <new output directory>/original-reader-edition-oracle
```

**No Simulator is needed for this content-only execution.** The original cleaning
file chooses its existing AppKit branch. The shared body/range algorithms do not
construct UIKit/AppKit views, a TextKit host, an app, a font loader or a network
provider. The driver rejects non-Apple environments. Actual original UIKit
publication is measured later by the separate XCTest cases.

The original first staged wrapper restricted this content-only driver to UIKit.
That unexecuted capsule is retained as a superseded staging artifact; it was
never used to generate expected values. The final AppKit capsule changes only
standalone imports/admission, with no original content-algorithm alteration.

## Successful original Apple execution

Root job `job_7a29bedb6e52` completed on 2026-12-01 at 20:22:58 UTC with exit 0 and empty compiler diagnostics. The actual toolchain was Apple Swift 6.4, SDK 27.0, AppKit arm64 macOS target 15.0. The compile/run wrapper took 18.03113075 seconds; this is oracle preparation time, not an application performance measurement.

- Output oracle: **10,697 bytes**, SHA-256 `5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093`.
- Original oracle binary retained on the coordinated Mac: **1,706,496 bytes**, SHA-256 `368ae79831a418b9a985784677898403829325455b22a4d5250ce89a1fe4f264`.
- `apple-attempt1/` contains the copied exact output, command, versions, raw compile/run logs and root execution receipt. Each copied file was verified against the retained Google receipt. The UI helper also pins the actual output digest in source.
- A ready-to-bind copy of the output is beside the unchanged inputs/raw receipts in `Tests/HQ/otz-pro02-native-acceptance-20261201/apple-oracle-inputs-appkit/`.

`INTEGRATION-SOURCE-REBIND.json` binds this original oracle to root integration `18978dc640b71a58b8f9c6cec235d5dfc512dd0e`: 12 of 14 whole source inputs remain identical, and all 11 relevant content/mapping/publication fragments remain byte-identical. The Reader owner and ReaderState full files changed only outside these original oracle methods. No oracle rebuild or original 79-control rerun was performed.

## Native runner contract

Use the actual original app and normal production Sefaria bootstrap on the
root/PRO03-owned Simulator. Existing preview inputs remain required:

- `SEFARIA_SEARCH_CONTEXT_ORACLE` and its existing SHA-256 variable.
- `SEFARIA_NATIVE_READER_ORACLE` and
  `SEFARIA_NATIVE_READER_ORACLE_SHA256`, bound to the newly executed
  original Apple oracle, never candidate output.
- Keep that oracle next to the final closed `INPUTS.json` and original
  three raw response/receipt pairs.
- `SEFARIA_READER_CONTAINER_PARENT`: actual owned Simulator
  `.../<SIMULATOR_UDID>/data/Containers/Data/Application`.
  XCTest's actual `SIMULATOR_UDID` must match.

The helper discovers the sole real application owner through original MCM
metadata after installation and reads the normal
`Library/Application Support/ChavrusaText/StudyWorkspace/workspace-v1.json`.
It never seeds, edits or supplies a workspace. Each milestone retains a
workspace digest, real group/tab identity, source/body hashes, actual render
generation, native highlight ranges, screenshot and hierarchy.

The cold-launch case removes only the initial Search-selecting
`-lastSelectedTab 0` argument so restoration follows the real stored
surface. No testing workspace namespace, bootstrap bypass or private app hook is
introduced. Source and API transport overrides are rejected.

If live provider content has changed since the captured original responses,
retain the live failure evidence and the old seal. Do not silently update an
expected body from candidate output.

## Existing default Inspector compatibility issue

`SefariaInspectorModeAcceptanceTests/testSameTabInspectorHonorsSourceTranslationAndBothAcrossCloseAndReopen`
in `Maktabah-iOSUITests/DeepLinkedCommentaryAcceptanceTests.swift`
currently opens a selected original search card in
`openOriginalCanonicalReader()`, then asserts the historical default
Reader edition. Its independent default oracle SHA-256 is
`288876d0fcb903298bc0b4c9bcfe95047f4f520ea0ce9476fe008650baa3e224`;
the default English version is **THE JPS TANAKH: Gender-Sensitive Edition**.
That expectation cannot remain attached to a selected-edition Open after the
correct routing fix.

Root authorized correcting only the stale default-opening journey. The original default oracle, acquisition receipts, and every existing mode/content/focus assertion remain. Production has no isolated testing namespace, so the revised opener **does not close any existing tab or group**. It creates a fresh UUID-named empty group through the original overview menu and name alert, verifies the new active group is empty, and checks every prior group's tab UUID order is unchanged.

Within that owned group it opens canonical Genesis and Psalms through `reader-command-palette-launcher` and the original library palette. It verifies the Psalms UUID is new, its `selectedTextVersion` is nil, and only those two test-opened tabs populate the owned group. Genesis preserves the original two-document precondition for the existing strict tab-control assertion. It opens the real TOC through `reader-more-menu` / `reader-toc-toggle`, selects the original primary `פרקים` structure where present, and taps the unique actual `toc-row-` button labeled `פרק ל״ה`. Bounded visible list swipes handle genuine recent-position restoration; no locator or registry ID is invented. The same default tab, nil edition and canonical chapter 35 are rechecked before the original Inspector assertions run, and nil edition is additionally required at each mode assertion.

Original source/control evidence is in `DEFAULT-OPENER-SOURCE-ROUTE.md`. The corrected existing selector is still **AUTHORED_NOT_RUN** pending original native execution. It leaves the test-owned group for retained evidence, with all prior groups/tabs preserved.

## Verification and remaining boundaries

`google-authoring-verification.json` records bounded preparation checks:
original source/fragment/closed-file hashes, byte-for-byte preservation of the
existing UI test prefix, Swift frontend syntax parsing and diff whitespace.
The authored Swift/script whitespace checks pass. The full staged diff additionally reports two original extracted blank EOFs and the exact executed command log's trailing space. Those three sealed input/log findings are retained verbatim and recorded; no executed source or receipt was normalized and no gate was changed.

These Google checks do not typecheck XCTest/UIKit. The separately retained root Apple receipt establishes only successful original content-oracle execution.

Remaining root/PRO03 work is XCTest compilation against the original SDK, the two new native selectors, the corrected default Inspector selector, and combined native acceptance.
Group switching/copying, separate default-tab isolation, pixel scroll accuracy,
macOS restoration, performance, offline installation and physical-device release
acceptance are not claimed by these two narrow tests.
