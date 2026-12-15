# Canonical participant display name in LiveKit media JWTs

Date: 13 December 2026. Scope: an additive display-name claim in the existing private-staging broker extension. No issuer, identity, grants, TTL, upstream source, production service, account, dependency or restart was changed.

## Observed problem and verified cause

The integrated Native/Web acceptance reported by the integration owner passed its seven cases, but the official participant tiles displayed opaque host/guest identities. The separate People panel displayed the stored display names correctly. That visual acceptance was performed by the integration owner, not repeated in this task.

Source inspection confirmed that `Store.redeem` returned the original authority's JWT and `Store.media_token` called the same `authority.jwt` function. The pinned producer intentionally builds only issuer, subject, time claims and video grants; it had no `name` claim. The canonical membership row already stores the validated, trimmed name, and `Store._member` exposes it as `displayName`.

The installed pristine `@livekit/components-react` source renders `name` when nonempty and otherwise renders `identity`. The installed JS participant implementation receives `info.name`. LiveKit's official token options document `name` as the participant's display name, and the official protocol grants type serializes it as the top-level JSON claim `name`.

Primary references:

- https://docs.livekit.io/reference/server-sdk-js/interfaces/AccessTokenOptions.html
- https://github.com/livekit/protocol/blob/main/auth/grants.go
- https://docs.livekit.io/reference/components/react/component/participantname/
- Installed source: `node_modules/@livekit/components-react/src/components/participant/ParticipantName.tsx`.
- Installed source: `node_modules/livekit-client/src/room/participant/Participant.ts`, the `info.name` assignment.

## Narrow correction

Only `Meetings/server/store.py` changed. A private helper decorates a newly minted producer JWT with `name` from the serialized persisted member, retaining the original JWT header and every other claim, then signs with the existing configured server secret and HS256 policy.

The initial redeem path reads the newly persisted member row and decorates the token only for an admitted participant. A waiting participant still receives `token: null`. The media-token refresh path authenticates the existing scoped session and resolves its member row before decorating the new original-policy token. The request body remains empty; caller-supplied `name`, `displayName` or `identity` fields are rejected by the existing HTTP schema.

The helper is internal and receives only the original authority's newly issued JWT plus the server-resolved member. No external JWT-rewriting or claim-selection endpoint was added. Opaque identities remain opaque; display names do not become identifiers or moderation privileges.

A newly issued token carries the correction. A token or currently connected participant previously created without `name` is not retroactively modified. The integration owner controls broker reload and the subsequent visual/name acceptance.

## Focused acceptance

Four tests passed in a temporary fixture, with zero failures/errors/skips:

1. Unicode Hebrew/English display name, trimming, initial host grant and refresh.
2. Waiting guest denied a token, then the admitted grant using the stored guest name.
3. Open-room and legacy initial host/guest grants using their own persisted names/fallbacks.
4. Actual local HTTP refresh rejecting asserted name/displayName/identity fields and unauthorized requests.

Every issued test grant is checked against a freshly generated original-authority grant at the same clock: header and all claims except `name` must be identical, including issuer, subject, permissions and timestamps. The unchanged TTL and a valid HS256 signature are also checked.

The four tests used temporary SQLite/storage plus one ephemeral loopback HTTP fixture. They did not use the active runtime database, a LiveKit server, media clients or production identities. No ten-person test was repeated and no active service was restarted.

## Exact source and receipt

- `server/store.py`: SHA-256 `a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e`.
- `tests/server/test_media_display_name.py`: SHA-256 `9cc51872d95bc8c9a4885d475ac8369f8c9d13c4b4ad4aafc4d937fd2575fb30`.
- `tests/server/evidence/media-display-name.diff`: SHA-256 `4afe130d877819599df5d4752b6963288e95a1f521244c3ff57963d80694b78d`.
- `tests/server/evidence/media-display-name-1797126115488353323.json`: SHA-256 `afb9d0567c1e36d86d19c2f6706941030e45800474565f357f309f1d004bb440`.
- Raw test log SHA-256: `ccaab9bd7250dfe2e76306661845140738a441525e2b61673802643502865a9d`.
- Test duration: unittest 0.958 s, runner 1.144216 s; source unchanged during execution.
- Unchanged `broker.py`: SHA-256 `999b9a09b5f56b21e1f6a89a9eb8eae520ca6df8adac68adc577f1677ecadff5`.
- Unchanged pristine `upstream_broker.py`: SHA-256 `0fd5faa7b52791f1f00ec39a3ca5464c43a8b45012fef0b8632ebeb956c98f55`.

Live UI verification of this new source is **NOT RUN in this task**. Canonical production issuer acceptance and cached-RTC-JWT revocation remain separate open gates.
