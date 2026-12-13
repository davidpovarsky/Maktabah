# Production media authorization handoff

Status: **open acceptance gate**. This note records a design review; none of these production controls was deployed or accepted during the staging work.

The current original producer remains the invitation authority. Its source is unchanged. The v2 broker issues a separate opaque, hashed API session only after successful redemption and checks membership on protected requests. Production identity and invitation issuance still require the canonical iTorah Services owner's handoff: https://app.asana.com/0/1221005219811737/1221368123156115.

## Verified upstream constraints

[LiveKit's token reference](https://docs.livekit.io/frontends/reference/tokens-grants/) distinguishes Cloud revocation from self-hosted behavior. Self-hosted removal leaves already-issued RTC credentials valid; the server can also refresh credentials during a connection. Blocking new broker issuance therefore does not establish immediate RTC revocation.

[RoomService](https://docs.livekit.io/reference/other/roomservice-api/) provides actual participant removal and room deletion. Those operations were verified in the two- and five-participant staging waves. They do not replace durable authorization at reconnect.

The [deployment guide](https://docs.livekit.io/transport/self-hosting/deployment/) places trusted TLS termination at a reverse proxy or load balancer. [Webhooks](https://docs.livekit.io/intro/basics/rooms-participants-tracks/webhooks-events/) report server events and provide signed payload validation.

## Candidate controls for the existing owners to evaluate

These are engineering inferences from the documented behavior, not upstream guarantees or completed implementation.

| Candidate | Contribution | Acceptance condition or limitation |
| --- | --- | --- |
| Canonical membership check at the existing trusted signaling ingress | Deny new connections and reconnects for ended rooms and revoked members even when a signed RTC JWT exists | Canonical service owner must define the identity/grant contract; infrastructure owner must establish that every supported signaling route passes through the check. Direct public signaling exposure would invalidate the claim. No ingress, DNS or firewall change is authorized by this note. |
| Durable revocation state plus actual RoomService disconnect | Preserve the authorization decision across transient moderation-call failure and process restart | Production integration should separate durable denial from confirmation of remote disconnection, with bounded retry and auditable outcomes. Current staging API only marks successful moderation after a successful service response. |
| Short join-token lifetime and no reissuance after removal | Reduce residual access time and retain the existing producer's narrow grants | Useful defense, insufficient evidence for immediate revocation, especially with server refresh. Do not silently reinterpret token expiry as a ban. |
| Verified server webhooks and reconciliation | Observe lifecycle, detect stale state, repair operational drift | Notifications occur after an event. Reconciliation alone cannot promise zero exposure before a new join is removed. |
| Optional future E2EE with membership-driven key changes | Additional confidentiality for approved scenarios | A separate protocol, compatibility and ownership decision; it does not replace room admission or durable chat/content authorization. |

Moving to a paid Cloud service is outside the present approved work. Editing pristine LiveKit source is also outside the integration approach. Neither was used to avoid the canonical ownership gate.

## Required proof before claiming completion

The canonical owners need a reviewable identity/admission contract and an isolated acceptance environment representing the approved public ingress. Acceptance must cover initial join, reconnect, server-refreshed tokens, host removal, room end, service unavailability, process restart and recovery. Server authority must remain independent of caller-supplied identities, and denials must fail closed.

The current media evidence deliberately says only: current connections were disconnected, and revoked API sessions could not obtain a fresh broker media grant. Immediate durable denial of previously issued RTC credentials, public ingress enforcement and physical-device interoperability remain unaccepted.
