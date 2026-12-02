# Immutable reviewed API source, candidate V3

Base: c908ff2c24f0b78e2317949f293da373f472e2cd.
Scope: the two app-owned Action boundary files listed in MANIFEST.json.
V3 differs from V2 only by the ActionTextRef initializer argument order in
sourceLocator(ActionWorkRef): original position precedes catalogRevision.
No product source has been compiled in this lane yet. Menus' original-provider
compilation discovered this correction and retains its failed attempt.

Facade APIs on the existing source-owned facade:
- publicCatalogWorks(_:invocation:) async throws -> [LibraryWork]
- publicReference(for: TextLocator, invocation:) async throws -> ActionTextRef
- sourceLocator(for: ActionTextRef, invocation:) async throws -> TextLocator
- sourceLocator(for: ActionWorkRef, invocation:) async throws -> TextLocator

Foreground forwarding:
ActionLiveBackendBridge.publicReference(for:invocation:) uses existing shared.

Public identity is original numeric book:<ID>. Private canonical file paths stay
inside source/provider identity proof. publicReference accepts either actual
provider representation (canonical or numeric), proves original supplied,
canonical and numeric owner roundtrips with expectedBookId: 0, preserves the
original legacyLine including zero, and grants no independent routing right.

Catalog projection uses one original fetchAllBooks identity snapshot plus the
current original catalog, unique positive IDs/canonical roots and collision
rejection. It does not perform a DB resolve per catalog row. Empty supplied pages
return empty after the original invocation/backend/count guards without reading
the catalog or DB. Selected input requires the original owner proof separately.

Caller must preserve its original source/window/request observation across calls.
All existing Core, codec, model, mapper and LibraryTextSectionWindow contracts
remain unchanged. No new store or source provider is introduced.

Portable dependency closure:
The full actual facade (not a rewritten facade) compiles with the original
LibraryBackendModels, ActionAppIdentityBridge, LibraryTextSectionWindow,
OtzariaReadingUnit, OtzariaLineAnchor, OtzariaReadingUnitDescriptor,
ReaderDestinationResolver, OtzariaRelationshipClassifier and original Core.
The private ActionLiveOtzariaWorkIdentity enum is extracted unchanged from the
retained live file. Its original lookup/fetchAllBooks, source selection/profile
and generation APIs may be bound to the peer's actual SQLite implementation.
The current independent source-control driver and explicit synthetic boundary
declarations are in the worktree Tests/HQ/system-integration/otzaria-public-identity.
Those evolving controls are not acceptance evidence in this snapshot.

Core dependency receipt 6a2451006c30ffe256c3ff945f6114b55d6d6e397dbafa8891e61afbc6da3503:
31 original inputs. Menus independently confirmed all 31 hashes match its
already-qualified R4 Core + Background dependency pair; no old suite is needed.
If these two product hashes change, this snapshot remains historical and a new
version must be supplied; do not silently substitute later worktree bytes.
