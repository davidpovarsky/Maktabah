# PRO-03 inactive atomic first-Save hook

## Status and ownership

This is downstream preparation for the genuine Notebook SDK unsaved-draft and
unknown-create contract. It is not connected to a chooser, default preference or
production editor route. Selecting Notebook still cannot create an empty saved
annotation to bypass the existing saved-identity guard. The future UI must use
the original SDK draft entry; it must not manufacture a durable document or
revision merely to enable its toolbar.

Base: e7f8a09d3484f7ddb4cf46b09ccc4cc594f38cdd on the separate branch
otzaria/pro03-first-save-20261201. No SDK package, project graph or peer source is
changed in this hook. Root owns admission to the application and native runs.

## Existing authority reused

AnnotationFirstSaveSession captures the real StudyWorkspace mapping source,
owner, scene, epoch, profile and active original reader/book. Its source remains
the immutable Annotation supplied by the existing creation flow, including book,
content, both UTF-16 ranges, context, page/part, backend locator, color and tags.
It reserves ckRecordId using the same UUID rule as AnnotationRepository's normal
addAnnotation; that reservation is an in-memory value only.

The captured original database handle/lifetime is never replaced with the
repository's later current connection. Actual mapping invalidation retires the
same one-way owner that governs the pending transaction. Admission also checks
the active book's exact work key; canonical Unicode equivalence cannot substitute
an opaque source identity.

AnnotationFirstSavePersistence composes the original operations:

1. Refuse a noncurrent owner, foreign prepared operation or nested outer request.
2. Check the existing ledger for this exact mutation and the existing UUID for a
   saved or deleted document. Never resurrect or overwrite an existing identity.
3. Use original insertAnnotationRow, replaceTags with the captured database, and
   captured SyncPendingStore. No shared cache or CloudKit publication occurs yet.
4. Construct the original AnnotationLocalEditorPersistence on the real inserted
   row. Reuse its read, prepare and commit, including its exact source witness,
   rich envelope, original intent digest, ledger, linked outbox policy and CAS.
5. Commit the surrounding original SQLite transaction under the captured owner
   and connection lifetimes. Row, tags, pending upload and rich history therefore
   succeed or roll back together.
6. Publish the original AnnotationStore cache/recent-color/added event and
   CloudKit admission only after the actual outer COMMIT and current-owner
   validation. On retirement, retain the actual receipt and durable pending row;
   suppress document delivery and old-profile annotation publication.

The original LocalEditor Models and Persistence files are unchanged. The hook
does not create another schema, synchronization mechanism or document format.

## Retained operation and original ledger replay

The existing envelope already retains otzariaLocalBodyCommit.intentSHA256, and
the original ledger retains the mutation, original source hash, revision and
complete envelope. A first-Save operation retains the exact original prepared
LocalEditor intent after the real row ID becomes available inside the outer
transaction. A retry reuses that intent and the original replay path. No new
first-Save marker or alternative serialized digest is necessary.

A fresh operation object cannot adopt a historical mutation. It fails closed
without another row. A superseded head is still a historical-commit/reconciliation
case; it is never treated as permission to insert again or overwrite the current
head. Cross-process recovery and moving an unresolved operation to a new provider
remain pending the accepted SDK/host recovery contract.

The operation keeps the actual original AnnotationExchangeCommit only after a
successful outer COMMIT. When a retained replay encounters an advanced head, the
original replay first validates identity, destinations and its retained intent
digest. Only its subsequent staleRevision refusal creates a distinct
AnnotationFirstSaveHistoricalCommit containing the exact ledger version's
mutation, namespace, UUID, revision and source/payload digests. The explicit
committedCurrentUnavailable error cannot mean a missing or new creation. This
proof contains no document body, invented current snapshot or delivery ACK; all
other errors remain failures without new proof. Known actual receipts remain
available separately. Foreign prepared operations are rejected before the
session assigns its admitted operation.

After a fully rolled-back attempt, a retry may prepare a new original row
snapshot only after the same captured transaction proves both mutation and UUID
are absent. The operation's requested bytes, mutation ID, UUID and captured
source metadata remain unchanged. There was no durable timestamp/revision in the
rolled-back attempt to preserve.

One first-Save session admits one operation. It does not replace that operation
with edits typed later while creation is waiting. The genuine SDK must retain
those newer edits as a separate dirty draft against the actual acknowledged
creation, just as its ordinary saved-document editor does.

## Narrow original seams

| Original path | Change | Existing default behavior |
| --- | --- | --- |
| Source/Core/Database/SQLiteDatabase.swift | Add optional synchronous admission around actual outer COMMIT. Reject guarded nested SAVEPOINT calls. | The original one-closure transaction API delegates with no guard; existing nested rollback/release flow is unchanged. |
| Source/Features/Annotations/Database/AnnotationRepository.swift | Extract assigningAnnotationIdentityForInsertion and reuse it in ordinary addAnnotation. | Nil ckRecordId receives one UUID; supplied IDs are preserved; ordinary timestamp and insertion stay in place. |
| Source/Features/Annotations/Database/AnnotationStore.swift | Extract publishAddedAnnotation from ordinary addAnnotation. | Same cache, recent color, CloudKit call and added event in the same order after original insertion. |

The SQLite guard runs with the existing recursive database serialization lock
held, then acquires original owner and connection lifetime locks only around the
real COMMIT. It calls no repository state, UI, transport or lifetime-checking
LocalEditor method while holding those nonrecursive lifetime locks. Holding them
around the whole existing prepare/commit would reenter their checks and deadlock.
The guard cannot be used for an inner SAVEPOINT because that would not protect
the final commit. A guard refusing or omitting COMMIT causes rollback. A completed
COMMIT is not reported as rollback even if its guard subsequently unwinds.

Downstream files:

- Source/ChavrusaText/Annotations/UnifiedEditors/FirstSave/AnnotationFirstSavePersistence.swift
- Source/ChavrusaText/Annotations/UnifiedEditors/FirstSave/AnnotationFirstSaveSession.swift

## Focused acceptance — NOT_RUN

Maktabah-iOSNativeTests/AnnotationFirstSaveAcceptanceTests.swift contains nine
focused checks against real original SQLite and persistence code. Its temporary
fixture uses the original row column order, pure mapper, original pending schema
and original exchange ledger; it never changes the application's selected store.

The checks cover inert preparation and exact first-save data; same-operation
replay and refusal of fresh historical requests; forced rich-commit failure with
rollback of row/tags/pending/history followed by retry; retirement before and
during the SQLite operation; advanced-head proof retention; foreign-operation
refusal before local creation; unchanged ordinary nested
rollback plus rejection of nested commit guards; actual outer commit admission
and post-commit truth; and suppressed delivery without loss of a committed
receipt or pending upload.

The original SQLite failure/retirement cases use real transactions and triggers.
They do not emulate a database or repeat the producer SDK checks. Fixture paths
are printed for failure diagnosis and bounded evidence retention by the runner.

All nine checks are NOT_RUN until the assigned Mac owner executes the frozen
source. Original native editor creation, source-owner UI invalidation, typing
during first Save, cancellation/unknown-create UI, subsequent normal editing,
physical devices and release acceptance remain additional gates. This hook must
remain inactive until those counterpart contracts and native gates are accepted.
