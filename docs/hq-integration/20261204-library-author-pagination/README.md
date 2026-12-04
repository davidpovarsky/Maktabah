# Library author pagination after a downloaded-book search

## Behavior corrected

The original Library author filter stores nonempty search results in `_allFilteredAuthors` and deliberately clears `_cachedDisplayedCategories`. When the downloaded-books filter is enabled, `hasMoreAuthors` previously selected the empty category cache as its total. The original iOS wrapper consequently received `showLoadMore = false` even though the first 100 displayed authors were followed by more matching downloaded authors. The existing searched branch of `loadMoreAuthors` already uses `_allFilteredAuthors` correctly.

This change modifies only the total expression inside `hasMoreAuthors`:

```swift
let total = showOnlyDownloaded && isFlatMode
    ? _cachedDisplayedCategories.count
    : totalAuthorCount
```

The downloaded flat-mode branch retains its original cache choice. This matters because the original favorites/history transition can retain a previous author-search array. All bytes outside this expression, including `totalAuthorCount`, pagination counters, `loadMoreAuthors`, and the full filtering pipeline, are unchanged. A unique getter anchor and a complete file inverse bind that scope.

Base: `877845cfb528f0681daf3d2273968db26a2cf31f`. The original Pagination file is byte-identical to upstream `4203de5fd77beb119e5826e039be1a61325f7be0` (blob `0b2056566effabfef572f4ae1a56b6db36a12343`). The corrected blob is `398cec1fcd9a39f9268ddff22b0472270e4ae262`.

## Qualified execution

Only `baseline02` and `candidate02` form the qualified comparison. Both ran on Mac2, host `b9c3396a-d75c-4700-870e-9cb7387c97ae`, using the same Swift compiler, source closure, driver, catalog, exact ordered inventory and expected values.

| Phase | Product assertions | Setup assertions | Compile / resources | Runtime / wrapper |
| --- | --- | --- | --- | --- |
| Original `baseline02` | 225 passed, 17 failed | 16 passed, 0 failed | 0 / 0 | 1 / 1 |
| Corrected `candidate02` | 242 passed, 0 failed | 16 passed, 0 failed | 0 / 0 | 0 / 0 |

Compiler and runtime diagnostic streams are empty in both qualified phases. The complete ordered inventory of 242 product identities and 16 setup identities is fixed independently of runtime output. The wrapper rejects missing, additional, reordered or inconsistent records, nonzero child exits, setup failures, and partial completion. Timeout handling preserves partial stdout/stderr and the failed step. Each native process group was observed absent after completion.

The 17 original failures comprise the getter and original wrapper value at the first two pages in four downloaded-search pipelines, plus the nonflat downloaded-search truth-table branch. All previously passing controls remain passing.

## Meaningful controls

Four real filtering/pagination pipelines combine author-name or book-title search with either original availability dispatch: managed offline filtering or the original archive hierarchy fallback. Disposable metadata contains 260 original author nodes, two original books per author, and 230 downloaded matches. The original operations produce ordered pages of 100, 200 and 230 authors. The exact original controller callback invokes `loadMoreAuthors` directly; this is a callback/value component, not a simulated visible button click. Exhaustion, query clearing, disabling downloaded filtering, original Combine reload/expand publications, and preservation of the original input hierarchy are checked.

Additional real pipeline controls cover exactly 100 matches, zero downloaded matches, no search matches, an ordinary author search without the download filter, and category mode. Favorites and history run through original `applyFilter`, `setBaseCategories`, `buildBookLookup`, and the original serial queue. The search task is awaited and the queue is drained with an observational no-op appended after original work.

The accessor contract also has a fixed eight-branch table, repeated with category mode to verify its existing author-mode guard. These controls seed cache size 80, filtered size 210, hierarchy size 260 and displayed count 100 only after original scheduled work has drained; they are explicitly separate from the real pipeline controls.

| Downloaded | Flat | Query | Total used by `hasMoreAuthors` | More authors |
| --- | --- | --- | --- | --- |
| false | false | nonempty | filtered 210 | true |
| false | false | empty | hierarchy 260 | true |
| false | true | nonempty | filtered 210, existing behavior | true |
| false | true | empty | hierarchy 260, existing behavior | true |
| true | false | nonempty | filtered 210 | true |
| true | false | empty | cache 80 | false |
| true | true | nonempty | cache 80, existing behavior | false |
| true | true | empty | cache 80, existing behavior | false |

The separate `totalAuthorCount` getter remains unchanged, including its existing query-first behavior in flat mode. The correction does not claim to redesign flat-mode pagination or accept the entire flat-mode UI.

## Original implementation and explicit boundaries

Thirteen whole original sources compile: PaginationLibrary, FilterLibrary, CategoryData, BooksData, LibraryBackendModels, AppMode, LibraryFilterMode, LibraryUpdate, StringInterner, String+Arabic, String+ArabicDigits, RandomAccessCollection+Insertion and SerialTaskQueue.

Thirty-five original members or fragments are extracted exactly from retained source snapshots. They include the real Library view-model fields and observers, availability dispatch, category assignment and lookup preparation; five complete DataManager filtering methods and its original root accessor; the original `removingHarakat` helper; and the original iOS wrapper assignments and load-more callback. Their original byte ranges and hashes are recorded. Reconstruction from the final runner reproduces all 38 generated Swift files across the qualified pair exactly.

The Library view-model receiver omits the full application/backend lifecycle. Catalog/download/favorites/history ports are explicit in-memory metadata. The original author hierarchy is prefilled; an unexpected database author build or backend installation lookup fails immediately. The original filtering methods, normalization, model objects, Combine publications, search task and serial queue execute. UIKit property/callback receivers observe the original prepared values without replacing their calculation. They do not mount UIKit, render cells, drive HID, or execute an iOS application lifecycle.

Actual `xcstringstool generate-symbols` and resource compilation use the unchanged original Library catalog. The qualified pair includes and rehashes the actual generated symbol and compiled resource bytes. A unique real bundle identifier isolates the original UserDefaults reads; its domain is empty before and after both runs. No real catalog, archive, download, SQLite database, library cache, original native campaign, full application build or release acceptance is claimed.

## Retained attempts outside the qualified pair

1. Local prepare-only work caught a duplicate extraction marker and a copied catalog trailing-newline mismatch before any native compilation. Both were corrected to the exact original source bytes. The preliminary draft and prepare receipts were retained.
2. Mac1 could not spawn the first read-only capacity observation (`Errno 35`). No test or namespace was created there. Mac2 was independently observed and admitted through the ordinary authorized route; no host or peer process was repaired, restarted or terminated.
3. `baseline01` executed 242 controls with 223 passing and 19 failing. Two fixed expectations incorrectly assumed the previous filtered-author count stayed 230 during favorites/history transitions. Original `applyFilter` sets `showOnlyDownloaded = false` before `isFlatMode = true`, so the synchronous original observer first refreshes all 260 matching authors. Only those two expectations were corrected to 260. This phase is oracle-unqualified and is not included in the accepted product comparison.
4. The first product staging script refused a replacement because the same ternary also appears in `loadMoreAuthors`. Its uniqueness assertion stopped before any source write. An orchestration mistake nevertheless dispatched `candidate01`, which ran unchanged original source and produced 225/17. That phase is explicitly unqualified and is not pooled with the accepted pair. The corrected staging uses the unique getter declaration, verifies a whole-file inverse and unchanged `loadMoreAuthors`, and checks successful GCP transfer plus the exact Mac-side postimage before dispatch. Candidate02's own admission repeats these checks against the retained baseline input.

The final runner is `d14352c06531f250da3a797c5d4b82cf7e4ed2be828686e1a2d9681040885c7e`; the fixed inventory is `63635e979a553106958cc22462c9364ce7e50a872e6289e247ad2ffac9b84bd6`. The corrected product SHA256 is `8ac55be439c3a0a11e4a96926f8f092ee527db036859d32ec363129dc9c3686d`.

## Evidence and review

`PAIR-QUALIFICATION.json` binds 42 original source snapshots to the Git base/candidate, all exact member ranges, all generated sources, the actual resource bytes, compiler and commands, complete expected inventories, raw counts and process completion. `RAW-EVIDENCE.tar.gz` contains 277 indexed raw files plus `RAW-FILE-INDEX.json`, including both qualified phases and the two unqualified native attempts. Its SHA256 is `24ede3a765068f401d3c30b48d6f6ae83d8e1359eac5dcde815c7a595366cf8c`.

Source ownership was allocated only after the parent joined current Asana, all-alias direct heartbeat sessions, actual-owner Git/index/physical checks and processes across 259 retained contexts. Permission and metadata exceptions remained protected; no missing or stale record was treated as a released scope. Parent allocation: Asana comment `1221171572989442`; root allocation receipt SHA256 `ba63d3409422bc9e9a74676559716a1df8cabdd061f990fc747c11529465d317`.
