# ChatPanel query ownership and permission controls — V4

## Scope and source contract

Avigail / אביגיל under Orly / אורלי. Conversation `conv-472ffadb60a4481babd2e9e6b11a03e8`, agent `agent-bbc15f16811848218f616f208fa50af9`, run `chat-304f592b7a1449a296fb2cc3cc68f5b6`.

This delivery follows `52ba527408703ca41e353e062fde0198b19e2eea` on the same isolated branch, `fix/meetings-render-readiness-v4-20261214`. Only `packages/chat/ChatPanel.tsx` changes in product source. SourceReader, the server, engine contracts, auth, message writers, and lockfiles are unchanged.

The existing canonical server is the authority:

- `store._moderator` accepts host or cohost.
- `store.message_action` permits pin/unpin only to that moderator and only for a public message.
- Editing belongs to the author. Deletion belongs to the author, or to a moderator for a public message. Moderators do not acquire another author's private-message deletion permission.
- Membership/admission and audience authorization remain in the server's existing request path. UI controls grant no permission.
- `store.chat` returns an atomic `revisionCursor` with a normal/search snapshot. The live `afterRevision` change cursor remains a separate contract.

The prior UI displayed pin controls to participants and private conversations, while omitting a moderator's supported deletion control for other public messages. Its earlier-page request also lacked cancellation or context ownership. A late response could merge alpha results into beta, replace beta's cursor, or display an alpha error under beta.

There was a second ordering issue within one query: an earlier response with an older snapshot/revision could overwrite a newer message and its source location.

## Implementation

The reader of chat history now captures the room, session, identity, and query in a request scope. Changing scope or unmounting aborts the owned earlier-page request. Completion and error handling check both scope and request ownership, and a stale request cannot clear the new scope's busy state.

Search snapshots have their own revision high-water. A result older than an already accepted search snapshot is discarded, and row merging does not replace a newer message revision with an older one. This does not advance or replace the live mutation cursor. The source-card object from the accepted newer message remains intact.

Moderator controls derive from the current canonical self member, including admitted status. Host/cohost can pin and moderate public messages. Private messages retain author-only deletion, and author edit/delete remains available. A role change updates the controls. Pending sends, recipient filtering, source-opening behavior, and the writer implementation are unchanged.

## Validation performed

All component runs use the real ChatPanel, original API request function, React/ReactDOM 18.3.1, React Virtuoso 4.18.26, LiveKit Room/RoomContext from livekit-client 2.25.0 and components-react 2.9.25, and Chromium 160.0.8195.19 through Playwright 1.66.0.

The browser makes actual HTTP requests to a loopback API fixture. The fixture returns explicitly synthetic messages, roles, search snapshots, and source cards. It can hold an earlier-page response until a different query or newer snapshot has been displayed. It creates no canonical room, authority, participant, or persisted chat. The Room object is never connected. No message/action mutation or media request was performed; local read-receipt fixture requests are recorded separately in the raw request lists.

| Scenario | Baseline observation | Corrected source |
|---|---|---|
| Participant/presenter public moderation controls | Participant incorrectly has Pin | PASS: no moderator controls; own edit/delete retained |
| Host/cohost public deletion, then demotion | Host lacks Delete for other public message | PASS: controls follow canonical role, including demotion |
| Private audience controls | Host incorrectly has private Pin | PASS: no private Pin or other-author Delete; own Delete retained |
| Earlier alpha response after beta is displayed | Alpha row enters beta | PASS: old HTTP request aborted; beta cursor remains 190 |
| Earlier alpha error after beta is displayed | Error appears under beta | PASS: old request aborted; no stale alert |
| Older snapshot after newer revision/source | Corrected focused baseline reproduces rollback | PASS: newer text and source page:9 remain; old cursor does not return |
| Ordinary current-query pagination | PASS | PASS |

### Exact run accounting

The first baseline run executed seven scenarios: **5 FAIL / 2 PASS**, 9.112 seconds. Its snapshot scenario used an eventual wait, which allowed the regular poll to repair a transient rollback before the assertion. That PASS is preserved as recorded, but is not treated as proof that rollback was absent.

The assertion was tightened to inspect the already displayed newer row after releasing the old response. **Only that one baseline scenario** was repeated, using the driver's `--case` option. It failed in 3.182 seconds: the older response had replaced the newer row. The other baseline scenarios were not repeated. The original attempted driver is retained in `baseline/attempted-driver.mjs`.

The final corrected-source run used the tightened driver and passed **7/7**, 5.774 seconds. Zero browser page errors, zero media requests, and zero message/action mutations were recorded. The stale-query responses were observed aborted; the same-query older snapshot completed normally and was rejected by revision ownership. Each run closed its context, browser, and loopback server and verified unchanged tested product/server source.

The focused TypeScript 5.9.3 check passed in 4.523 seconds with zero diagnostics. `typecheck.json` records the exact command and compiler options. It checks ChatPanel and its imported dependency graph, not a full Next build.

## Receipts and integrity

| Item | SHA-256 |
|---|---|
| Baseline ChatPanel | `7d4323a1e7d0d741e5c026be35fda6ce429089c68b3825df540055ba2effe7b2` |
| Corrected ChatPanel | `1624b1d1e73b826fd1bf80bca30dbed8cfb5bd517b93bfff7324adaabfce0a1d` |
| Unchanged canonical store | `a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e` |
| Original baseline driver | `996a5b0bb6a70fde0d40312b25790e67af01472280226aa58b5df7b95d6c410d` |
| Tightened driver, focused baseline and final run | `e67ca5a4fcfc411cc6a4fb1ac840bfcf020e9bb954dfaf661aebebf184b2ccf4` |
| Fixture, all runs | `29fff080e5e78b46c4a1363634d54c6214bc9b6523d4db8e3e8c81d9b67663e7` |

Raw `result.json` and `run.log` files are kept in `baseline/`, `baseline-snapshot/`, and `fixed/`. The UTC timestamps in them are authoritative. Generated vendor-containing bundles were retained in the owned, ignored `.runtime/chat-context-v4/` directory.

A separate ignored `.runtime/chat-harness/` installed the three pinned UI/LiveKit packages with scripts disabled and without changing lockfiles. All 24 installed package name/version pairs occur in the original pnpm lock. The install took 5.56 seconds and used 52,755,968 bytes including cache, below the 200 MiB forecast. `dependencies.json` records the versions and comparison. The earlier readiness harness was read-only during this install.

## Reproduction

From the Meetings directory:

```sh
PLAYWRIGHT_BROWSERS_PATH=/opt/sentinelx-cloud-core/.cache/ms-playwright \
node tests/e2e/chat-panel-context.mjs \
  --dependencies .runtime/readiness-harness \
  --ui-dependencies .runtime/chat-harness \
  --output .runtime/chat-context-reproduction
```

To execute only the corrected snapshot scenario, append:

```sh
--case 'older search snapshot cannot overwrite a newer revision or source location'
```

The isolated UI package manifest pins react-virtuoso 4.18.26, livekit-client 2.25.0, and @livekit/components-react 2.9.25. Install with `--ignore-scripts --legacy-peer-deps --no-package-lock`; the existing runtime supplies React, esbuild, and Playwright. The raw receipt names every installed transitive dependency.

## Acceptance limits and continuation

This is focused component evidence and source comparison against the canonical permissions. It does not test server authorization enforcement, a live account, live chat delivery, room creation, RTC, Firefox, two clients, full Next, native code, a physical device, a public deployment, or TestFlight. Existing server and earlier product acceptance evidence remains attached to its original source.

MEET-B and MEET-D stay open. Integration and broader acceptance remain with Main/Codex. No alternate writer, source engine, authorization path, or shared-document editor was introduced.
