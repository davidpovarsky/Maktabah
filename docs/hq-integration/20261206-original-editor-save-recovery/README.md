# G4 — original captured-save recovery

Task:1221057624104943. Owner:/root/core_search. Base:b474116f4cb515190f7323c480e15d1b0ceb12cb. Initial implementation and controls; native verification PENDING at this commit.

A completed original SDK export is terminal. The old host unconditionally retired the original SQLite/source owner after any save failure and its failed-state Close path bypassed draft confirmation. The new host retains one immutable prepared intent and admits explicit retry only for exact original SQLite busy/locked/I/O/full messages, through the same still-current session. It neither recaptures native content nor changes operation ID, revision or source witness. The original ledger owns durable replay/CAS and every canonical write. Guard, ownership, schema, corrupt, binding, cancellation and unknown failures do not offer retry. A real committedWithoutOwnership/late receipt remains success; a thrown call remains unacknowledged.

Programmatic Close now requires explicit discard for an editing/unconfirmed draft, as does the visible Close path. Interactive dismissal is disabled for these states and an in-flight save. Failed-save messages and discard confirmation no longer promise that an uncertain saved note remained unchanged. Five new original-catalog messages include English and Hebrew. Lifecycle source retirement remains unconditional, and keeps captured bytes in the retained owner without granting new authority.

The Foundation coordinator is before the original Mount platform guard, in the existing downstream-owned source file and existing iOS target membership. UIKit/native SDK integration stays inside its original guard. No project, SDK, package, generated input, lockfile or SQLite implementation change is needed.

## Verification scope

New controls compile whole original host persistence/Session/Store/Repository/SQLite and the whole Mount file on an installed Mac SDK. Only the unrelated existing catalog/UI/CloudKit boundaries are doubles; native capture is explicit opaque fixture content. The 43 old local-editor tests are not replayed. Source-bound close methods run in a declared Foundation shell, including an old-source reproduction. SwiftUI wiring is a source connection check; no real gesture/rendering claim.

## Open requirements

The original SDK exposes terminal full native capture and committed-source reopen. Its MiniApps nonterminal context is not a complete canonical rich draft checkpoint/restore contract. General live switching between three original editors therefore remains open. SDK retained snapshot paths are temporary recovery evidence, not durable cross-process draft storage. This change does not close those requirements or app/UI/physical-device acceptance. Current app04ec272b and SDKf34d0ffe remain frozen; this branch is for a later reviewed integration.

## Ownership

Actual original upstream4203de5fd77beb119e5826e039be1a61325f7be0; merge basea0ed0df908a6cb38bc459d4baaeb400f447b2fc4. Mount/ProductionUI paths are absent upstream and originated downstream at3566e9d0/c7d7af56. OriginalAnnotationEditor catalog is the existing downstream resource. The only production changes are those three files. Rollback is their scoped Git revert; no schema or data migration is introduced.
