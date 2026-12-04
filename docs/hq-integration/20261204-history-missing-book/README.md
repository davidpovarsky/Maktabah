# History: stop retrying an entry that the catalog refused

## Product change

Base: `0a17860d7d27819bc0787024baf5d40d08a01c93`. Branch: `otz/completion-history-missing-book-20261204`.

The sole product change adds one existence guard in the original `HistoryViewModel.updateLastContentId(_:for:)`, immediately after its original `addBookToHistory` call. If that call returns without an entry, the position update now returns too. Successful creation still follows the original recursive update, including its two original upsert/upload requests. Existing-entry behavior, timestamps, record IDs, history order, qualified-locator overloads, storage and UI functions are unchanged. The complete file is byte-identical to the base after removing the one added line.

The original catalog check can refuse a missing book or unavailable/failed catalog lookup. Original current callers include ReaderViewModel's non-backend-locator content-state route and OtzariaNavigationAdapter's opening route; neither guarantees an entry was created. This is a source-derived reachable API defect. No current mounted-application crash was observed. Maintained upstream `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0` still has the same recursive branch (blob `5c7680317043bffd34341eee35c935df5a0f078d`). Its separate unchanged-position optimization is outside this change.

## Actual bounded Apple result

Both phases ran on the same Mac1 with the same Swift 6.4 compiler, strict Swift 6 concurrency checking, `-j 1`, and private source/cache/output directories. No package resolution, simulator, application, foreground window, database or network service ran.

| Phase | Actual checks executed | Pass | Fail | Child outcomes |
| --- | ---: | ---: | ---: | --- |
| Original baseline01 | 120 | 114 | 6 | Five ordinary modes returned 0; three missing modes reached the explicit test-only catalog budget and exited 86 |
| One-line candidate01 | 141 | 141 | 0 | All eight modes returned 0 |

The candidate executes the same 120 named baseline checks, plus 21 retry checks that become reachable once the first missing-book call returns. Those 21 checks were **not executed by the original baseline**. There is no claim of a 141-check baseline.

For each original missing mode, the real original method made eight calls into the catalog receiver, all returning a configured false result until the final receiver observation. At that budget boundary, the fixture records the lookup IDs/responses, the actual unchanged state and request counts, two failed assertions (return and one lookup), then exits 86. This is a declared fixture termination, not a product stack overflow, signal, timeout or application crash. The retry mode explicitly records its unexecuted continuation. No failure is fabricated for an assertion that never ran.

The candidate returns after the first false lookup, preserving entries and order with zero upsert/order-save/upload/reload/notification requests. After catalog availability is restored, a second call through the same original API creates and updates the entry normally.

### Eight modes

- Missing book with empty history.
- Missing book with an unrelated favorite and an existing order entry; all prior state is retained.
- Missing book followed by catalog availability and a successful same-API retry.
- Valid first addition, retaining two upserts/uploads and original order deduplication.
- Valid addition with the original 50-entry order limit.
- Existing entry with changed content and an unavailable catalog; no catalog lookup occurs.
- Existing entry with unchanged content; the current source's original write/timestamp behavior is preserved.
- Existing entry with a missing CloudKit record ID; the original default-ID behavior is preserved.

Both phases have empty compile stdout/stderr and child stdout/stderr. All 102 raw files were transferred and SHA-256 verified. Both native wrappers observed no remaining process in their own namespace.

## What is original, and what is a fixture

The compiler receives eight complete, unchanged-in-place production files:

1. History+Core.swift (only the allocated candidate guard differs).
2. ReadingEntry.swift.
3. BooksData.swift.
4. LibraryBackendModels.swift.
5. String+Arabic.swift.
6. String+ArabicDigits.swift.
7. StringInterner.swift.
8. AppLogger.swift.

Three more original files are retained as extraction/provenance inputs. Five relevant property declarations are copied verbatim from HistoryViewModel into a declared test receiver; its MainActor isolation matches the original ViewModelBase. The receiver does **not** execute the production HistoryViewModel initializer, its observers or database setup. The one `String.removingHarakat` member is extracted verbatim from the original text utility, preserving the original normalizer dependencies without bringing in unrelated UI utilities.

The catalog, database, CloudKit and UI ports are explicit memory-only boundaries. Database and upload arrays record requests made by the original extension; they do not claim asynchronous completion, actual durable writes, CloudKit delivery or notification/UI rendering. Never-called deletion, transaction and qualified-locator ports fail fast. The whole original extension is compiled, but only the declared entry/position paths are exercised. No real user files, preferences or library records are opened.

## Reproduce and inspect

The new runner is `Tests/HQ/history/history_missing_book_controls.py`:

```sh
python3 Tests/HQ/history/history_missing_book_controls.py \
  --repo /path/to/exact/source \
  --output /path/to/new-owned-output \
  --swiftc /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc
```

Every attempt must use a new output directory. A candidate succeeds only when compilation and every child exit are zero, all declared modes run, no timeout/setup error occurs, inputs remain unchanged and no declared continuation remains unexecuted. The expected original bounded failure keeps a nonzero wrapper result.

`DARWIN-RAW.tar.gz` contains exact original inputs, generated compiler inputs, per-mode records, complete results, wrapper exits, transfers, fresh capacity observations and after-process records. Its `RAW-FILE-INDEX.json` also appears separately and binds every archived data file. `PAIR-QUALIFICATION.json` records the exact source/runner/generated-input join, common-check comparison, newly reachable controls and honest boundaries. `SOURCE-PROVENANCE.json` binds the production dependency closure and current caller sources to Git blobs.

## Ownership and acceptance

Root allocation is Asana story `1221163146387963` on Reader task `1219848733895424`. Before allocation, an owner-aware 185-root HEAD/index/physical/process scan found 21 physical copies of the exact preimage, joined with current Asana, explicit original handbacks, sibling clearance and 174 direct Heartbeat session records. Eighteen historical metadata, absent-target and broad stripped-projection exceptions were preserved and explicitly reconciled; they were not treated as vacancy. Root retained the source ownership decision.

This packet establishes a bounded original-method/model regression and its one-line correction. Real database/CloudKit, mounted UI, full App/native campaigns, physical devices, SDK composition and release gates remain with their original owners. Existing accepted cohorts were not rerun.
