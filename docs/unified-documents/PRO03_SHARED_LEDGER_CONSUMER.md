# PRO-03 original ledger and shared SDK consumer

Status: **inactive integration source; native checks NOT_RUN**. This packet is
not three-app acceptance, a production migration, a shared-storage ACK, or
permission to route existing data to server-readable storage.

## Exact source and dependency boundaries

- Otzaria worktree starts at `284acd617770c11b0b8f449efd8ef53dd5211876`.
- Required original SQLite prerequisite:
  `7fb7a62ab11d36c831074eacca79a41cd9ac1a24`, specifically the additive
  `SQLiteDatabase.transaction(commitGuard:_:)` outermost COMMIT guard. Root
  integrates this accepted inactive packet before compiling the new consumer.
  No transaction wrapper or lock implementation is copied here.
- Original shared SDK: `c526fd1154cda126d0022ce0da8706716d43b16e` (0.1.2).
- Original migration module as read at
  `b323f47cb8e7286877bf0a82ce4bbd3c22f93eac`, including published migration
  `71d729989b9eba72cb98dc3f87de197bfb679dcf`.
- Original provenance module:
  `94483ba958aab003724a68d997f48e89f4dd3759`, product/module
  `UnifiedDocumentsProvenance`, contract 0.1.0. Its six producer checks and iOS
  simulator compilation are separate accepted evidence; they are not rerun here.
- Original Notebook consumer:
  `c2189b975e27d403fab13215070a31a96658a8eb`, product/module
  `NotebookUnifiedDocuments`, with the original `NotebookKit`.
- The Notebook consumer manifest requires
  `NOTEBOOK_UNIFIED_DOCUMENTS_ROOT` to identify a verified coherent original
  anytype-swift checkout. It must not resolve a mutable peer worktree during a
  build. Root owns dependency pins, manifest environment and Xcode membership.

## Implemented host work

`AnnotationExchangeUnifiedDocumentsLedger` is an additive metadata extension
of the **same captured Annotation Exchange SQLite connection**. The original
ledger's small factory verifies object identity of that connection. Construction
and observation do not install tables. An explicit live decision and validated
original source/version admit the first transaction.

The versioned `otzaria_annotation_exchange_unified_*` tables contain the original
SDK intention, explicit scoped consent, an original history-row reference,
native-consent history digest, a monotonic local staging CAS, and optional exact
historical preparation bytes. This is retention required by the original
provenance/migration contract. It is not a separately editable body store,
document index, native service, synchronization queue or account registry.
Document identity remains the existing annotation UUID in its original
namespace, profile and authenticated account/workspace/Space.
Consent also names the exact existing managed target or original migration
source object. Linking an existing managed document preserves its original
logical UUID; it does not replace that UUID with the source annotation's UUID.

Admission uses the original `captureSource`, `currentVersion`, envelope codec,
native link/consent observation and pending-deletion boundary. Full source
canonical bytes and original version payload bytes are checked. Unknown envelope
fields remain in the original immutable version. Canonically equivalent Unicode
spellings cannot replace retained intent bytes. Replays retain the same operation
UUID; a new UUID or revised CAS cannot adopt an uncertain original intention.

The atomic commit follows the original DB -> source owner -> connection lifetime
lock order. An owner revoked before outer COMMIT rolls back metadata and schema
installation together. Owner loss after successful COMMIT never changes the
durable outcome into a claimed rollback. Metadata readback is not delivery of a
current editable document; asynchronous callers still recheck their original
scene/profile/native owner before returning it to an editor.

Revocation and release compare the exact local head generation and operation.
Old intentions and historical receipts survive. A later explicit enrollment
advances generation; it cannot reactivate the previous operation. No action
deletes the original annotation/native source, rewrites the original body,
changes CloudKit pending work, or acknowledges the existing outbox.
Revoking consent also sets a monotonic revocation marker on every retained
intention for that same scoped consent UUID. All historical rows are checked
before admission, so a fresh observation or a later head cannot renew the old
decision under a new operation UUID. The exact immutable intention/decision
bytes and their hashes remain unchanged. A new explicit decision uses a new
consent UUID.

The current packet requires an existing supported saved Annotation Exchange
version. Legacy notes without one remain on their existing path. A future
explicit enrollment UI must use the original save/backfill boundary rather than
manufacturing a version or silently saving a new note while choosing an editor.

## Original migration consumer

`OtzariaUnifiedMigrationAuthority` conforms to the **actual**
`UnifiedManagedMigrationAuthority` protocol. It retains the original immutable
plan and requires an existing active `anytype.original` link for the exact
account/Space/object and confirmed local version. Pending or uncertain linked
delivery/reconciliation refuses admission.

Its required `requireSourceAuthorityAndStagingHold` callback deliberately fails
with `sharedAuthorityUnavailable` after rechecking the original local intent.
The current original shared query/mount/write surfaces do not consult an
Otzaria-only hold. Therefore no branch in this provider authorizes native
preparation or cutover. There is no permissive Boolean, fixture provider or
manufactured cross-app lease in product code.

The consumer can retain a preparation returned by the original coordinator's
fresh `revalidatePreparation`. It can release an **unselected** candidate after
the original `prepareRollback` returns the same exact preserved cut. This is a
real local CAS reversal of staging metadata, not an implementation or claim of
distributed rollback from an active shared document. Future global cutover must
require original shared enforcement in every app, including discovery, mounted
writes and restart/revocation behavior.

## Original Notebook consumer

`OtzariaNotebookUnifiedDocuments.makeUnselectedReview` uses PRO-01's actual
`NotebookUnifiedEditorStorage`, the supplied original `ManagedDocumentsAdapter`
and the **already-open original** `ManagedDocumentsOfflineQueue`. It constructs
no service, session, journal or second engine. The queue remains host-managed.

A retained, exact unselected preparation can be viewed with the original
Notebook editor through `.readOnlyDocument`. Its reference resolver reads the
same ledger intention and target; the original SDK revalidates signed native
identity. A narrow outer owner guard checks the original profile/scene source
before and after asynchronous reads. No create, save, registration, queue drain,
rich-body projection or write reconciliation is reimplemented by Otzaria.

The mounting entry is currently explicitly `unavailable`: PRO-02's original
`AnyNativePresentationSession` scoped borrower/drain API is still being
published. Returning a retained adapter backed by an escaped raw service would
violate that owner contract. The integration body is prepared against the real
Notebook adapter; enable its entry only after every retained operation is
registered/drained under the actual original owner. No substitute lease is
defined to turn this missing contract into apparent availability.

This preparation review is not added to the normal editor picker or advertised
as writable unified storage. Existing saved-note Notebook editing continues to
use its separate original local AnnotationLocalEditorSession consumer. That
intentional local route does not claim shared-storage enrollment.

## Actual provenance authority and remaining integration gates

`OtzariaUnifiedAnnotationCarrierAuthority` now implements the published
`UnifiedAnnotationCarrierAuthority.admitAndRetainOriginalIntent` and
`recheckOriginalSourceAndConsent` from `94483ba9`. It parses the exact bytes with
`TorahAnnotationEnvelopeCodec`, binds namespace/annotation UUID/schema and the
explicit selected native reference/original CAS, and retains the SDK's own
`canonicalIntentBytes()` in the original ledger before returning a witness.
The witness hashes come from the original validated version and full retained
intention. The contract identifier `otzaria-original-envelope` matches the
producer's original fixture; the schema remains the existing Torah envelope.

The second callback rechecks actual source, current original version and live
consent. A revoked source/decision throws; the original carrier then preserves
an unselected handle. Successful attachment/readback alone never selects a
current source. `retainVerifiedUnselectedCarrier` uses the real original carrier
read method before retaining its exact historical receipt. No SDK types or
provenance codec are copied into Otzaria.

The existing Otzaria `AnytypeOriginalEditorAccountSession` comes from the
historical `AnytypeOriginalEditor` framework. PRO-02 confirmed that its 75a Heart
facade and the current Any-native managed authority are different authorities
in the original GoLib. There is no borrowable managed service from that old
account. It remains the legacy/local-body/link consumer. The current managed
storage must use its actual authenticated `AnyNativeApplication`/presentation
owner. PRO-02's later audit also confirms that `AnyNativeDocumentView` uses
`AnyNativeEditorController`/`AnyNativeTextView`; it is not the historical original
Anytype `EditorPage`/`PreparedEditorPage`. No current-view mount is treated here
as original Anytype renderer acceptance. PRO-02 owns the actual original
`PreparedEditorPage` integration. No historical-to-current account bridge,
replacement editor or second engine is implemented here.

Runtime capabilities are not user permissions. The current shared identity
primitive requires the original writer grant; a reader-only Space member is
not admitted by this consumer or reclassified through a fallback ID. Original
native CAS and receipt snapshots are owner-local. In particular `_addSeq` may
differ on another peer; stored exact receipt bytes are historical local
evidence, never a transferable current CAS or proof of peer convergence.
Cross-peer commit proof remains the original native change CID plus original
intent fingerprint under the provider's contract.

## Focused acceptance

New target file: `Maktabah-iOSNativeTests/UnifiedAnnotationLedgerAcceptanceTests.swift`.
Thirteen tests are **NOT_RUN** until the assigned Mac owner compiles/runs the actual
source with the exact original dependencies and 7fb prerequisite:
The focused native selector is
`Maktabah-iOSNativeTests/UnifiedAnnotationLedgerAcceptanceTests`; require all
13 cases to execute. Missing conditional modules or a zero-test result is not
acceptance.

1. Inert discovery, explicit atomic retention and unchanged annotation/history/CloudKit queue.
2. Cold database reopen, exact same-operation replay and Unicode byte-identity refusal.
3. Source change and original ledger-head advance before retention.
4. Monotonic revocation/new opt-in, stale CAS and prevention of old-operation activation.
5. Cross-profile/account read refusal and foreign observation rejection.
6. Owner revoked after the actual intent INSERT, before outer COMMIT, with complete rollback.
7. Immutable unselected receipt, idempotent replay and retained evidence after release.
8. Original native consent link/unlink ABA invalidates an earlier observation.
9. Partial/future extension schema and pending original deletion fail closed.
10. Actual provenance callback returns an original parser witness only after canonical SDK intention retention.
11. Actual provenance callback refuses a changed native CAS, destination or envelope before retention.
12. Actual post-readback callback rejects revoked consent while retaining the original intention.
13. A fresh observation/new operation cannot reuse a revoked consent UUID, including after later heads.

The fixture uses original SQLite, Annotation Exchange, the public SDK opaque
value and injected retirement timing. A retained receipt fixture is metadata
only; it is not a native authored receipt. No producer's already accepted SDK
tests are rerun. Live runtime borrowing, original managed migration,
authorization changes, real editor presentation, three-app convergence and
physical-device/UI gates remain separate and open.

## Source ownership

Original source change: a conditional import and a connection-checking factory
in `Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift`.
All implementation is in five new downstream `Annotations/UnifiedDocuments`
files. Existing editors, UI presentation, native source navigation, LocalEditor
save/CAS, CloudKit and the original ledger schemas/serialized bytes are unchanged.
