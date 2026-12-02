# Fail-closed storage locking repair plan

Status: design and source review only. No product edit, compiler invocation, test run, Mac dispatch, or cleanup was performed for this plan. Root allocates writers and executes Apple verification. The Library worker remains the sole owner of ITorahSharedContainer.swift and its migration journal.

## 1. Evidence and exact source scope

The frozen source baseline is c155e91ebc164a2fa1cc962bbef483f7d1a19999. A fresh exact-Git scan confirms 25 ITorahStorageLock call sites in 8 Source files: 22 withLock and 3 tryWithLock. Seven files are callers outside the Library-owned storage file. The companion LOCK-REPAIR-SOURCE-MAP.json records whole-file SHA-256, byte counts, every original call line, and the exact R2 comparison.

The original complete storage file is 48,076 bytes / SHA-256 27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390. Its lock enum is 2,693 bytes / SHA-256 1b67ecc46ad9097813cad0ec08b35d20b099cc829eb7efb7b9cbb04eafab02eb. The original diagnosis is preserved at commit 9cd6e1d5e853317c498364fd1751290e91d4933f, docs/hq-integration/otz-pro02-library-20261201/migration-interruption/LOCK-CALLGRAPH.md.

Root reported the actual Darwin baseline from job_cb49dd4536c3, 2026-12-01 22:32:34–22:32:55 UTC: exit 10, OBSERVED_ORIGINAL_RED; all 9 positive/refusal controls valid. Both actual path faults (errno 20 and 21) ran the original withLock body; tryWithLock refused. Same-name refusal/release behaved correctly. An independent database-mutation name acquired while the migration holder remained alive. RESULT.json was 22,008 bytes / SHA-256 040fc369ed1e3481a1b0ee52b038be9de14f7e71bb24ea92113991973628136b. This report attributes that execution to root; this worker did not dispatch it.

The packet at commit a40f636dd4da6577d95ca1f54712e43d8b4e7d26 remains immutable. Its 29,118-byte archive SHA-256 is 003ae35e94b74880b387602e98af973db1e848115a7dc1e6362f36f18f0a0efd. No historical result is relabeled as successor acceptance.

Migration line references below use separately reviewed 13944a1d004d1cf19d2402660dabf3ec84a2617f, complete file SHA-256 a7c8f41542589c8179b2ae85dda9ec167c82b521bca0b7c937ec0bef0e4207bb. That revision's pending-record retirement and same-root findings have their own Library follow-up. This plan must be applied to the Library owner's eventual successor, with fresh source binding; it is not permission to overwrite that work.

## 2. API decision

Change the existing blocking signature in place:

    static func withLock<T>(name: String, block: () throws -> T) throws -> T
    static func tryWithLock<T>(name: String, block: () throws -> T) throws -> T?

The first signature changes from rethrows to throws. The second retains its public shape. Keep synchronous closures, existing lock names and lock directory, and the existing per-name nonrecursive NSLock map.

| Choice | Consequence | Decision |
| --- | --- | --- |
| Existing withLock becomes throws | Every existing call receives the checked implementation; nonthrowing callers are compiler-visible; existing throwing callers already use try. | Recommended. |
| Add withCheckedLock while retaining the old implementation | Unmigrated calls can still execute without a file lock. A grep or successful compile cannot make that safe. | Reject. |
| New checked name with old API removed/unavailable | Can be safe after all callers migrate, but introduces needless rename churn and a larger R2 merge surface. | Acceptable only if root explicitly chooses it; no legacy fallback may remain. |

Use one small private Darwin acquisition implementation shared by both entry points. There must be no catch that calls block after a failed mkdir, open, or flock; no try? on acquisition; no zero/error return treated as success.

Recommended error representation is a small nested ITorahStorageLock.AcquisitionError containing the lock name, operation (directory creation, open, or acquisition), path, and the original NSError. It should bridge the original error through NSUnderlyingErrorKey and expose its description, rather than replacing its code. This gives recovery UI and the installer catch below an exact acquisition-failure discriminator. If root elects to throw raw Foundation/POSIX errors instead, the same exact underlying-error preservation and explicit consumer failure handling are required; do not silently convert them into index corruption or successful recovery.

For open/flock, capture errno immediately, before logging or closing; represent the actual integer in NSPOSIXErrorDomain rather than mapping an unrecognized code to EIO. For FileManager directory creation, retain its original Cocoa error and POSIX underlying chain. The existing storage-capacity normalizer must still see that chain.

## 3. Acquisition and cleanup contract

| Stage | Blocking API | Nonblocking API |
| --- | --- | --- |
| Local NSLock | Acquire and immediately register defer-unlock. | try(); nil only if it cannot acquire; register defer-unlock after success. |
| Create .locks directory | Throw the actual creation error; body count remains zero. | Same. |
| Open lock file | Retry only EINTR. Other failures throw with captured errno; body count remains zero. | Same. |
| Acquire flock | Require return 0. Retry EINTR. Any other error throws before the body. | LOCK_EX + LOCK_NB; retry EINTR; EAGAIN/EWOULDBLOCK returns nil; every other error throws. |
| Body throws | Propagate the original body error after releasing resources. | Same. |
| Exit | Release the acquired file lock, close the owned fd, then release the local lock on every return/throw path. | Same, including contention after the fd was opened. |

Retain creation mode 0666 and current path/name compatibility; adding O_CLOEXEC on open is a bounded fd-lifetime improvement. Do not unlink lock files during release: another process must keep referring to the same lock object.

Register the fd cleanup immediately after a successful open, before attempting flock. Record whether the file lock was acquired so failed-acquisition cleanup does not accidentally imply ownership. Retry EINTR for explicit LOCK_UN; log any other release failure with operation and raw errno, and still attempt close. Call close once; do not put it in the acquisition retry helper. Apple documents that final close releases an advisory lock, but close itself can report EINTR. Apple's SwiftNIO implementation deliberately does not retry close on EINTR. A retry could target a descriptor number reused by another thread. Keep the ownership transition separate from the acquisition loop. [OS1–OS3]

A cleanup diagnostic must not replace an existing body error or turn an already completed filesystem publication into an apparent pre-publication failure. That could trigger incorrect rollback in callers. Release diagnostics are separately observable; normal fd/local-lock release is a runtime control.

The blocking API remains blocking. The change does not promise cancellable flock waits or a hard latency bound. tryWithLock retains a nonblocking acquisition attempt; Tantivy's existing deadline/cancellation loop must continue outside every storage/cache lock. There must be no await or sleep inside any protected closure. Linux's current non-Darwin branch remains explicitly local-thread-only; it cannot certify cross-process exclusion.

## 4. Exact seven direct caller files

All line numbers in this section are c155 unless an R2 line is also given. The table lists every call, including already-correct throwing callers that need review without necessarily needing a textual edit.

| File | Existing sites and enclosing operation | Required propagation / scope |
| --- | --- | --- |
| Source/Otzaria/Bootstrap/OtzariaDatabaseInstaller.swift | 232 promote; 328 recoverInterruptedInstallation; 362 completePromotion; 384 rollbackPromotion | All already use try and throw. Acquisition failure leaves the body unentered and propagates through existing bootstrap service/adapter. Preserve recoverInterruptedInstallationUnderLock and rollbackPromotionUnderLock; never call public locking wrappers while already holding database-mutation. |
| Source/Otzaria/Core/OtzariaDatabaseAccessController.swift | 193 clearSelection optional managed-file deletion; R2 208 | This is currently a nonthrowing call. Follow the R2 Bool contract below; acquire the deletion lock before tombstone/local-selection changes if deletion was requested. An acquisition failure must preserve the selected source and report failure. |
| Source/Otzaria/Search/Distribution/OtzariaSearchArtifactInstaller.swift | 293 + 294 recover, database then Otzaria search; 316 + 317 promote, same order | Change recover to throws and add try at both levels. Promote already throws. Pass acquisition errors through the synchronous install catch rather than wrapping them as validationFailed; streaming already rethrows the original error. Preserve synchronous validateContext inside the acquired promotion scope. |
| Source/Otzaria/Search/OtzariaMagicDictionaryManager.swift | 119 refreshIfNeeded, lexical-db-mutation | Already async throws, with network awaits outside the synchronous closure. Add the existing lexical lock around the same-asset marker update at 99–105, re-reading and revalidating the current marker/database after acquisition. No canonical checkedAt write may bypass that lock. |
| Source/Otzaria/Search/OtzariaSearchIndexManager.swift | 211 + 212 + 213 validateCurrentIndex, migration then database then search; 363 promoteBuildingIndex; 398 clearIndex; 482 recoverTrustedManagedIndex | Existing calls already throw. Keep validateCurrentIndexSource read-only and lock-free under the outer scope. Preserve cache invalidations before/after mutations without holding cache while acquiring a storage lock. Recommended bounded additional hunk: add database-mutation outside recoverTrustedManagedIndex's existing search lock, because lines 504–545 read current DB manifest/fingerprint and may publish index identity. Its sole Source caller is line 205, before the outer read locks; do not move it inside those locks. |
| Source/Otzaria/Search/OtzariaTantivySearchRepository.swift | 35 + 36 + 37 ordinary read scope; 138 + 139 + 140 nonblocking preparation | All already use try. Preserve migration → database → search → recursive engine-cache order. Preserve nil/false only for contention, sourceBusy retry, deadline checks, and await Task.sleep after scopes unwind. A mkdir/open/flock error must throw rather than become a retryable busy result. |
| Source/ZayitSearch/ZayitSearchDistribution.swift | 166 cleanupOrphans; 665 promote | Make cleanupOrphans throws and propagate through install/remove. Put canonical removals at 348–351 inside the existing zayit-search-mutation scope. Provide a private cleanupOrphansUnderLock helper so remove does not recursively acquire the same nonrecursive lock. Promotion already throws. |

Two additional consumer files are necessary for correct search-recovery propagation:

    Source/Otzaria/Search/Distribution/OtzariaSearchArtifactService.swift
    Source/Otzaria/Search/OtzariaTextSearchViewModel.swift

Concrete service signature:

    func recoverInterruptedInstallation(databasePath: String, profileID: String) async throws

At service lines 138–145, await an existing install task with try await so failure is observed; do not delete another admitted installer's staging. Preserve the profile guard. Create storage with try, then try installer.recover. A changed profile is superseded work, not recovery success for a new profile.

At TextSearchViewModel lines 124–135, catch recovery failure, recheck the captured generation/path/profile and the current indexing/installing state on MainActor, set existing errorMessage/indexStatusDetail and status = .failed(error.localizedDescription), and return without calling refreshStatus. Only successful recovery triggers refreshStatus. Otherwise a persistent lock fault leaves the same staging condition and causes an immediate recovery/refresh loop. Handle AcquisitionError in readiness validation as .failed, not .repairRequired: inability to obtain ownership does not establish corrupt index contents.

These consumer edits overlap the Reader/Search lane. Root must allocate the exact hunks to its sole writer or integrate them after that writer's commit.

### Existing channels to reuse

- Database installer errors flow through OtzariaDatabaseBootstrapService's throwing preparation/promotion/recovery/finish/rollback operations and OtzariaBootstrapAdapter. BootstrapManager lines 208–226 already distinguish bootstrap cancellation/errors and generic install failure; generic acquisition failure reaches presentInstallError. A promotion acquisition failure must not cause a second filesystem rollback; the adapter's current restore/error path stays intact.
- Search artifact install errors reach service catch 126–128, then TextSearchViewModel install catches 343–350 and 390–395: existing errorMessage and .failed. Preserve error/errno in the installer log and propagated error object.
- Search rebuild failure reaches TextSearchViewModel 283–290; removal reaches 402–407. Existing readiness validation captures a Result; the acquisition-specific .failed mapping above prevents a misleading repair recommendation.
- Ordinary search errors already throw out of the repository. Nonblocking preparation must not classify a lock I/O error as sourceBusy.
- Optional lexical refresh is intentionally caught/logged in TextSearchViewModel 108–112 and BootstrapManager 202–205 / 262–264; the last validated lexical resource or morphology fallback remains available. Explicit install-all reaches UnifiedSearchWorkspaceView's installMessage catch around 615–616. Keep this distinction.
- Zayit install/remove errors reach ZayitSearchDataController's existing .failed state at 772 / 787. Incrementing revision and publishing .notInstalled must occur only after the checked remove returns successfully.
- Library migration's public entry point is void and existing component methods return Bool/log errors. Keep the entry point shape for the minimal patch: catch outer acquisition error, log its full chain, return without memoization. A component acquisition failure logs/returns false; evaluate the other components and leave the profile retryable.

Existing best-effort payload cleanup failures are distinct from acquisition failures. This plan does not claim that all old try? removals become transactional deletions merely by adding checked locking.

## 5. R2 compatibility and selection deletion

The exact compared R2 commit is d747e4830a906385e19918bb919c648466ab5d4e. A complete Source grep returns 28 sites in 11 files: 22 blocking and 6 nonblocking. The original seven caller set has five byte-identical files and two overlaps:

1. OtzariaDatabaseInstaller: R2 moves OtzariaDatabaseStorage to Source/Otzaria/Bootstrap/OtzariaDatabaseStorage.swift. Its four lock sites are 75, 171, 205, 227. Do not restore the moved struct while merging a lock patch.
2. OtzariaDatabaseAccessController: R2 adds revision-aware external selection and makes clearSelection return Bool. Preserve that exact tombstone-before-discard behavior and both guarded AppContainer callers.

For R2's clearSelection(default false), keep the existing path unchanged: commit bookmarkStore.forget, then discard the local selection, return true. Both production callers use the default false.

For the explicit deletion branch, resolve the managed URL/profile and acquire database-mutation before calling bookmarkStore.forget or clearing selection. Within the acquired synchronous scope, commit the existing tombstone, discard the selection, then perform the current best-effort managed-file removal. The outer catch logs and returns false only for failures before selection discard. This preserves the existing meaning of Bool: durable selection clear, not a transaction guaranteeing managed-file deletion. Do not return false after the tombstone/local state has already changed and thereby tell AppContainer to retain a stale connection.

This introduces a reviewed nested edge database-mutation → the existing nonblocking otzaria-external-selection-v1 acquisition. The inspected bookmark store does not acquire database/search locks; its operations only write/read the existing shared bookmark record and remove legacy defaults. Confirm that invariant on the final combined source. Never reacquire database-mutation from a bookmark callback.

The c155 clearSelection signature is void and its AppContainer callers are unguarded. Therefore the R2 Bool behavior cannot be claimed on a standalone c155 patch without also adopting its caller contract. Preferred integration is a narrow hunk on the R2 version. If root deliberately lands before R2, either coordinate the Bool plus two AppContainer guards or document the temporary logging-only limitation; silently returning from the void method is not equivalent UI error propagation.

R2 also introduces three existing tryWithLock compatibility consumers outside this lane's ownership:

| R2 path and line | Existing failure contract to preserve |
| --- | --- |
| Source/Otzaria/Core/OtzariaSecurityScopedBookmarkStore.swift:104 | Busy nil becomes BackgroundSharedStorageError.operationFailed; real acquisition errors throw. forget writes its durable tombstone before callers discard the source. |
| Source/Sefaria/Offline/SefariaOfflinePaths.swift:51 | Busy/error leaves sharedStorageIsReady false; chooses the existing legacy/shared path according to its original catch; background consumers reject an unready source. Never turn failure into ready-empty data. |
| Source/SefariaEmbedded/Runtime/SefariaEmbeddedSharedStorage.swift:53 | Extension failures throw. Main-app fallback is permitted only with the original legacy directory present; no new empty private library. Preserve prepareForRuntime's state.lock and original configuration rules. |

These files need compatibility review/controls, not a second implementation or new store. The R2 MaktabahUserDataFileLease, MaktabahUserDataStorage, MaktabahUserDataEnvironment, SQLite/editor stores and their connection leases are outside scope. Do not replace them, rename their locks, or add corpus-lock acquisition inside their leases.

## 6. Migration component exclusion

The existing migration-(profileID) lock only excludes another same-name migration/read scope. The Darwin independent-name control correctly demonstrated that it does not exclude a database installer. Repair that coverage by acquiring the actual existing component lock around each whole synchronous component migration, before pending recovery, cleanup, validation, copying/publication, rollback, and retirement.

| Component / a7c8 function | Minimum required nesting | Existing competing operations excluded |
| --- | --- | --- |
| migrateDatabase, 1184 | migration-(profile) → database-mutation-(profile) | Installer promote/recover/complete/rollback and managed deletion. |
| migrateOtzariaSearch, 1246 | migration-(profile) → otzaria-search-mutation-(profile) | Artifact recovery/promotion, build promotion, removal and trusted repair. |
| migrateZayitSearch, 1290 | migration-(profile) → zayit-search-mutation-(profile) | Zayit cleanup/promotion and the repaired removal scope. |
| migrateSearchResources, 1348 | migration-production → lexical-db-mutation | Lexical publication and the repaired same-asset marker update. |

For any component scope that reads the current DB manifest/fingerprint as part of compatibility validation, acquire database-mutation before its search lock; never acquire database after search. The existing base migration validators inspect the supplied candidate/profile and do not themselves take these locks. The only production validator-hook registration found is AccessController 72–83, which opens the supplied database read-only and validates its schema, without storage-lock recursion. Inspect any successor hook registrations before applying nested scopes.

Implement thin locking wrappers around private component UnderLock bodies, or acquire each component scope explicitly from the outer migration closure. Do not call a public installer/recovery API that reacquires the held name. The known storage/cache order is migration → database → search → cache; an operation may omit an unneeded level, but may not reverse an edge. Release each component scope before acquiring the next independent component; no simultaneous lexical/search scopes are required by this patch.

Use the captured profile ID throughout a scope. On component acquisition failure, do no cleanup or migration for that component, return false, and preserve pending/staging/backup files. On outer migration acquisition failure, no component may run. Neither failure may insert into migratedProfilesThisSession. All components must still be evaluated when an earlier component is incomplete, as the current caller promises.

Scope limitation: these locks serialize canonical critical sections. They do not by themselves reserve an entire asynchronous installation. Search/Zayit extraction and downloads currently run outside the mutation locks; Otzaria artifact staging is created at lines 79–83 / 202–204 and streaming extraction follows awaits. This plan does not hold NSLock/flock across those awaits or invent a new admission lease. Whole-duration cross-process staging ownership and preservation require a separately bounded actual public-entrypoint case before being called solved. An independent-name test alone cannot establish that property.

## 7. Source-bound RED → GREEN verification

Root alone prepares and dispatches the successor Darwin job. Keep the complete original packet and original result bytes unchanged. Create a sibling successor packet pinned to the complete final storage source and unchanged original support closure, with explicit harness/expectation deltas. Use the existing sharedRootOverride before root resolution; only fresh private owned fixture paths under the admitted Mac build directory are allowed.

| Case | Required observation on the successor |
| --- | --- |
| Original ENOTDIR and EISDIR fixtures | withLock throws the actual error from the first failed acquisition operation; protected body/marker count is zero. For .locks-as-file, checked directory creation can fail before open, with a Foundation/underlying code different from the original direct-open ENOTDIR probe; preserve that distinction. The lock-file-as-directory case reaches open refusal. tryWithLock also throws and does not execute. |
| Healthy before/after controls | Both APIs run exactly once and return their body value. Failure in a previous attempt has not stranded the local NSLock or owned fd. |
| Same-name contention / release | While the owned holder is alive, tryWithLock refuses; after protocol RELEASE it acquires. Keep at most two simultaneous exact owned children and bounded IPC/checkpoints. |
| Independent names | Different lock names remain independent. This observation stays true after primitive repair; do not manufacture GREEN by giving all operations one name. |
| Body throws | Preserve the body's distinct error and demonstrate subsequent acquisition from the same process and the other owned child. This checks local and file cleanup paths. |
| Actual migration/component overlap | Exercise the final public migration entry point and the corresponding component mutation using owned inputs and original validators. A component holder must prevent that component's protected migration body until release, including pending recovery/cleanup. This is separate from the independent-name topology observation. |
| Acquisition failure at consumer boundary | DB canonical/backup bytes unchanged; search recovery reaches one guarded failed state without automatic recursion; Zayit canonical files untouched; lexical marker unchanged; R2 selection/tombstone unchanged when acquisition fails before discard. |
| Retry after migration fault | Removing only the owned fault and retrying the public migration entry point must proceed; failed acquisition must not have memoized the profile as migrated. |

Use source inspection and a targeted SDK check of the final complete caller closure to verify all calls compile against throws, all syscall return values are checked, all fd/local-lock exits are paired, and no await appears under a storage lock. The prior storage-file/support-closure typecheck alone does not compile all seven caller files. The diagnostic code-generation capsule retains warnings without -warnings-as-errors, exactly as root approved for the original control; preserve the flag distinction and full diagnostics.

Do not inject a fake flock failure, swap the lock enum, suppress source warnings, or test a model implementation. EINTR retry logic needs exact code review; it has no runtime acceptance claim until a real bounded Darwin case is separately reviewed and observed. No signal/interposition test is part of this plan. A real flock-error case is likewise not claimed by the two pathname failures.

The original 79/79 source controls, 84/v40 and historical migration receipts are retained. This design does not require their blanket rerun. Final source integration may justify targeted compile checks and the small consumer controls above; none of these fixture controls substitute for real library/native product acceptance.

## 8. Suggested allocation and integration order

1. Library owner finishes its separately reviewed journal successor. Root freezes that complete file before the lock hunk is applied.
2. Library owner or a single root-assigned successor writer changes the lock primitive, outer migration catch, and component wrappers in ITorahSharedContainer.swift. Preserve validators and journal semantics.
3. Root assigns the seven reviewed caller paths and two search consumer paths by exact hunk. Files already throwing can remain byte-identical if no additional scope fix is chosen. AccessController is a coordinated R2 seam; TextSearchViewModel is a Reader/Search seam.
4. Root reviews the combined source graph, including all three R2 nonblocking consumers and the trusted-recovery DB-before-search recommendation.
5. Root runs the source-bound Darwin successor controls and only the targeted consumer/native checks required by the actual combined diff. Publish complete source hashes, raw diagnostics and observed outcomes.

No lock plan, SDK typecheck, or helper capsule certifies a migration journal successor, complete native build, real-corpus installation, or final distribution by itself.

## References

Repository claims are bound to the exact commits and per-file hashes in LOCK-REPAIR-SOURCE-MAP.json. Original diagnosis: commit 9cd6e1d5e853317c498364fd1751290e91d4933f, docs/hq-integration/otz-pro02-library-20261201/migration-interruption/LOCK-CALLGRAPH.md. Prior journal audit: REVIEW-MIGRATION-a7c8f415.md in this directory.

- OS1: Apple, flock(2), advisory ownership, LOCK_NB refusal, return/errno contract: https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/flock.2.html
- OS2: Apple, close(2), final-close lock release and close errors: https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/close.2.html
- OS3: Apple SwiftNIO, Sources/NIOPosix/System.swift, close implementation's separate EINTR treatment, retrieved 2026-12-01: https://github.com/apple/swift-nio/blob/main/Sources/NIOPosix/System.swift

OS references support cleanup design only. They are not substituted for the exact Mac runtime receipt or a claim about an unexecuted error branch.
