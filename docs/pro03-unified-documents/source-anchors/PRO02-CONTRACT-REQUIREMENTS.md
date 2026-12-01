# Draft source-provenance requirements for PRO-02

Status: proposal for the shared SDK owner; not a frozen shared schema or an implemented shared storage contract.

## Existing source contract to consume

The source payload is already part of `TorahAnnotationEnvelope` version 1. Its `source` object comes from the original Otzaria Annotation Exchange ledger, with typed SQLite cells, tags and `snapshotSHA256`. PRO-03's adapter intentionally introduces no replacement source envelope.

The SDK must retain that source object without rewriting it into the small projection. When retaining or forwarding an untouched received envelope, retain its exact original bytes. Unknown columns, source extensions, locator JSON keys and future envelope versions must survive even if the chosen editor cannot interpret them. A known locator or display title does not authenticate provenance or authorize access.

## Requested SDK seam

| Need | Expected shared-owner decision |
| --- | --- |
| Opaque native provenance | A versioned, namespaced attachment carrying the existing original payload; avoid a second lossy canonical source representation |
| Identity | Keep the original annotation UUID and stable backend/work/position references; define the qualified account/space/document mapping without changing the original annotation ID |
| Unsupported content | Retain exact native provenance bytes, unknown keys and rich-body bytes independently of the active editor |
| Display | Permit native display labels separately from authoritative identity, including RTL/LTR and accessibility text |
| Source navigation | Carry the original V2 navigation intent/URL as a convenience, with typed source metadata retained; URL text alone is insufficient |
| Word selection | Preserve both original UTF-16 ranges and exact quotation bytes; the current public V2 route reaches a segment but does not encode the word range |
| Source revision | Keep original annotation snapshot hash and provider catalog/text revisions distinct |
| Reverse association | Attach an existing shared document to a source selected through Otzaria's original native selector and admitted source path; no title-derived or URL-derived identity |
| Conflict/apply | Original local witness, revision token, CAS, ledger/outbox and scope admission remain mandatory for writes |
| Legacy records | Missing native locator is an explicit unresolved state; opt-in reversible migration must not invent a book or first line |

## Consumer-side API already available

```swift
// Existing ledger remains the only producer of the local optimistic witness.
let nativeSource = try OtzariaSourceAnchorBridge.exportSource(from: localWitness)
let unchangedSourceObject = nativeSource.originalMetadata

// Import retains unsupported envelopes and their exact original bytes.
let imported = try OtzariaSourceAnchorBridge.importEnvelope(receivedEnvelopeBytes)
let retainedEnvelopeBytes = imported.originalBytes
```

These are app-internal types. They do not define the shared SDK's public Swift names, package, document ID, account/space types, attachment key or transport. PRO-02 owns those decisions and must return the version, exact SHA and test receipt to PRO-03 before wiring.

## Required acceptance evidence at integration

Demonstrate that creation in Otzaria and editing in each other original editor retains the original metadata and document identity; reverse association must use an existing Notebook/Pinkha document. Verify Hebrew text, non-BMP characters, diacritics, repeated quotation, renamed display titles, unavailable/stale source and future unsupported provenance. Compare exact source/envelope bytes where unchanged, and test native current source/rights admission at navigation. No SDK-only or codec-only result counts as acceptance of the three applications.
