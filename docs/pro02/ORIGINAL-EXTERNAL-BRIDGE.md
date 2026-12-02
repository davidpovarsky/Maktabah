# Original Maktabah external bridge owner

This feature source is additive to the original Inspector/ChatOwner checkpoint
`86c1700a4e3a53f1fce8d718ede06850333fbb20`. It reuses the original PRO-03 bridge
client, HTTP transport, OAuth client, settings and animated status strip.
No bridge protocol, domain engine, token store or chat renderer is reimplemented.

## Actual app composition

`OtzariaHanlinChatPresentationHost` mounts the shared `.hanlinBridgeHost` at the
original native scene root, above the existing chat and Inspector Sheets. The
native navigation root uses the shared `.topInset` settings placement. It keeps
the same content structure when the real ChatOwner is mounted or replaced.
The local chat also projects the SAME shared settings model, without a second
availability observer that would cancel a connection when that chat disappears.

The canonical deployment/account owner injects
`EnvironmentValues.otzariaHanlinExternalDeployment`. The value contains its
already-owned original `HanlinBridgeOAuthClient`, verified gateway/resource,
actual device identity, native authorization-session callback and original
account validator. It does not accept a model provider URL/key as a substitute.
The deployment is immutable; replacing it joins the previous original native
authority and P3 cleanup before publishing a replacement scene model.

No actual deployment metadata, OAuth client ID, redirect, verified subject or
trusted token-identity verifier has been supplied to this feature. The default
is therefore the real unconfigured P3 UI, with no Connect factory. This source
does not claim a working OAuth deployment or a live external connection.

## Original authority and lifecycle

Explicit Connect captures the original native source BEFORE awaiting local
dismissal. A local Inspector chat must acknowledge BOTH actual outer Sheet
dismissal and physical original chat-child detachment, then complete the retained
original SDK/native/persistence barrier. Cancellation alone is not a handoff.
The original conversation ID is retained, but the original Composition issues a
new dedicated metadata Session; no embedded Session ID or read grant is copied.

One original `OtzariaHanlinHostAdapter` and `HanlinHostDispatcher` serve that
external installation. Reconnect first synchronously closes its exact previous
Composition registration and joins `drainRetiredSession` on the SAME adapter.
It then calls the original factory for a fresh Session. The newly returned
adapter is unused on reconnect; the first adapter retains the original replay
and invocation-budget ledger over the same Core and authority.

Every reconnect captures a fresh opaque original source preparation before the
drain, compares it to the immutable source anchor, and validates it again after
the drain and actual issuer call. A retired preparation is never reactivated.
The opaque comparison checks original identity only; it grants no permission and
does not parse or synthesize `sourceRevision`. A changed native scene, profile,
binding, book, generation, selection or original mapping fails closed.

The explicit OAuth/Connect action sets a finite local opt-in deadline. Retries,
background recovery and transport reconnect do not extend it. Only actual
read-only aliases from the original metadata catalog are exported. Selection and
write opt-ins are absent. Current-work content tools still require the separate
original native consent path and are not inherited by this external factory.

Returning to the original local chat or Inspector awaits the throwing P3
`scene.retire().value` AND the original adapter barrier. A missing/failed receipt
retains the closed owner and blocks replacement. An incomplete factory must
close and drain its actual native issuance before throwing because P3 only owns
installations that were returned to it. Account, source and cancellation checks
surround every original asynchronous operation and publication boundary.

## Exact integration dependencies

This source is **not a native acceptance receipt**. It intentionally names these
original APIs instead of supplying a compatibility engine:

1. The original OTZ Composition owner must provide the coordinated opaque
   `prepareHanlinSource(manager:allowing:) -> HanlinSourcePreparation`,
   `validate(allowing:)`, `retire()`, and
   `hasSameOriginalSource(as:)` APIs. They use the existing private
   `hanlinSource` projector and exact native registration/binding/lease identity.
   The preparation has a one-way native mounted/foreground fence; comparison
   never restores that fence or issues a grant. This feature does not edit the
   reserved Composition file or reconstruct its private source snapshot.
2. The original adapter contributor lane must provide genuine
   `drainRetiredSession(_ actualSession:) async throws`, joining the retained
   original workers/receipts and pending admissions for only that Session.
   Fresh Sessions continue through the same original instance; no ledger reset.
3. PRO-03 must supply one accepted SDK composition containing the original
   Maktabah assistant facades, genuine `HanlinAgentSession.invalidateAndDrain`,
   original P3 products, and checked host glue including the b9469fb chrome
   observation fix. The original frozen app SDK pin is not replaced with an
   incompatible topic pin. New product imports require that real accepted graph.
4. The real deployment/account owner must supply the verified OAuth values and
   native system authorization callback. Nil configuration remains disabled.

No new app/native test or build was run by this worker. Parent owns the single
exact-source native validation queue. Existing reader and Kit evidence remains
separate and does not certify this UI, account handoff, deployment or runtime.
PRO-03 owns final integration and release.

## First external Connect and original conversation storage

An initial external-only Connect previously issued a real original Session with an in-memory UUID but did not call the original conversation store. A later local open retained that UUID and opened an empty conversation; it did not establish stored history continuity at Connect. This source correction makes explicit Connect a creation intent through the SAME `OtzariaHanlinScopedConversationStore`, after genuine original issuance and before returning the installation. It reads existing history without changing it. If absent, it obtains the original `OpenUICatalogs.host` default profile, conditionally saves an empty original history with `replacing: nil`, and reads back that exact history/revision/actual issued namespace and ID. It changes neither the underlying store nor its conditional-commit semantics. Original metadata, histories and tombstones remain authoritative. The existing history UI already labels an empty record as an untitled conversation.

The remembered conversation now holds its actual issued namespace with its UUID. If a later source/profile/group change yields a different namespace, that exact issuance is retired and its real native workers/receipts are joined before the stale remembered pointer is cleared. Stored history remains in its original namespace. This attempt fails; only the next explicit user Connect may issue a new conversation. There is no hidden second issuance. A failed retirement retains the closed authority and blocks a successor rather than clearing uncertainty.

The original source/account validators and exact owner, factory ID, owner generation and issued Session are checked around store callbacks. Any creation/readback/source failure uses the same existing partial-issuance retirement-and-drain path before the factory throws. The temporary scoped store is revoked at the end of this synchronous operation.

This establishes an original app conversation record; the original store is application JSON, not the shared Hanlin SQLite store. No external transcript synchronization, shared-history equivalence, cross-app SQLite acceptance or runtime durability proof is inferred. Coherent original SDK/facade and prepared-source Composition remain required. This change has source inspection and whitespace validation only; focused app Native tests are NOT_RUN, and no fake owner/authority fixture has been substituted for the missing native admission gate.
