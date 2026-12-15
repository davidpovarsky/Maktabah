# Shared study contract v2

This downstream package extends the existing native v1 study-position protocol. It does not change v1, LiveKit source, account permissions or the reader.

- Study events use topic `itorah.study.anchor.v2`. `protocolVersion` is `2`.
- `presenterEpoch` and `sequence` are **canonical decimal UInt64 strings**, including values above JavaScript's safe integer limit. Never convert them through `number`.
- An anchor includes engine, stable book, exact edition, source version, SHA-256 and location. These must come from the canonical content adapter or an explicitly selected file. A book title is not identity.
- Selection offsets are UTF-16 units against the exact content identity. Resolving an offset against a different edition requires a verified map.
- Event identity, room, epoch and authenticated transport sender are checked before accepting state. The server remains responsible for authorization; validation is not authorization.
- Only the authenticated canonical room-state response may call `applyPresenterGrant`. Receiving a peer data packet must never grant a role or presenter epoch.
- Following defaults to false. A paused follower still receives the latest shared anchor without changing the private reader. Returning to the presenter applies that latest anchor.
- Snapshots are accepted under the same epoch, ordering and identity checks. Persistence and late delivery belong to the canonical service, not RTC.
- Capabilities request one chosen source. Refusal never invokes a local lookup; the response has no titles, file paths or library inventory.
- Bounded validation rejects unknown fields, null optionals, malformed Unicode, invalid hashes and out-of-range values.

The matching Foundation-only implementation is `Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudyShareContract.swift`. Shared test vectors and an actual-source Swift probe live in `Meetings/tests/contracts`; neither successful TypeScript tests nor reading Swift source constitutes native runtime acceptance.

## Remaining host integration

The original consumer still uses v1. Its owners must provide canonical edition/source/hash information and adopt this additive contract through the existing native adapter. Do not replace engine IDs with generated placeholders. The reader adapter must also apply positions only to the content identity it actually opened and verified.

No new remote service, account system, dependency or automatic workflow is introduced by this package.
