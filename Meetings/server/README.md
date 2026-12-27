# iTorah Meetings private-staging broker

This is an additive data-service adapter for the original iTorahCommunicationKit
invitation broker. The original source is retained byte-for-byte in
`upstream_broker.py`; its provenance and SHA-256 are recorded in
`UPSTREAM.json`. It is imported for code validation, single-use redemption,
operator-issued owner tickets, participant identities, and LiveKit JWT grants.

The wrapper is intentionally **private-staging only**. A configuration without
`mode: "private-staging"` is rejected. This code does not create accounts, accept
caller-selected identities, replace the canonical iTorah Services issuer, or
authorize production deployment. The existing original v1 native grant decoder
can ignore the additive session fields; v1 rooms use open admission so their
media-grant contract is preserved. A v1 join to a v2 host-approval room is refused
with `client_upgrade_required`, before consuming its invitation.

## Run on an existing authorized host

Requires Python 3.11 or newer with SQLite, `PyJWT`, and `cryptography` when
account sign-in is on (pinned in `../deploy/site/requirements.txt`). Use a new isolated staging database; existing production-broker database
migration has not been accepted.

Store the configuration, database, uploads and owner tickets outside tracked
source, with operator-only access. Supply these configuration fields:

| Field | Meaning |
| --- | --- |
| `mode` | Exactly `private-staging` |
| `key`, `secret` | Existing isolated LiveKit API credentials; secret is at least 32 characters |
| `url` | Trusted browser/native signaling URL, strictly `wss://` |
| `origins` | Exact approved web origins, no wildcard |
| `adminURL` | Optional trusted LiveKit HTTP API origin for real end/remove operations |
| `allowLocalhost` | Explicitly permits HTTP loopback origins/admin API in isolated tests |
| `pathPrefix` | Empty, or exactly `/meetings` when a proxy preserves that prefix |
| `maxFileBytes` | Default 20 MiB; hard maximum 25 MiB |
| `maxRoomBytes` | Total retained content per room, default 100 MiB for standalone use, site installer and hard maximum 250 MiB |
| `maxSiteBytes` | Total across rooms, default 2 GiB |
| `minFreeBytes` | Free space floor on storage and database filesystems, default 4 GiB |
| `roomTTL` | Default and maximum 86400 seconds |

The process always binds loopback. A separately authorized HTTPS reverse proxy
must terminate browser traffic. Local media tests need a trusted isolated TLS
proxy for WSS; do not replace WSS validation with a production exception.

```bash
python3 Meetings/server/broker.py --db /private/staging.sqlite3 serve \
  --config /private/staging-config.json --storage /private/staging-files --port 4318
```

Only the authorized local operator provisions an original one-time owner ticket:

```bash
python3 Meetings/server/broker.py --db /private/staging.sqlite3 issue-owner \
  --output /private/new-owner-ticket
```

The ticket is written exclusively to a new mode-0600 file and is not printed.
Never embed an owner ticket, session credential or signing secret in frontend
bundles, committed fixtures, logs or screenshots.

## Sign-in with an iTorah account (off by default)

`accounts.py` lets a signed-in person open rooms without a new operator ticket each time. Guests still join by
invitation and need no account. It follows the account flow of the corrections service: authorization code with PKCE,
an Ed25519-signed access token of at most 900 seconds, and an opaque `__Host-meetings` cookie for 12 hours. Neither
the access nor the refresh token is stored; the refresh token is revoked right after the exchange. The database holds
a keyed hash of the account, never its identifier. It needs the Python package `cryptography`.

Add `accounts` to the protected configuration:

| Field | Meaning |
| --- | --- |
| `issuer` | Account server base, for example `https://api.itorah.pp.ua/oauth/meetings` |
| `resource` | Audience of this service |
| `callback` | `<web origin>/api/meetings/account/callback` |
| `clientID` | Public client ID received at registration |
| `publicKey` or `publicKeyFile` | The account server's Ed25519 public key: the PEM text itself, or a file with it |
| `secret` | At least 32 characters. Changing it disconnects accounts from their hosting permission |
| `hosting` | `invited` (default): an account's first room needs an operator ticket. `any`: every iTorah account may host |

An account can have 4 live rooms. On account deletion the account server calls
`DELETE /internal/account/data` and then `DELETE /internal/account/account` on loopback, with an `account-deletion`
token. Both end the person's rooms and delete their content. Never proxy `/internal/` publicly.

Not done yet: the account server does not offer `/oauth/meetings`, a client is not registered, and its deletion
flow does not call this service. All three change a live service and need the owner's approval.
Checked only against `tests/e2e/fake-account-server.py`.

## Authorization and durability

After a successful original invitation redemption, the wrapper issues a
256-bit random session credential. SQLite stores only its SHA-256 hash.
All subsequent API calls require `Authorization: Bearer <sessionToken>`.
The session binds one server-issued member identity and one room. Room,
membership, admission, expiry, role and content audience are checked again for
every operation. A token in a URL is not supported.

Waiting guests receive no media JWT, history, shared content or other
participants' roster. Their session supports admission polling and cancellation.
Admitted members can renew a short-lived media token with the original grants.
Client tokens have no administrative grant.

SQLite WAL stores memberships, sessions, presenter epochs, study snapshots,
history, edits, tombstones, reactions, pins, shared-content manifests, upload
progress and separate shared notes. Chat client IDs provide idempotent sends;
edits and notes require an expected revision. Presenter changes require the
expected epoch. A new canonical presenter snapshot starts sequence zero; normal
publishing continues at sequence one or higher.

Private text, source cards, files and notes are scoped to sender/owner and the
explicit recipient. Hosts cannot inspect another pair's private history.
Private content cannot be republished into group chat or room study through
those APIs. Group typing indications expire after five seconds; do not use this
endpoint to advertise private-message composition.

## API contract

All JSON errors are `{error: string}`. No internal stack, signing data,
credential or private message text is returned in an error.

### Session and room

| Method and path | Body | Result |
| --- | --- | --- |
| POST `/v1/rooms` | `{code}` | Original host grant plus v2 session fields |
| POST `/v1/join` | `{code}` | Original guest grant plus v2 session fields |
| POST `/v2/redeem` | `{code,role,displayName,title?,admission?}` | Grant described below |
| GET `/v2/session` | — | `{apiVersion,room,member,sessionExpiresAt,serverURL}` |
| POST `/v2/media-token` | `{}` | `{serverURL,token,expiresIn,roomID,identity,hostIdentity}` |
| GET `/v2/rooms/:room/state` | — | Room plus `self: Member` |
| GET `/v2/rooms/:room/members` | — | `{members: Member[]}` |
| POST `/v2/rooms/:room/invites` | `{expiresIn?:60..900}` | `{inviteCode,expiresAt,singleUse:true}` |
| POST `/v2/rooms/:room/members/:identity/admit` | `{}` | `{member}` |
| POST `/v2/rooms/:room/members/:identity/role` | `{role:"cohost"\|"participant"}` | `{member}`, host only |
| POST `/v2/rooms/:room/members/:identity/remove` | `{}` | `{member}`, moderator only |
| POST `/v2/rooms/:room/presenter` | `{identity,expectedEpoch:string}` | Updated Room |
| POST `/v2/rooms/:room/end` | `{}` | `{ended:true}`, host only |
| POST `/v2/rooms/:room/leave` | `{}` | `{left:true}`, revokes the session |

A v2 redemption grant has the original `serverURL`, `roomID`, `identity`,
`hostIdentity`, `inviteCode`, `expiresIn`, and `token`, plus
`apiVersion:2`, `sessionToken`, `sessionExpiresAt`, `admission`, and `role`.
A waiting v2 grant has `token:null`. Millisecond timestamps are used except in
the documented note records.

A Room is:

```ts
{
  roomID: string; title: string; hostIdentity: string;
  admissionPolicy: "hostApproval" | "open";
  presenterIdentity: string; presenterEpoch: string; studySequence: string;
  study: { event: StudyEventV2; shareID: string } | null;
  ended: boolean; expiresAt: number; recordingEnabled: false;
}
```

A Member is:

```ts
{
  identity: string; displayName: string;
  role: "host" | "cohost" | "presenter" | "participant";
  admission: "waiting" | "admitted" | "removed" | "left";
  joinedAt: number;
}
```

Recording stays disabled. Removal of an admitted member and ending a room
require the real configured LiveKit moderation adapter. It calls the official
RoomService endpoints with a short-lived server-only administrative JWT. If
the adapter is unavailable or the API call fails, the operation reports a
failure rather than claiming that media was disconnected.

### Persistent chat

Paths below follow `/v2/rooms/:room`.

| Method and path | Body or query |
| --- | --- |
| GET `/chat` | `before?`, `limit=1..100`, `query?`, `afterRevision?` |
| POST `/chat` | `{clientID,text,recipientIdentity?,replyTo?,attachments?:fileID[],source?:{shareID,anchor}}` |
| POST `/chat/:id/edit` | `{text,expectedRevision}` |
| POST `/chat/:id/delete` | `{}` |
| POST `/chat/:id/reaction` | `{emoji,active:boolean}` |
| POST `/chat/:id/pin` | `{pinned:boolean}` |
| POST `/chat/read` | `{messageID}` |
| GET or POST `/typing` | POST uses `{active:boolean}` |

History returns `{messages,nextCursor,unread}`, with each page in ascending
sequence order. `before` loads older pages. Message mutation returns the
updated Message:

```ts
{
  id: string; clientID: string; roomID: string; senderIdentity: string;
  recipientIdentity: string | null; text: string; replyTo: string | null;
  attachments: string[]; source: {shareID:string; anchor:StudyAnchorV2} | null;
  sequence: number; revision: number; createdAt: number; updatedAt: number;
  deleted: boolean; pinned: boolean;
  reactions: {emoji:string; identities:string[]}[];
}
```

A stable client ID is required when retrying a send. Reusing that ID for a
different payload returns an idempotency conflict. Group moderators can remove
group messages; only the author can edit. Pinning is group-only. Deletion
redacts text, source, attachments, reactions and pin state while preserving a
tombstone for history reconciliation.

### Selected content, files and study

| Method and path | Behavior |
| --- | --- |
| GET/POST `/shares` | List visible manifests / explicitly publish selected content |
| DELETE `/shares/:id` | Revoke the selected share |
| POST `/study` | Persist `{event:StudyEventV2,shareID}` before any RTC notification |
| POST `/uploads` | Create an upload from `{clientID,filename,mimeType,size,sha256,rights,expiresIn?}` |
| GET `/uploads/:id` | Owner's resumable progress |
| POST `/uploads/:id/chunks` | `{offset,bytesBase64}`, at most 256 KiB decoded |
| POST `/uploads/:id/complete` | `{}`, verify complete size and SHA-256 |
| DELETE `/uploads/:id` | Cancel and delete bytes; revoke its published shares |
| POST `/uploads/:id/retry` | `{}`, restart a cancelled upload from zero |
| GET/HEAD `/files/:id` | Authorized verified bytes, supports a single byte range |
| GET/POST `/shares/:id/notes` | List separate shared notes / add `{text}` |
| PATCH `/shares/:id/notes/:noteID` | `{text,expectedVersion}`, author only |

A manifest contains `clientID,title,anchor,rights` and optional `fileID,text,
segments,expiresIn,payloadHash,recipientIdentity`. Rights contain
`canShare:true,canCopy:boolean,license:string,sourceURL?:httpsURL`.
Source URLs cannot contain credentials, query strings or fragments and are not
fetched by the server. A source without transferred bytes must be resolved by
an authorized existing engine adapter. The server stores no private inventory.

Inline text or compact JSON segments are verified against `payloadHash`,
or `anchor.contentHash` when no separate payload hash is supplied.
This keeps the canonical complete-source content hash intact when a selected
excerpt is transmitted. Transport `fileID` identifies an upload; the anchor's
file/document identity may retain its canonical original identifier.

Completion does **not** publish an uploaded file. The client must explicitly
POST a share manifest. Download then checks room membership, admission,
audience, active share, expiry, file size and content hash. It sends
`X-Content-SHA256`, `nosniff`, an attachment disposition and a sandbox CSP.
HTML and SVG uploads are not accepted. Content licence declarations are
staging assertions; production must use the canonical rights authority.

Study v2 is validated against the shared Swift/TypeScript contract. Room and
presenter identity come from the authenticated server session; a peer cannot
grant itself a new epoch. Snapshot identity must match the explicitly
published source. Local font size and local navigation are not server state
unless deliberately published as an allowed study event.

Shared notes are distinct records and never mutate source bytes. Note records
use `id,room,share_id,author,body,version,created,updated,deleted`; their
`created` and `updated` fields are epoch seconds. This endpoint provides
concurrent comments with revision checking. Collaborative rich-document/Yjs
editing still needs the Unified Documents SDK owner's contract and acceptance.

## Concurrent website requests

The broker allows 32 ordinary requests at a time. After validation, an RTC or
NATS WebSocket moves to a separate pool of 96 channels. At two channels per
person, 40 people leave 16 slots for reconnects. This is a connection budget.
Camera capacity also depends on the media server, network and client devices.

A session can hold eight simultaneous ordinary requests and four channels.
For a direct non-loopback peer the corresponding limits are 24 and 88.
The installed broker sees the local proxies on loopback and does not treat
that shared address as an individual viewer for concurrency. The existing
per-minute redemption counter still uses the peer address. Channel membership
is rechecked every second. A fresh connection needs a valid join grant.

## Retention, backup and rollback

Room access and all grants expire no later than 24 hours. File/share TTL can
be shorter. Expired access is denied on every request even if cleanup has not
yet run. While the broker runs, a background thread checks for expired room
content at startup and at one-minute intervals, including when nobody visits.
Request checkpoints share the same lock and minimum interval. A busy sweep,
storage errors or downtime can delay physical deletion. Operators can also
run the cleanup command below.

```bash
python3 Meetings/server/broker.py --db /private/staging.sqlite3 cleanup \
  --config /private/staging-config.json --storage /private/staging-files
```

The shared quota reserves whole uploads (including a retry) before creating a
part. It counts retained UTF-8 data, including revoked shares, notes, chat,
board snapshots and operations, plus row and file overhead. A quota refusal
uses HTTP 413 and a free-space refusal uses 503. Both return
`service_unavailable` for the existing reader. SQLite can reuse freed pages
without shrinking its database file. Ending a call leaves permitted read-only
history and boards available until expiry.

Back up the isolated SQLite database using SQLite's online backup API, together
with the private upload directory and the exact source revision. Preserve the
current working service and database before replacing a staged version.
Rollback restores that matched source/database/file set and its original
configuration. Never rollback signing credentials through committed files.

## Evidence and remaining acceptance

Run the focused local suite from `Meetings/tests/server`:

```bash
python3 -W error::ResourceWarning -m unittest test_meetings_server -v
```

The suite covers invitation reuse/concurrency, v1 compatibility, waiting
admission, identity/room separation, durable restart, presenter transfer and
replay, shared wire vectors, private chat/files, history/cursors, conflict
handling, transfer interruption/retry/integrity, expiry, separate notes and real
loopback HTTP behavior. The original producer's unchanged seven broker tests
were also run separately; source equality is checked by the new suite.

These results do not establish public RTC connectivity, physical-device
acceptance, iOS media/capture behavior, canonical production identity or rights
integration, or load capacity. Those remain release gates. No endpoint should
be promoted to the public canonical route until its responsible owner accepts
that integration.

### Verified RoomService method grants

The server-only moderation adapter uses a 30-second `roomCreate` grant for `DeleteRoom`, and a 30-second `roomAdmin` grant scoped to the target room for `RemoveParticipant`, as specified by the [official LiveKit RoomService API](https://docs.livekit.io/reference/other/roomservice-api/). These credentials never enter participant responses. Participant join tokens retain `roomCreate: false` and `roomAdmin: false`. The generated-media acceptance driver verifies that moderation actually disconnects participants from the isolated normal-mode LiveKit server.

### Self-hosted RTC revocation gate

Removing a member revokes their broker session and denies further media-token issuance. The real RoomService call disconnects their current RTC connection. [LiveKit documents that self-hosted deployments do not invalidate already-issued participant JWTs](https://docs.livekit.io/frontends/reference/tokens-grants/), including on permission updates. Therefore immediate, durable denial of cached RTC credentials is not an accepted property of this staging implementation. Canonical production authorization must resolve this gate without editing pristine LiveKit source or claiming Cloud-only revocation support. Broker/history/content authorization remains independently checked on every request.

### Historical chat changes and atomic cursors

An initial regular `GET /v2/rooms/:room/chat` includes `revisionCursor: number`, captured in the same SQLite read snapshot as the history response. Store that cursor after applying the response. Older-page and search requests must not advance it.

Poll `GET /v2/rooms/:room/chat?afterRevision=N&limit=100` for changes. It returns `{messages, nextRevision: number, hasMore: boolean, nextCursor: null, unread}`. Changes are ordered by increasing durable revision, including edits, deletion tombstones, reactions and pins on old messages. Apply each page by message ID and revision, then advance to its `nextRevision`; drain while `hasMore`. An empty page retains the supplied cursor. `afterRevision` cannot be combined with `before` or `query` and such requests return `400 invalid_change_cursor`.

The revision IDs are durable monotonic event IDs, independent of original message sequence. Exact room and private-recipient filters apply to history, deltas and the initial high-water query. A room/revision index supports bounded keyset polling. The four dedicated delta tests cover old mutations beyond 50 messages, private isolation, edits between pages, and initial snapshot consistency under concurrent writes.

Latest verification: 42 backend unittest methods passed together with ResourceWarning treated as an error; one method consumes all 33 shared Swift/TypeScript wire vectors. The original unmodified producer suite separately passed 7 tests. See `../tests/server/latest_result.json`, `chat_delta_result.json`, `wire_compatibility.json`, and `media-acceptance-summary.md` for exact scopes and hashes.

### Installed room uploads

The site sets `roomFiles` to the broker's mount of the dedicated upload
volume. The signed create response binds the provider's session UUID to a
broker room. The loopback guard asks the broker for a durable reservation
using the same runtime credential it forwards. Never expose
`/internal/pnm-storage` or forward unknown API paths directly to Fiber.
Global and per-room totals include unsettled writes and measured directories.
The guard keeps an uncertain reservation until expiry. End-of-room deletion
by the provider is backed by the broker's expiry sweep, including late writes.

When changing the pinned server, review its router, asynchronous writers,
SID format and converter arguments together. The three PATH wrappers stage
output on tmpfs and check the 96 MiB reservation before copying, allowing
for concurrent page batches and metadata. Keep this bound synchronized
with `pnm.reserve`. No room-file code path should write without admission.
