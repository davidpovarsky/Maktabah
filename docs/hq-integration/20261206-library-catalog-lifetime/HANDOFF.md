# Native library catalog publication stays with its original load

## Result and scope

The native LibraryDataManager path could publish an old catalog and old download metadata after reset, reload, or a backend change. The actual owner/state methods reproduced nine failures. The same sixteen native boundary cases now pass: 7 PASS / 9 FAIL before, 16 PASS / 0 FAIL after.

This is an isolated next-wave handoff above b8e7daf60dbf54bc620ca948316f1d64b7c05531. It does not modify the frozen first application consumer. The evidence accepts the original native catalog owner's in-memory lifecycle with declared data boundaries, not SQL, a real catalog/download provider, UI, simulator, full-app behavior or full-scale performance.

## Source and ownership

- Mac2 checkout: /Users/m1/builds/otz-integration-library-catalog-lifetime-82e3b3e5/source
- Branch: otz/integration-library-catalog-lifetime-82e3b3e5
- Parent: b8e7daf60dbf54bc620ca948316f1d64b7c05531
- Sole product file: Source/Features/Library/Database/LibraryDataManager.swift
- Before: 45,333 bytes, SHA256 05653a3a9e7f86bd0825f65961afe39f8e34d54e5ff137317d14504b788dfa17
- After: 47,964 bytes, SHA256 047687d9a927aa96307ad11ffaa79c461fc2567c35ff0525e69a160377639ef0
- All 43,238 bytes outside the three changed blocks are unchanged: SHA256 eff78b48eef141a4fa76a2ad240d9e2b2dcd95c2f4bc528fe3f97d10eaee3e2b.
- PRODUCT-INVERSE.json proves complete byte-for-byte restoration of the prior product with the three inverse replacements.

The current user/root explicitly assigned this next-wave file and authorized a bounded fix after a real baseline. No policy, signing record, SDK, engine, CI acceptance gate or owner registry was changed.

## Causal failure

The original loadData already captured the requested backend/generation and a private loadGeneration. Its generic branch used those identities before publishing. In the native branch, however, it awaited performDataLoad and checked the loadGeneration only afterward, while setting final identity tags.

performDataLoad had already replaced allRootCategories, categoryMap and booksById without that guard. After a second await for download metadata, it also set isDataLoaded=true without checking ownership. The metadata helper could write old filename/size entries into a newly accepted book object with the same integer ID.

The baseline showed concrete mixed state: loadedBackendID was Sefaria while booksById contained the old native-A book. After metadata suspension, the newly accepted generic-current book received native-A.zst. Reset could leave an empty catalog marked as loaded. A same-source reload could similarly be overwritten by the older completion.

The source path is real: the original backend publication and notification reach LibraryViewModel.refreshLibrary, which invokes resetState and reloadAllData. The test also covers the interval after synchronous coordinator publication but before its asynchronous observer is delivered, and the original same-backend observeResourceWitness generation change.

## Product change

The fix carries the existing loadGeneration, requestedBackend and requestedBackendGeneration through the native load and metadata helpers.

At each native publication point, the source/cancellation predicate and write occur in the same MainActor turn. The existing Mutex then checks loadGeneration before changing shared state. This prevents both a coordinator change between source check and publication, and a reset/reload from another caller before acquiring the state lock.

The three changed blocks are:

1. The native call and its final identity/owner cleanup. Tags are published only for the current source; cleanup still applies only to the captured loadGeneration and cannot clear a successor.
2. Native catalog publication and loaded-state completion, plus one private MainActor predicate. Cache kickoff occurs only after a still-owned completion.
3. Download metadata publication after its original await, using the same source and load identities.

The predicate reads Task cancellation and the coordinator only; it does not lock state. Calling it from final cleanup while the state Mutex is held therefore does not introduce recursive locking.

The generic load branch, actual detached database fetch, original download cache/network call, locks, resetState, reloadAllData and public interfaces remain unchanged. Fetching remains asynchronous. The short source check and in-memory publication are serialized on MainActor; no app-scale performance acceptance is inferred.

The original distinction between cancelling a waiting caller and cancelling the shared loadingTask is preserved. Cancelling only the waiter does not discard a valid shared load. Native fetch failure stays unloaded, while metadata failure remains best-effort.

## Native runs

| Phase | Job | UTC time on 2026-12-06 | Compile / native process / driver | Cases |
| --- | --- | --- | --- | --- |
| Baseline01 | job_5960df6c9d0d | 02:10:45.060312–02:10:49.785706 | 0 / 0 / 1 | 7 PASS, 9 FAIL, 0 NOT_RUN |
| Candidate01 | job_239b2180052d | 02:12:50.886153–02:12:55.741231 | 0 / 0 / 0 | 16 PASS, 0 FAIL, 0 NOT_RUN |

Both runs used the same driver, fixture, cases, expectations and original non-product inputs. There were no fixture compilation/runtime failures and no repeated v40, Rust, SQLite, SDK, simulator or app tests.

- Swift: Apple Swift 6.4, swiftlang-6.4.0.34.1, clang-2100.3.34.1
- Target: arm64-apple-macosx27.0.0
- Local DEVELOPER_DIR: /Applications/Xcode.app/Contents/Developer
- Flags: -swift-version 6 -strict-concurrency=complete -warnings-as-errors -parse-as-library
- Baseline binary SHA256: 837611b092506bc86ef59d01deae3063ab1728fc902b747fbf2caa27047a5aff
- Candidate binary SHA256: b35138bf3026e1e8f4fe025efe283610d2133fc6cc6489a73832edf541aa7d29

Exact argv, actual output, source copies and hashes, binaries, child process IDs, admissions and closed leases are retained in RAW.tar.gz and selected receipts next to this handoff.

## Unchanged sixteen-case matrix

| Case | Baseline | Candidate |
| --- | --- | --- |
| Current native catalog and metadata | PASS | PASS |
| Current Sefaria Legacy catalog | PASS | PASS |
| Current Sefaria Embedded catalog | PASS | PASS |
| Already loaded native catalog reused | PASS | PASS |
| Reset before native fetch returns | FAIL | PASS |
| New Legacy survives old native fetch | FAIL | PASS |
| New Embedded survives old native fetch | FAIL | PASS |
| Same-source reload survives old fetch | FAIL | PASS |
| Cancelled waiter preserves shared owner | PASS | PASS |
| Reset before native metadata returns | FAIL | PASS |
| New generic survives old native metadata | FAIL | PASS |
| Same-source reload survives old metadata | FAIL | PASS |
| Backend publication before fetch return and before observer | FAIL | PASS |
| Same-backend resource generation before metadata return | FAIL | PASS |
| Current native fetch failure stays unloaded | PASS | PASS |
| Current metadata failure remains best-effort | PASS | PASS |

State assertions use actual original Mutex-backed state and mutations. They check current book source markers, filenames, category/root IDs, loaded/source tags, generation, owner cleanup, dispatch count, and preservation of a newer accepted snapshot. Owned async holds are drained. Shared integer book IDs are intentional so an old metadata entry cannot hide behind different IDs.

## What is compiled and what is a boundary

Compiled verbatim:

- The original LibraryDataManager state, getters and private initializer.
- loadData, reloadAllData, resetState, native performDataLoad and download metadata publication, plus the relevant original category helpers and data result type.
- The actual committed coordinator publication statements.
- Original ResourceWitness and observeResourceWitness.
- Original neutral backend data models.

The original database-fetch method is retained as a source witness, including its detached-task value. Its async return is a controlled fixture boundary and it is not compiled/executed as a real SQL fetch. This deliberately allows the old await to finish after cancellation, reproducing the original owner's missing publication fences.

Generic adapter/provider loading and download-index acquisition are explicit async boundaries. Presentation data types and the integration-cache side effect are also declared boundaries. No actual database, corpus, network, download, filesystem mutation or production provider is used by these controls. LibraryViewModel/observer source is retained for the real caller relationship; this is not execution of UIKit or the complete transition transaction.

The historical generic publication branch is unchanged. These sixteen controls include its normal paths and its ability to survive an old native completion, but do not claim to close every generic-provider lifecycle scenario.

## Test identities and independent review

- LibraryCatalogLifetimeFixtures.swift: 6,660 bytes, SHA256 85987dccc6a3ba460ff6752605c7da0400a1b09a6db20cff3883611b0903470b
- LibraryCatalogLifetimeControls.swift: 12,908 bytes, SHA256 fff913f9ef48b78c9d9fcf90d9c04ec9031aea65657c30c9acfe1390d80bf043
- LibraryCatalogLifetimeTests.py: SHA256 15746d5e438db3ff96ec66d5a036c5f7b6ebfb580b1fe82268e93d5dccba92cf

Reader/System independently read the actual 047687d9 delta against b8e7. SOURCE REVIEW CLEAR: source checks and writes share the MainActor turn; the Mutex checks the load epoch; the helper cannot recursively lock; cleanup cannot clear a successor. The reviewer did not rerun sixteen cases or grant SQL/provider/app acceptance. See INDEPENDENT-REVIEW.json.

## Storage and continuity

All work occurred directly on Mac2. Each native phase used the unchanged mac-storage plan, workspace lock, atomic 512 MiB lease, fresh live-peer accounting and shared 4 GiB margin. Baseline admission saw 26,777,333,760 bytes free and the actual 2 GiB Hanlin lease; candidate saw 24,677,306,368 bytes free and that same live lease. Both Core leases closed after their actual child exited. Source preparation and publication use 64 MiB each.

Both original retention markers protect the owned root. Baseline, candidate, exact source, binaries and module cache remain. The compact raw archive is verified member by member after writing. Existing corpora, SDK workspaces, source consumers and foreign jobs were untouched.

Use a normal reviewed next-wave intake with matching pre/post images. The regression project remains open pending actual integrated application acceptance.
