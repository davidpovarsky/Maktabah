# Presenter handoff and removal, 20 December 2026

Integration 50a6ca3dbcba4493dce1adb8319a12510a5fbd60 merges the server fix 33fe5c731c65a58b009a7bce20b40561fcc80074 on top of the earlier independent QA record. The browser used the original build 7 standalone artifact KbrCkfTD9306jucNVBCWe with sync-denial-dist index SHA256 8b56a1fa5dac77be9d50c8721b308ab360255d0815c00a93f96e182b1f0dcf31. The private ingress in run-2700132 routed its internal admission and channel checks to the updated broker on 4328. Existing room APIs and data remained on the canonical fixture. No production service changed.

The prior transfer returned 200 but the guest channel closed on an exact role mismatch. A follow-up bootstrap returned 502 pnm_unavailable. Both logs were preserved. Subsequent host and guest bootstrap succeeded. Intermittent startup availability is not certified. The fix limits transport equivalence to participant and presenter, which receive identical non-admin credentials. The original moderator checks, room permissions, origin checks and signed admission are unchanged. The fallback /validate origin denial was not relaxed. Five runtime admission tests passed, including invalidation on a cohost transition.

Chromium 160.0.8195.19 ran two clients in an isolated namespace. The host stayed able to edit. The admitted guest initially could not edit. Both presentation transfers returned 200, the guest gained edit permission, then lost it on return. The guest changed the 3D scene and both clients reached revision 2. The original rectangle gesture did not publish a change, so that attempt remains inconclusive for 2D. A separate rerun using an unobstructed canvas region created a second rectangle, revision 2 on both clients, with both peer connections still connected. The host returned to the presenter role, and the guest became read-only again. This proves sequential edits in the tested rooms only.

The first separate removal test exceeded the 4-second primary-button timeout. A new two-client run via the same secondary join path as the handoff proved removal 200, guest LiveKit and NATS closure, guest chat 401, old credential verification 403 and a connected host. The temporary broker and controller exited, the namespace disappeared, MariaDB confirmed shutdown at 03:56:51 UTC, and the pre-test static symlink and nginx settings were restored.

## Private evidence digests

The original failures remain under qa-pnm-1220. Rerun logs are under meet-pnm-boundary-private. No credentials or raw session artifacts are published.

    9e7ee650222771e5386f89775c6d810fe827c680e4e73209aac647993898df94  ../qa-pnm-1220/handoff.log
    4721299f8c90c45f0f4eb6e7b0cc78f043d3cbbdfbf728a2fecabbf00bd91d4d  ../qa-pnm-1220/freshpresenter.log
    7288c657121a2ec728df13834b4d6de6d3494b50844640a62a65f809396511a6  ../qa-pnm-1220/handoff.cjs
    09c760996eea3016f8a853203c8edc3944e59c011d05eb47283c6a214ae9d075  ../qa-pnm-1220/handoff-rectangle.cjs
    78fce69f52d921383502cb6097410db1728c85393be8c223450f5b26833ee569  handoff-fixed.log
    19981e9ef986854204c51fc582f95211ab6edb2648081a5f4841cfbb27dcb203  handoff-rectangle.log
    464d99b64b4d4ea72743bdcdc4b69c1e3c3d7c8f84edf520bfb44fcac4644864  revoke-floor.log
    19b52c73baa86c79299ad608d8530574929a957c974fa71bc4305f67ed56a408  revoke-floor2.log
