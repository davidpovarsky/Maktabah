# iTorah Meetings web adapter

## Source ownership and upstream reuse

The pinned, unmodified `upstream/livekit-meet` submodule is the official LiveKit Meet source. The room mounts the original `KeyboardShortcuts` component and uses the original `useLowCPUOptimizer` hook. The official `PreJoin`, `RoomContext`, `ParticipantTile`, `TrackToggle`, `MediaDeviceMenu`, `StartAudio`, `RoomAudioRenderer`, and room/participant/track hooks manage real media through `livekit-client`. These are runtime dependencies, not copied visual mockups. Upstream source remains unchanged.

The separate iTorah adapter provides invitation redemption, explicit initial device consent, host admission, canonical roles, source-centered navigation, authenticated content transfer, retained history, and room lifecycle. The upstream SettingsMenu/MicrophoneSettings, Debug, and PageClientImpl are intentionally not imported because their extra integrations have not passed iTorah consent/dependency acceptance; no paid noise processor is enabled. A product accessibility wrapper supplies a persistent label and localized device-menu names to the untouched PreJoin prefab. Light muted text uses #5c6b63 with computed contrast 5.146:1 on the background, 5.566:1 on paper and 4.857:1 on the soft surface; real browser verification is a separate gate. A capture guard protects text editing from the upstream microphone/camera shortcuts; their original component is not edited.

## Session and authorization boundaries

Only the same-origin `/api/meetings/v2` route can reach the fixed `MEETINGS_BROKER_ORIGIN` (loopback staging default `http://127.0.0.1:4318`). It never accepts an upstream origin from a request. MEETINGS_WEB_ORIGIN is the exact configured browser origin (default http://127.0.0.1:4317); Origin validation does not rely on NextURL loopback alias normalization, Host, or forwarded headers. Only the verified configured Origin is forwarded to the broker. Session and media tokens stay in memory, bearer headers, and room connection arguments. Tokens are never rendered, logged, persisted to browser storage, or placed in query strings. Invitation links use a fragment, cleared from history after intake; only a deliberate clipboard action reveals a generated guest link. Production identity still depends on the canonical iTorah Services owner gate.

Camera and microphone start disabled. PreJoin devices require user action. The selected choices are applied once per session; retries and SDK reconnections do not turn devices back on. An in-flight redemption is generation-scoped, allowing immediate re-entry with a fresh invitation without a stale finally handler clearing the new request. A cancelled redemption is drained: any late committed session is explicitly left and cannot trigger a connection. Connections use one Room, a serialized promise chain and generation fencing; leave returns the UI immediately while room cleanup drains. A failed connection retries the existing authenticated session instead of consuming the single-use invitation again. Canonical room_ended/room_expired (410), revoked membership and expired sessions terminate the waiting/active/reconnecting lifecycle and clear its cache. The classifier is scoped to canonical session and room requests; an expired file alone never ends the room.

RTC study packets are validated hints only; they cause an authenticated canonical room refresh. A peer can never grant a presenter epoch or directly navigate a following reader. Monotonic core state gates snapshots, and private navigation pauses following. Only an explicitly presented public source broadcasts subsequent presenter movement. Private manifests cannot enter the study broadcast path.

## Content integrity and privacy

Shared files have stable hash-derived source identities. `manifest.fileID` is an authorized room-scoped delivery handle; it is not the canonical book identifier. Uploaded bytes are SHA-256 checked. Downloads check the payload hash when an excerpt differs from the full canonical source hash. The room memory cache stores verified payload bytes only, has a 24 MiB bound and expiry, and is cleared on leave, revocation, permission loss, or an explicit user action. A cached excerpt is never advertised as a complete local source.

The reader handles real text and segmented sources, exact uploaded PDF via PDF.js, and uploaded images. Empty and unavailable sources are stated honestly. It does not synthesize a Torah library. Selection offsets use UTF-16 within the actual selected location, excluding UI labels. Personal typography, line spacing and zoom do not send study events. Notes are separate records and never edit a source book.

Chat reads and mutations use the canonical authenticated API. Private views filter to the exact sender/recipient pair, with the server retaining authority. Typing is group-only and is never published while composing privately. Retry preserves the client message UUID. History bootstraps from an atomic server revision cursor; revision-ordered delta pages reconcile edits/deletions even outside the latest 50 messages. Search and older-page cursors never advance the live mutation checkpoint. Only room/identity/recipient-scoped text drafts use sessionStorage; media credentials do not.

## PDF worker

PDF.js and its worker are the exact installed `pdfjs-dist` 6.5.438 package. The same-origin `/pdf-worker` route serves `build/pdf.worker.mjs` from that package using fixed normal/standalone runtime roots and verifies its SHA-256 before responding; Next output tracing explicitly includes the worker, package metadata and Apache-2.0 license. No third-party CDN or runtime download is used.

- Worker bytes: 2,248,830
- SHA-256: `43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9`

## Validation status

TypeScript strict checking passed after the current lifecycle, canonical refresh, stable file identity, payload hash, selection and pointer changes. Production build and real browser/device acceptance must be recorded separately with their exact source revision; this document does not claim browser, public network, native physical device, release or deployment acceptance.

## Chosen-source availability and chat transport hints

The room registers the existing `itorah.study.source.v2` RPC through `SourceCapabilityBridge`.
The settings choice is off for each new session. A participant may permit the presenter to
check only the current, canonically selected source. The presenter action lives beside each
admitted participant. The UI never exposes a library or file inventory. The answer checks
exact source identity and location against authorized room manifests already held by the UI,
or a room-scoped SHA-256-verified cache entry. PDF location coverage comes from the actual
PDF.js document page count; an excerpt is never treated as the complete source. No content
download is initiated by an availability query. The server is queried again for current
presenter, epoch, selected share, and authorization before an RPC answer can be accepted.

Deleted or expired canonical shared state clears shared follow state and shared cache access.
Independent reading retains its private anchor. RTC packets cannot revoke or replace
canonical shared state.

After successful canonical public chat mutations, `ChatStreamHints` sends the exact JSON
`{"protocolVersion":1,"roomID":"<current canonical room>"}` on LiveKit Text Stream topic
`itorah.meetings.chat.changed.v1`. The message never includes message content, recipients,
message IDs, or private conversation activity. Private mutations send no RTC hint. Receivers
validate the sender's current RTC membership, exact fields, room, and a maximum of 256 UTF-8
bytes. Streaming reads are bounded and aborted on timeout, oversize, disconnect, or unmount.
Refreshes are coalesced and serialized through the authoritative REST mutation cursor.
The ordinary poll and reconnect recovery remain active; RTC provides no message storage.

The focused chat transport contract suite has 10 passing cases in
`tests/contracts/chat-stream-hints.test.ts`; its receipt is
`docs/evidence/contracts/chat-stream-hints.json`. This is protocol evidence, not a browser,
physical device, public deployment, or native application acceptance claim.

The official PreJoin hover background is supplied by the downstream CSS variable
`--lk-control-hover-bg`. Official LiveKit source remains untouched. The previous runtime
label/terminal build receipt is retained under `docs/evidence/build/final315923`.

## Modal cancellation and participant composition

React Aria owns the Settings and Share modal focus scopes. The downstream Share adapter
blocks keyboard dismissal while a share is busy, matching its disabled Close button, while
keeping the explicit Cancel action reachable. Cancel and unmount abort the current request
and advance a generation fence. Late upload progress, responses, cache completion and
callbacks cannot reopen content or update a newer operation. Cleanup of a known incomplete
upload is bounded and best effort. An already committed canonical POST is not rolled back
by cancelling its client response; the UI explains this and leaves normal source removal
under server authorization.

Closing a side panel by its Close action or Escape returns focus to that panel's rail action.
Share preserves React Aria's connected opener when possible. If the opener was replaced,
a successful share falls back to the new reader heading and a cancelled share falls back to
the Share rail. Targets must still belong to the mounted room and the same session.

StudyParticipantTile composes the official ParticipantTile, VideoTrack, TrackMutedIndicator,
ConnectionQualityIndicator and participant placeholder. LiveKit still owns track rendering,
mute state, speaker state and quality; the adapter supplies the canonical room display name
with a public-name fallback, camera-off initials and readable metadata. Opaque participant
identities are never used as a caption. Tile backgrounds and foregrounds are explicit in both
themes so media overlays do not inherit low-contrast page text colors. No upstream source
or media engine is edited. Focus, delayed-response cancellation and two-participant visual
acceptance for this change are recorded separately by tests/e2e/focus-share-ui.mjs.
