# Preserve replacement search batches when an old timer is cancelled

The original legacy search-result buffer ignored a cancelled sleep and always called `flush()`. A cancelled old timer could therefore empty a newly appended batch and cancel its replacement timer. There was also a separate window after a successful sleep but before the timer acquired the buffer lock.

This change is limited to `Source/Features/Search/Models/SearchResultBuffer.swift`. A cancelled sleep returns immediately. Timer drains check cancellation inside the existing `Mutex`, before touching the stored timer or items. The public zero-argument `flush()` delegates without that check, so explicit completion still drains even when its caller is already cancelled. The existing drain body, callbacks outside the lock, thresholds, minimum interval, item order and lifetime policy are preserved.

## Qualified original-source pair

| Evidence | Original baseline01 | Candidate01 |
|---|---:|---:|
| Product controls | 43 pass / 8 fail | 51 pass / 0 fail |
| Separate qualification controls | 16 pass / 0 fail | 16 pass / 0 fail |
| Actual retained Task handles joined | 14 / 14 | 14 / 14 |
| Compiler exit | 0 | 0 |
| Runtime / strict wrapper / outer exit | 1 / 1 / 1 | 0 / 0 / 0 |
| Remaining owned process-group members | 0 | 0 |

Both phases ran on the same Apple host and exact Swift compiler, SDK, Python, effective environment and normalized commands. The 67 ordered names and expected values are identical. Exactly eight observations changed: in each of the cancelled-sleep and successful-sleep-before-lock cases, the old task no longer publishes the replacement batch, empties its pending items, cancels its timer or drops that timer. The remaining 59 observations are unchanged.

The original public flush from an actually cancelled caller, ordinary timer delivery, batch threshold, actual minimum-interval window, duplicate preservation, original item values/order, reentrant callback and started-timer lifetime all pass in both phases. This is a correctness component; the recorded run times are not performance acceptance.

## Original code and explicit test boundaries

The focused runner compiles six complete original Swift files plus one fixture driver. No original method is extracted. The two complete helper versions receive the same reversible scheduling observations immediately before original sleep and before the original drain lock, plus read-only accessors. The full inverse of each compiled helper is verified. The real original `Task.sleep`, clock, `Mutex`, value models and callbacks execute.

Process-local gates establish the two cancellation windows without changing the original timer, clock or lock. The first witness establishes cancellation before or while the original sleep; it does not prove that the task was already suspended. The second witness records a successful sleep and then cancellation before the drain lock. The minimum-interval qualification occurs after the second append, so an intervening scheduler pause cannot silently invalidate that control.

Only integer task hashes are copied inside `withUnsafeCurrentTask`; no unsafe task handle escapes its closure. Correspondence to retained real Task handles and distinctness of their actual hashes are runtime qualifications. All 14 handles are joined in each phase. The original weak capture and strong reference after the task starts remain unchanged.

The only ancillary UI namespace is fail-fast and unexecuted. This pair does not execute the application, search engines, database, clipboard, corpus campaign or UI. It does not establish cross-thread callback ordering or application responsiveness. Historical native/application receipts remain attributed to their original whole-source tuples after this helper changes.

## Retained evidence

`PAIR-QUALIFICATION.json` contains the exact ordered control inventory, actual phase exits, source identities, independent source/probe inverses, normalized compiler/environment identities and all eight changed observations. `BUFFER-RAW-EVIDENCE.tar.gz` contains 62 exact raw source, runner, driver, input, output, process/admission and result files plus their index. All 63 members were independently matched to the mirrored files. The two generated native executables remain on the original host with their exact hashes and sizes recorded; module caches are not included.

Compiler and runtime stderr are empty in both phases. The compiler-version command writes the same 30 bytes, `swift-driver version: 1.168.6 `, to stderr; these bytes are retained. There were no setup failures, gate timeouts, cleanup signals or orphaned component processes in either native phase.

The earlier frozen runner revision was never executed. Before the first native phase, the minimum-window qualification was moved from immediately before to immediately after append602, preserving the complete ordered inventory and expected values. `PREPARATION.json` retains that source-only revision history. No native rerun was used to adjust an oracle.

The original caller is `LibraryDataManager.makeSearchEngineCallbacks` in the legacy table-search path. It appends genuine `SearchResultItem` values and explicitly flushes on completion. Original Otzaria/generic-backend routes return earlier and remain untouched. Upstream and owner/source provenance are recorded in `PROVENANCE.json`; the current application integration remains the parent agent's responsibility.

## Primary contract references

- [Swift structured-concurrency proposal: task cancellation and task identity](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0304-structured-concurrency.md)
- [Apple: UnsafeCurrentTask lifetime restrictions](https://developer.apple.com/documentation/swift/unsafecurrenttask)
- [Original maintained helper at the observed upstream revision](https://github.com/bismillah-100/Maktabah/blob/4203de5fd77beb119e5826e039be1a61325f7be0/Source/Features/Search/Models/SearchResultBuffer.swift)

No source outside the allocated helper is changed by this leaf. The test and evidence files are new and isolated.
