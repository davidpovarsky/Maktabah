# SYS-R5 original existing-note consumer boundary

Status: **implementation dependency remains open**. This is an evidence-only handoff, not a completed feature or a native acceptance report.

## Exact inspected sources

PUBLISHED-API-AUDIT.json binds published Maktabah 3114f2e0510961b53d87801fc6aaa7e5d4292ec5, UnifiedDocumentsSDK 2918b61e2fd394eb029513bacc457cdfebda64a7, original Git blobs and current consumer hashes. Its SHA-256 is 5645a55af3b6f557073ceb743111bf39d09924ed2da33f8a5e8970d8e7556f1d.

The original AnnotationStore.makeLocalAnnotationEditor session already supplies genuine same-transaction source/revision/version checks, mutation-ID replay, original ledger/outbox, and truthful cancellation versus committed-without-ownership outcomes. Save preparation requires an actual supported RichBody; preview text is not authoritative content.

The published plain-write guard checks identity and refuses rich/unknown envelopes. AnnotationRepository.updateAnnotationRow then updates by row ID without expected revision, source witness or mutation ID. Using it for a background existing-note edit could overwrite an intervening plain edit.

The genuine rich mount requires AnnotationOriginalEditorSourceObservation backed by main-scene live Study workspace mapping. The original iOS rich entry is excluded in extensions. Share/Intents targets omit the complete original session, persistence, mount, framework and resource closure.

## Requested original-owner delivery

Deliver the original plain existing-note conditional read/prepare/save boundary, or the genuine extension-safe rich editor lifetime/factory and exact target closure. The plain path must preserve canonical saved UUID/alias, source/revision/version CAS, stable mutation-ID/digest replay, original transaction/ledger/outbox and cancellation/commit semantics. It must refuse rich/unknown envelopes without rewriting their bodies and preserve unsaved drafts on refusal.

OTZ-PRO-01 does not modify shared editor, storage engine, schema or operation ledger. No private store, invented rich format, simulated main-scene owner, unconditional row update or create-as-edit fallback is proposed. UnifiedDocumentsSDK native Space operations are a distinct backend and do not replace local annotation CAS or original editor UI.

## Reserved consumer flow

The six reserved files, relative to Source/ChavrusaText/SystemIntegration, are:

- Writes/Integration/MaktabahBackgroundUserDataService.swift
- Writes/Intents/MaktabahUserDataIntents.swift
- Writes/Presentation/MaktabahCompactNoteEditor.swift
- Share/Writes/MaktabahShareWriteSession.swift
- Share/Writes/MaktabahSaveShareView.swift
- Share/Writes/MaktabahSaveShareViewController.swift

The consumer resolves the canonical existing note, captures the original session/snapshot, retains its draft and mutation ID, mounts the genuine editor, prepares one conditional intent and publishes the actual result. Host removal retires ownership; refusal preserves draft/content. Exact target membership follows the owner's delivered closure through the unchanged generator.

The Save extension already contains the original compact reader/search/source panels. The separate original Copy Source completion addition is consumer work and does not provide the missing conditional-edit API.

## Coordination and verification

Concrete owner requests are in [G1](https://app.asana.com/0/0/1221057340829918), comment1221076284795047, and [G4](https://app.asana.com/0/0/1221057624104943), comment1221076374642331. The active [G3 lane](https://app.asana.com/0/0/1221057425238990) was notified in comment1221076418005384. Earlier request1221075055047741 remains preserved.

This handoff performs no tests, SDK build, native execution or product edit. Existing create/favorite evidence and the separately published new unsaved Hanlin-draft producer remain distinct. SYS-R5 stays open.
