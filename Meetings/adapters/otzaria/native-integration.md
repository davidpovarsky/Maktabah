# Native iTorah Meetings integration handoff

## Scope and ownership

The new sources extend the original `iTorahCommunicationKit`. They do not alter `CommunicationSession`, its tested connection/cancellation lifecycle, the v1 topic, the native reader, application settings, package manifests or pinned LiveKit dependencies.

Attach `StudySharingTransport` to the already-owned `CommunicationSession.room`. Do not create a second Room for study sharing. Starting and stopping this adapter does not connect/disconnect the call or change camera/microphone permissions.

Files:

- `Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudyShareContract.swift`: additive v2 wire contract and reducer.
- `Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/ContentAvailability.swift`: chosen-source lookup protocol and native resolution.
- `Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudySharingTransport.swift`: original LiveKit Room delegate/RPC integration and canonical API adapter.

## Verified original SDK API surface

The implementation was checked against the exact existing official Swift SDK revision `d7fa66c27009e15b04ccec7807fbd928a2e473ff` (2.21.0), not an inferred current API:

- [Room multicast delegates](https://github.com/livekit/client-sdk-swift/blob/d7fa66c27009e15b04ccec7807fbd928a2e473ff/Sources/LiveKit/Core/Room%2BMulticastDelegate.swift): `add(delegate:)` and `remove(delegate:)`.
- [Room RPC registration](https://github.com/livekit/client-sdk-swift/blob/d7fa66c27009e15b04ccec7807fbd928a2e473ff/Sources/LiveKit/Core/Room%2BRPC.swift): throwing asynchronous registration and asynchronous unregistration.
- [Participant RPC](https://github.com/livekit/client-sdk-swift/blob/d7fa66c27009e15b04ccec7807fbd928a2e473ff/Sources/LiveKit/Participant/LocalParticipant%2BRPC.swift): `performRpc` with participant identity, method, payload and timeout.
- [Room delegate](https://github.com/livekit/client-sdk-swift/blob/d7fa66c27009e15b04ccec7807fbd928a2e473ff/Sources/LiveKit/Protocols/RoomDelegate.swift): current data-reception signature and reconnect completion.
- [Data publish options](https://github.com/livekit/client-sdk-swift/blob/d7fa66c27009e15b04ccec7807fbd928a2e473ff/Sources/LiveKit/Types/Options/DataPublishOptions.swift): topic and reliable delivery.

No LiveKit source was edited or copied into a replacement engine.

## Canonical service integration

`StudyCanonicalAPIClient` accepts only the existing `https://api.itorah.pp.ua/meetings` broker and receives an asynchronous, scoped session-bearer provider from the original iTorah account/meeting integration. It does not create accounts, exchange owner tickets, embed credentials or treat the LiveKit media JWT as an account credential.

The concrete routes are:

| Operation | Existing canonical route |
|---|---|
| Authorized current state | `GET /meetings/v2/rooms/{roomID}/state` |
| Persist selected study event | `POST /meetings/v2/rooms/{roomID}/study` with `{event,shareID}` |

The client uses an ephemeral cookie-free URLSession, sends the session bearer only in the Authorization header, refuses redirects, escapes room path segments, bounds responses and validates the exact persisted event response. The server remains responsible for membership, selected-share rights, presenter identity, epoch, ordering and durable storage.

A source event is committed through the canonical service before its v2 reliable RTC notification is published. If notification delivery fails, `StudyPublicationReceipt.realtimeDelivered` is false while `persisted` still identifies the successful durable commit. A caller must not treat that result as an uncommitted event or create duplicate content as a retry.

Incoming RTC events are invalidation hints. The adapter reloads authenticated canonical state before updating the reader; a peer cannot publish an arbitrary uncommitted source or promote itself with a new epoch. Late joins and reconnects load the same authoritative state. A service refusal clears the study adapter and invokes the temporary-content cleanup callback.

## Host wiring

The existing native application owner supplies:

1. The existing connected Room and canonical room ID.
2. The account integration's meeting session bearer provider.
3. An original-engine implementation of `StudyContentEngineLookup`.
4. The original reader's source-opening callback and room-scoped temporary-content cleanup callback.
5. Actual supported content types and an authorized transfer-size/origin policy.

Construction uses these injected values:

```swift
let service = try StudyCanonicalAPIClient(
    brokerURL: configuredBrokerURL,
    sessionProvider: existingMeetingSessionProvider
)
let resolver = StudyContentAvailabilityResolver(
    lookup: originalContentEngineLookup,
    policy: authorizedContentPolicy
)
let sharing = StudySharingTransport(
    room: communicationSession.room,
    roomID: issuedRoomID,
    service: service,
    resolver: resolver,
    supportedContentTypes: actualReaderContentTypes
)
```

These names describe injected integration values; they are not claims that corresponding account or reader accessors already exist in the consumer.

The app must keep the adapter above reader navigation, call `start()` only after the original call is connected, and call `stop()` when leaving the sharing session. Collapsing a call panel does not require stopping it. `stop()` detaches only this adapter's delegate and RPC method and preserves the existing call.

Sharing, following and availability disclosure all start disabled. The original UI must expose explicit actions for `setSharingEnabled`, `setFollowing` and `setCapabilityConsent`. Personal navigation calls `setPrivateAnchor`; it does not publish. A publishing action must reference a share ID already approved and stored by the canonical service.

## Content identity and native resolution

The current v1 reader book key is insufficient to invent an edition, version or hash. The reader/content owners must provide those from actual canonical engine data. Do not generate placeholder Torah IDs or silently equate editions.

`StudyContentEngineLookup.availability(for:)` receives only one explicitly selected anchor. It has no API for enumerating a participant's private library. Return verified local, exact mapping, authorized remote or consented-transfer facts from the original engines.

The resolver first opens an exact local source without transfer. A different edition requires a verified mapping. If a selection is present, the native mapper must also provide the exact source selection and mapped target selection; original UTF-16 offsets must never be applied to a different edition. The native reader must disclose the edition change when accepting a mapped result. Otherwise resolution falls through to an authorized exact remote source or a bounded transfer with sender consent, receiver consent and licensing permission.

The reader callback receives an original-source anchor and a resolution. For a mapped result, use the target local handle, target location and mapped selection from the resolution, not the original coordinates. The callback owns actual original-reader opening and must honor copy/read permissions from its canonical selected-share adapter.

`onClearSharedContent` must clear only transient room-scoped content and handles. It must not delete the user's original books, documents or private notes.

## Scoped RPC negotiation

The native method is `itorah.study.source.v2`. A presenter can query a connected participant about the currently persisted chosen source. The receiving adapter authenticates the actual LiveKit caller against current canonical presenter identity and matches the exact selected source/location before consulting the original engine. Capability disclosure requires explicit consent and returns no filenames, titles or inventory. This method is separate from file delivery and durable history.

## Acceptance boundaries

The core v2 contract was compiled from actual sources on Mac1 using Swift 6.4 and passed 33 shared wire decisions, nine reducer cases, unchanged v1 behavior and three Swift-to-TypeScript re-encodings. The TypeScript core/resolver/transfer suites passed 71 tests and strict typechecking.

New native transport/resolver tests are prepared in `ContentAvailabilityTests.swift` and `StudySharingTransportTests.swift`. Their execution status belongs to the integration owner's current evidence; merely adding them is not a pass. The real native test requires the existing isolated LiveKit acceptance server and its scoped test credentials. It exercises actual original SDK RTC/RPC with controlled canonical/reader fixtures. If that environment is absent it is skipped and must be reported as untested.

Portable contract success or this SDK fixture test does not establish full native app compilation, production account acceptance, real licensed-corpus mapping, real missing-source transfer, physical iOS media/permissions, or TestFlight availability. Those gates remain with the reader, SDK, services and release owners. This additive cohort must not delay the existing release.
