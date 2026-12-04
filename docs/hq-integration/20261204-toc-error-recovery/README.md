# TOC structure selection clears a recovered error

## Product change

The original `BookTOCViewModel.selectStructure(id:)` caught an identity-conversion error and set both failure properties. A later successful selection rebuilt the original tree, point ranges, ID cache and navigation items, but left the old error in place. The current iOS TOC keeps its structure picker above its failure presentation, so this model state can keep the failure presentation selected after successful conversion. The existing system-menu structure command reaches the same method.

The two added statements clear `loadFailure` and set `loadingStatus = .loaded` after successful conversion and cache publication, before the existing `onStructureChanged` callback. The guards, catch, selected ID, conversion, ordering, ranges, cache, callback sequence, loading boolean, loader, cancellation and cleanup bodies are otherwise byte-for-byte unchanged.

Sole product: `Source/Features/Reader/ViewModel/BookTOCViewModel.swift`.
Base: `dbe965f7048db81ff3aea7448f3da0decdcd2439`.
Allocation: Asana task [1219850068707719](https://app.asana.com/0/0/1219850068707719), comment `1221164643326084`.

The maintained upstream file at `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0` has no `selectStructure` method. This corrects the existing downstream method in that original file; it is not an upstream backport.

## Actual qualified pair

| Phase | Passed | Failed | Compile | Child | Strict wrapper |
| --- | ---: | ---: | ---: | ---: | ---: |
| Unchanged original, baseline01 | 104 | 21 | 0 | 1 | 1 |
| Two-line candidate, candidate01 | 125 | 0 | 0 | 0 | 0 |

Both phases executed the same 125 uniquely named checks in the same order, on the same Mac1 host with the same Swift compiler, runner, driver, declared boundaries and original dependency bytes. The 21 original failures are exactly stale error/loaded-state checks at successful retry and successful empty selection, including what the original callback observes. All tree, cache, stored-row, guard and callback-count controls already passed on the original.

The driver creates a new disposable identity database through the complete original registry and shared-database implementation. A second original SQLiteDatabase connection temporarily renames only that fixture's identity table. The original registry throws the recorded SQLite error `no such table: qualified_identities`, and the original model's catch publishes failure. Restoring the same table allows the original conversion to succeed. No error state is assigned by the fixture.

Checks cover all three actual BackendID enum values: otzaria, sefaria and sefariaEmbedded. These are model/identity controls; no provider transport or search engine runs. They verify:

- Failed selection retains the prior selected ID, original node instances, ranges and ID cache, without a structure callback.
- Unknown IDs and the already-selected ID keep their original no-op behavior, including while failure is present.
- Successful retry publishes qualified locators, original leaf ordering and indices, retires old cache entries, and makes coherent data and healthy loaded state visible to the existing callback.
- A later ordinary switch reuses original IDs, and successful empty selection publishes an empty loaded structure without allocating identity rows.
- Loading callbacks and the loading boolean remain untouched; original cleanup still returns the model to idle.

There were no setup errors or compile/runtime stderr diagnostics in either phase. The original registry was quiescent, shared storage remained active, mutation/persisted generations stayed 0/0, and the isolated defaults suite had no owned values before or after cleanup.

## Exact compilation boundary

Sixteen original source inputs are retained. Fifteen compile as complete files, including the whole BookTOCViewModel, TOC/navigation models, LegacyIdentityRegistry, LegacyIdentitySharedDatabase, SQLiteDatabase and storage error/lease definitions. Only the original `String.removingHarakat` member is extracted from the larger unrelated UI/font cleaning utility. Two current caller files are retained as source references only.

The registry singleton has an exact reversible substitution to a newly named UserDefaults suite. An appended test-only observation waits behind the original persistence queue and reads its original private state; it does not replace, cancel or force persistence. BackendCoordinator, BookConnection/TOCLoaderRefCount and the unused compressed-column decompression endpoint are explicit fail-fast declarations. They are never called.

This is an actual Apple Foundation/Observation/SQLite component. The iOS picker and system-menu consequences are established from their current source. There is no mounted UI, focus, field editor, full App, live provider, user database, engine-corpus, Native116, Study22, device, release or performance acceptance claim. Prior accepted suites were not replayed.

## Evidence and preservation

`PAIR-QUALIFICATION.json` joins all 106 raw files, 36 retained source/reference snapshots, every generated compilation input, actual 125-case rows, strict exit codes, and whole-file inverse. The compiler SHA256 is `84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7`; actual SQLite reports 3.54.0.

`DARWIN-RAW.tar.gz` contains the exact raw pair, inputs, generated source, real disposable SQLite file families, transfer/admission/terminal receipts and the exact runner used in each phase. The executable binaries and module caches remain in the isolated native namespace; their binary hashes are recorded in COLLECTION.json. The archive's RAW-FILE-INDEX.json verifies every included raw file.

One intervening read-only Sentinel process request failed to spawn with Errno35 after baseline had already finished. Nothing ran in that request. Its response is retained separately. The pinned SSH route recovered the existing baseline and ran the first candidate after a fresh actual resource check. No native job, agent or peer process was restarted or terminated.

Reproduce only in a new isolated Apple component namespace, after current resource/owner checks:

```sh
python3 Tests/HQ/reader/TOCErrorRecoveryControls.py \
  --repo /absolute/isolated/source \
  --out /absolute/new/output
```

The output directory and fixture database must be new. The runner gates success on compiler exit, child exit, nonempty unique checks, zero failures/setup errors and unchanged source inputs.
