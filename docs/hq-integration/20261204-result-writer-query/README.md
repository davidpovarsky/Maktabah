# Save the query captured by this ResultWriter

## Problem and correction

The original `OptionSearchVC.saveResults` action assigns its search field's query to a new `ResultWriter`. The writer owns that query and its result array. However, the first statement in the original `saveClicked` action rereads `OptionSearchVC.query`, a class-wide value updated by either search controller. A different search can therefore change the query attached to the saved results. A cleared global query can also prevent a valid writer from saving; a nonempty global query can let an empty writer pass its guard.

The sole product change uses `let query = self.query` in that first statement. The local capture still occurs at action entry. Every other byte of the original controller is preserved, including the empty-query guard, selected-folder lookup, name validation, search mode, mutable `nearDistance` lookup, original serialization call, error handling and dismissal request.

Base: `29b4205e105bec6a63832b4b59ed607902ff89b9`.
Branch: `otz/completion-result-writer-query-20261204`.
Product: `Source/Features/Bookmarks/macOS/ResultWriter.swift`.
Original SHA-256: `85c413c17032dd8b1175634623673a842d5ec728b375908858f15262bb0d426f`.
Candidate SHA-256: `4c48eae5e1d82f51884ed76fe867797aa83d5b9e9af716ffd6045b807351b93d`.

The actual original general/current-book search mounting and static-query setter were source-reviewed. The component below does not claim an executed multi-window application journey.

## Actual matched component results

| Phase | Product checks | Separate setup checks | Compiler / runtime / strict runner |
| --- | --- | --- | --- |
| Original `baseline02` | 47 pass, 12 fail | 10 pass, 0 fail | 0 / 1 / 1 |
| Corrected `candidate01` | 59 pass, 0 fail | 10 pass, 0 fail | 0 / 0 / 0 |

The 59 ordered names and literal expected values are unchanged. The ten setup rows are also identical. Exactly the twelve previously failing actual observations change. They cover captured versus global query payloads, cleared-global and empty-instance guards, two independent writers, selected-folder payloads, error/retry payloads and the query value retained across synchronous endpoint reentry. All ordinary guards, grouped result IDs, name trimming, mode/distance/folder values, error text, alert requests, preserved draft state and callback ordering remain valid.

Both phases used the same actual Mac2 host, Apple Swift 6.4 compiler, macOS 27.0 SDK, `arm64-apple-macos15.0` target, Swift 6 complete concurrency checking and one `nice 10`/`-j 1` compiler. The actual normalized command lines and recorded effective compiler environment match. Both original nib compilations succeeded. All compiler, nib and runtime stderr streams are empty. Both complete owned process groups ended naturally with no cleanup signals. System framework binaries were not separately hashed.

## What executed

Each phase compiles twelve whole original Swift files: the complete `ResultWriter`, search-result/value/backend models, archive/digit helpers, `GroupedResult`, `FolderNode`, `SearchMode` and `AppLogger`. Seven further original files are retained as exact member/resource/read-only references. The frozen runner is the twentieth input. Only the product input changes; all nineteen others are byte-identical.

The original `ResultWriter.xib` is compiled unchanged and loaded into twelve real original-controller subclasses. The original `viewDidLoad` executes, and the native save button dispatches the original `saveClicked` selector thirteen times. Real `NSOutlineView` selection/item identity is checked for three folder setups. All views remain unattached to windows; no activation or foreground gesture is used.

Nine exact original members/declarations supply the query setter, result projection, producer action, error keys, save-options value and full `saveSearchResults` serializer. Only two producer constructor expressions are reversibly substituted: the writer factory returns a real original-controller subclass, and a memory presentation endpoint records the original popover request. The serializer's original grouping, invalid-row filtering, duplicate-ID handling and options construction are retained.

The persistence endpoint is an explicit memory receiver that records complete original grouped payloads/options and can throw the literal `fixture insert refused` error. Folder presentation, search-model inputs, alerts and dismissal requests have declared boundary receivers. The original database/global initializer, engine, store and cloud paths are not constructed.

## Deliberate limits

Display/query-field and edited-name values are setup inputs. Original `viewDidAppear`, its detached folder-loading Task and `super.dismiss`/window closure are not executed. Unexpected appearance/progress/folder-creation routes fail fast, and their actual counters remain zero. The test therefore makes no displayed-query, mounted popover-close, native gesture, database durability, full application, SDK or general R5 acceptance claim. Alert keys are observed in the isolated component bundle, without a localization-UI claim.

The action-entry local `let` remains the source contract. The reentry case observes an immutable options value once the synchronous insertion endpoint has been reached; it does not invent an earlier AppKit reentry point. Live `nearDistance` behavior is intentionally unchanged.

## Preserved admission refusal

The earlier `baseline01` never launched a compiler or runtime. Its controller returned 75 during admission because an exact-root cwd observation contained PID 9357 with no identity in the preceding process snapshot. That historical process identity remains unknown. A separately captured read-only observation demonstrated that `lsof`, when launched from the private component root, lists itself as the only matching cwd process. A neutral-parent-cwd observation found no private-root processes, and the earlier PIDs were absent.

Root review authorized the second baseline with the controller, fixture, product and all admission checks byte-identical. Only the outer invocation cwd was made explicit as `/Users/m1/builds`; the actual runner still executes in its private root/session. The refusal's six raw files and seven-member archive remain preserved, together with the reconciliation report. No guard was weakened, unknown PID excluded or test result inferred from the refusal.

## Evidence and reproducibility

`PAIR-QUALIFICATION.json` records the qualified pair, all twelve changed rows, exact source inverse, 38 actual-owner Git/current-product joins, reconstructed literal expected values and the explicit boundaries. `RAW-INDEX.json` indexes 96 immutable raw files; `RAW-EVIDENCE.tar.gz` contains those files plus the index. They include forty input snapshots, four reconstructed generated bodies, eighteen original member entries, command streams, real nib output, runtime rows and per-phase admission/terminal receipts.

The original executables and private compiler caches remain on the native host. Direct native executable hashes are recorded; the raw archive transports source/control/resource receipts rather than the executables. The first oversized archive-transfer response was truncated after successful packaging; bounded read-only chunks recovered the existing archive with exact SHA-256 verification. No producer was replayed for transport recovery.

`qualify_pair.py` only reads retained evidence and Git/source identities. Its sole loaded legacy AST node is the existing pure `function` extractor; no legacy test module, producer, database or native runner is executed. The two dispatch scripts preserve the exact native caller provenance. Re-running native controls requires an independently authorized host/resource/ownership decision; this publication does not reserve a native lane.

The qualified baseline and candidate are final. No further native run is needed for this leaf. Original owner campaigns and protected caller/storage files remain outside the change.
