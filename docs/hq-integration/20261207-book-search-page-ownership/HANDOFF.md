# Original book-search page ownership

Product `76d6c10a11d34a42c3d4dcf58e698e75346b2443`, direct parent `552ec1d1caed70ea122f296eeb25d570a5d50602`. Branch `otz/search-book-page-ownership-9227dcfc`.
Task [R03](https://app.asana.com/0/0/1219602829324283), related [Search](https://app.asana.com/0/0/1220546245946205).
Ownership discussion: Asana comment `1221237292704568`. Agent `agent-b29c2b753ef0482c98d6d982a51a0b32`, run `chat-5a0d81d1cb9b451da1f37a328f99dfcb`, parent conversation `conv-9227dcfc3ed74da0baa2c7a3511287d1`.

## Active failure and repair

`iOSReaderBottomToolbarView` presents the original `iOSBookSearchView`, which binds its original `SearchViewModel` inputs and calls `loadNextBackendPage` directly. After query A committed cursor 100, editing to B without submitting dispatched B at offset 100 and appended it to A. Book identity, mode, near-distance and original provider options shared this missing lifecycle boundary. A held old page and an A-to-B-to-A input sequence also retained old authority.

The minimal two-file repair hooks actual changed generic-backend inputs into the existing `stopSearch`/generation mechanism. It removes only their reusable continuation while retaining committed rows and source counts. Equal-value assignments remain inert. The original native Maktabah scanner does not use this new generic-backend invalidation.

Every fresh generic submission cancels its prior page owner and resets the prior cursor before requesting offset zero. This also fixes a failed new initial request retaining an old continuation, and a same-input fresh submission inheriting an old page spinner. The original scope resolver, request encoding, provider, hit mapper, ledger and pagination implementation remain unchanged.

Page completion cleanup is qualified by the captured generation and runs in `defer`, including `CancellationError`. The active settings library update calls the original `BackendCoordinator.withExclusiveResourceUpdate`, which cancels in-flight provider children without changing each book-search model generation. The original coordinator methods reproduce that current-owner cancellation; the repair releases loading while preserving committed rows/cursor, and cannot clear a newer page owner.

## Executed evidence

All runs used the installed Apple Swift 6.4 compiler, Swift 6 complete strict concurrency and warnings-as-errors. Compile and runtime stderr are empty. Native provider and SwiftUI UI behavior are not claimed by these component controls.

| Run | Immutable source | Executed cases | Result |
|---|---|---:|---|
| native01-baseline | `552ec1d1` | 11 / 72 assertions | 3 pass, 8 fail |
| native02-baseline-fresh-initial | `552ec1d1` | Only one added case / 7 assertions | Fail |
| native03-baseline-active-page | `552ec1d1` | Only one added case / 6 assertions | Fail |
| native04-fixed | `76d6c10a` | 13 / 87 assertions | All pass |

The two additional baseline runs executed only their new case. None repeated the original eleven. The final full run uses the exact same complete controls file as native03; its only changed compiled inputs are the two product files. All three original failing runs remain intact. The union of baseline cases is 13 (3 pass, 10 fail), not a single 13-case baseline run.

The harness compiles complete original SearchViewModel, Search+Execution, SearchMode and OriginalSearchPageLedger files, plus verbatim original request/options/pagination declarations, scope resolver and coordinator search/perform/resource-update methods. A controlled provider, catalogue fixture, row DTO mapper and native scanner ports define the boundary. Fixture records are never production catalogue or source authority.

`SOURCE_BINDINGS.json` records every full Git blob and declaration hash. `captured-inputs.tar.gz` preserves all four original/source/compiled/control-source captures; each extracted member was read back and byte-compared. Native01's original runner text was reconstructed by reversing only the recorded case-selection addition, and accepted only after matching its original recorded SHA-256. No source receipts were overwritten.

## Scope, acceptance and next step

Both modified paths are existing upstream-owned integration seams. Current upstream HEAD `4203de5fd77beb119e5826e039be1a61325f7be0` and both exact upstream blobs were verified. The local partial graph cannot resolve merge-base because it lacks parent `eac633bc469859573fdaaf7029d0a6ae68c21817`; no merge or upstream sync is performed or claimed. `PROVENANCE.json` preserves that limitation. The unavoidable changes are small property lifecycle hooks and existing generic-page ownership cleanup; there is no new search engine, request model, storage layer, reader UI, shared model or CI modification.

The prior accepted cold-search, warm-book, SQLite and A2UI suites were not rerun. Their original receipts remain attributed to their original source and scope; this report does not relabel them as executions on `76d6c10a`. Original search_toc identity resolution and provider scope contracts are unchanged.

Root independently reviewed the two product files and recorded SOURCE_REVIEW_CLEAR in R03 Asana comment 1221238387160603 at 2026-12-07T14:32:48.250Z. The exact comment was read back and preserved in INDEPENDENT_REVIEW.json. Full original app/iPad/iPhone interaction, native provider execution, search UI/highlight and distribution gates remain open. Keep R03 and its parent Search task open. The next native acceptance should edit a book-search query/options between committed pages, receive a delayed old page, start a fresh identical query during an active page, and retry after a failed new first page.

Raw evidence is on Mac1 under `/Users/m1/builds/otz-search-book-page-ownership-9227dcfc/`. Each compiler phase and this metadata phase passed the original manager workspace lock, actual peer-lease check and 4-GiB OS margin. No cleanup, pin change, cache deletion or capacity threshold change occurred. Binary products/module caches remain in their owned terminal attempt directories. Encrypted archive custody passed once: 46 members, 244,709 bytes, SHA-256 bddff617b5bdff873cd9c4cc47fe5d17386fe3381eb3d35bd427923292af7850. The original archive-object helper put/readback and get to a fresh path returned zero; every restored member was byte-verified. See ARCHIVE_RESULT.json and ARCHIVE_MANIFEST.json. The immutable object captures acceptance8043 and product76d; this later custody-only documentation does not change those tested inputs. No retry was performed and this success does not unblock other reported quota failures.
