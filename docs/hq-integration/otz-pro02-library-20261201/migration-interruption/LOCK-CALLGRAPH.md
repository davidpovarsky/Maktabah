# Read-only storage lock callgraph and successor proposal

Snapshot: integration 3d915d1668b93de2819d666463370b20d5f5171a. No lock code was changed or executed by this review. Raw qualified call sites and exact file hashes accompany this report.

## Lock root and behavior

Both APIs use the same per-name NSLock map. On Darwin they address <shared root>/Otzaria/.locks/<name>.lock. The namespace root is shared across data profiles; profile-qualified names distinguish those assets. NSLock is nonrecursive.

withLock is rethrows. It ignores lock-directory creation errors; if open fails it executes the protected body anyway. It also ignores the return value of blocking flock(LOCK_EX). Thus a denied/non-directory lock path or a failed flock can allow a mutation without cross-process ownership. The local NSLock still serializes threads using the same name in that process. This is a direct source-level outcome, not a newly executed Darwin fault test.

tryWithLock fails closed: a busy local lock returns nil; directory/open errors throw; flock EWOULDBLOCK/EAGAIN returns nil and other flock errors throw. It releases acquired locks on the same synchronous stack before an async caller retries.

On Linux, both APIs execute only their local NSLock paths; the Darwin flock branch is not compiled. The Linux exception and process-kill receipts therefore do not establish cross-process locking.

## Complete qualified production call sites

There are 25 sites: 22 blocking withLock and 3 tryWithLock.

| Caller | Direct sites | Acquisition order / work |
| --- | --- | --- |
| DatabaseInstaller.promote | 232 | database-mutation-profile; internal UnderLock recovery/rollback avoids reacquisition |
| DatabaseInstaller.recoverInterruptedInstallation | 328 | database-mutation-profile |
| DatabaseInstaller.completePromotion | 362 | database-mutation-profile |
| DatabaseInstaller.rollbackPromotion | 384 | database-mutation-profile |
| DatabaseAccessController.clearSelection(deleteManagedInternalDatabase:) | 193 | database-mutation-profile; optional managed DB deletion |
| SearchArtifactInstaller.recover | 293,294 | database-mutation-profile -> otzaria-search-mutation-profile |
| SearchArtifactInstaller.promote | 316,317 | database -> otzaria search -> repository cache invalidation |
| MagicDictionaryManager update | 119 | lexical-db-mutation; validates downloaded part, replaces DB, writes marker |
| SearchIndexManager.validateCurrentIndex | 211–213 | migration-profile -> database -> otzaria search; prior trusted-index recovery finishes before this scope |
| SearchIndexManager.promoteBuildingIndex | 363 | otzaria-search-mutation-profile |
| SearchIndexManager.clearIndex | 398 | otzaria-search-mutation-profile |
| SearchIndexManager.recoverTrustedManagedIndex | 482 | otzaria-search-mutation-profile; may invalidate repository cache |
| TantivyRepository.withSearchReadAccess | 35–37 | migration -> database -> otzaria search -> NSRecursiveLock cache |
| TantivyRepository.tryPrepareExistingSearchExecution | 138–140 | same three storage names via tryWithLock, then cache.try; unwinds before await |
| SharedContainer.migrateLegacyDataIfNeeded | 709 | migration-profile only; invokes all four component migrations |
| ZayitSearchArtifactStorage.cleanupOrphans | 166 | zayit-search-mutation-profile |
| ZayitSearchArtifactInstaller.promote | 665 | zayit-search-mutation-profile |

The exact qualified grep is READONLY-DISCOVERY.txt. Unqualified methods in ITorahStorageLock are definitions, not additional call sites. No alias calls were found in the inspected Source tree.

## Reentrancy and transitive paths

DatabaseInstaller uses private recoverInterruptedInstallationUnderLock and rollbackPromotionUnderLock from already-owned scopes. Calling its public locking wrappers from those scopes would deadlock on the same nonrecursive name; the current inspected code avoids this.

SearchIndexManager.validateCurrentIndex calls recoverTrustedManagedIndex before acquiring migration -> database -> search, then uses the read-only validateCurrentIndexSource inside. Moving recovery inside that scope would reacquire the search name and deadlock.

Repository ordinary documentCount/search wrap engine access in migration -> database -> search -> recursive cache. engine() and invalidate() reacquire only the recursive cache. Installer promotion takes database -> search before invalidate(), which follows the existing storage-to-cache order.

promoteBuildingIndex/clearIndex invalidate before acquiring their storage name and in a defer after its scope returns; those initial/final cache acquisitions are not retained while acquiring storage. recoverTrustedManagedIndex does invalidate while holding search; this follows search -> cache.

The current original database validator hook installed by DatabaseAccessController opens a read-only SQLite connection and validates required schema; it does not take storage locks or recursively migrate. No production assignment to the other three validator hooks was found. Test injection remains capable of arbitrary behavior and must not be used to infer production reentrancy.

The bounded exact-execution preparation path deliberately uses nonblocking source-owner observation and unwinds storage/cache locks before async retry. This review does not certify every native engine callback or other service mutex beyond the explicit inspected call graph.

## Demonstrated ownership gaps

The migration lock name differs from every installer mutation lock. A process holding migration-production does not exclude a database installer holding database-mutation-production, a search installer holding otzaria-search-mutation-production, a Zayit installer holding zayit-search-mutation-production, or dictionary update holding lexical-db-mutation. Those are independent NSLocks and independent flock files. Each can mutate the same respective canonical paths. Changing only the cross-process error handling will not fix this naming mismatch.

Conversely, blindly renaming all locks to one common name would deadlock existing nested migration -> database -> search scopes. Adding public installer calls under their existing acquired names would also deadlock. A recursive in-process mutex alone would not solve the lifetime/order of separate flock descriptors.

## Bounded coordinated successor, not implemented

1. Introduce a checked blocking API that can report mkdir/open/flock failure and never invokes its body without ownership. Retry EINTR as appropriate and preserve errors. Because current withLock is rethrows, silently adding new throws is not source-compatible: coordinate the nonthrowing call sites and their user-facing/retry outcomes. Do not substitute process termination or execute-on-error.
2. Preserve the established total storage order migration -> database -> otzaria search -> cache. Have migration take each component's actual mutation name while operating that component: database, otzaria search, zayit search, lexical respectively, under its existing outer migration scope. Do not call already-locking public mutation wrappers from inside the same lock.
3. Validate that component validators remain read-only and do not reacquire storage names. Preserve nonblocking preparation behavior and cancellation/deadline checks; do not retain locks across await.
4. Root must allocate the eight caller files and coordinate owners before API changes. Keep ChavrusaText user SQLite leases, documents/editors and OTZ03 R2 infrastructure out of this corpus-specific change.
5. Demonstrate on Darwin that an inaccessible/non-directory owned lock path never runs the mutation body, and that distinct cooperating processes cannot overlap the same component's mutation. Use bounded owned children, exact source closure, and no production-corpus mutation. Linux can verify thread ordering and shape, but cannot prove the existing Darwin branch.

This diagnosis is separate from the approved pending-record process-interruption repair. The record repair must leave the lock enum byte-identical and retain these concurrency limits explicitly.
