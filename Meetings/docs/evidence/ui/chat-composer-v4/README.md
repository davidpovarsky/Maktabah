# ChatPanel edit acknowledgement and draft ownership — V4

## Scope

Avigail / אביגיל under Orly / אורלי. Conversation `conv-472ffadb60a4481babd2e9e6b11a03e8`, agent `agent-bbc15f16811848218f616f208fa50af9`, run `chat-304f592b7a1449a296fb2cc3cc68f5b6`.

This source correction follows `3bb1fa051fd6cd3d6f30052e8d0a528f000e5b54` on `fix/meetings-render-readiness-v4-20261214`. It changes only `packages/chat/ChatPanel.tsx` in product source.

The existing edit request captured the current editor but cleared the live draft when its response eventually arrived. If the user changed recipient, typed more text, or cancelled and reopened the editor before that acknowledgement, the old callback cleared the newer draft. A late failure could also appear under another recipient.

## Behavior after the change

Each draft key has a local intent generation. Typing and composer actions advance that generation. The successful canonical edit still updates message history; its acknowledgement consumes only the generation that submitted it.

An unchanged submitted draft is removed from its own storage key. A newer draft or another recipient's editor is preserved. Cancelling and reopening counts as new intent even when the text is identical. If the same message remains open with newer unsaved typing, its next save uses the revision returned by the canonical acknowledgement. That keeps the existing optimistic-concurrency contract intact.

Callbacks also verify the current session before updating UI or history. A failure is displayed only for the editor generation that still owns that operation.

The request path, body shape, expectedRevision contract, server writer, authorization, live change hints, and source engine are unchanged. Successful edits remain in history even if the composer has moved on; advancing the composer does not reverse a committed edit.

## Tests actually executed

The same five component scenarios and the same fixture bytes were run before and after the correction.

| Scenario | Baseline 3bb1fa051f | Corrected source |
|---|---|---|
| Public edit completes after a private draft is written | FAIL: current private draft becomes empty | PASS: current and stored private draft retained; submitted public draft consumed |
| More typing while the same edit is saving | FAIL: newer text becomes empty | PASS: newer text retained; next save sends expectedRevision 2 |
| Old edit fails after recipient change | FAIL: old error appears under new draft | PASS: new draft preserved, no stale alert |
| Cancel and reopen with identical text | FAIL: new editor is cleared | PASS: editor and stored draft retained |
| Unchanged editor receives its own success | PASS | PASS |

Baseline: **4 FAIL / 1 PASS**, wrapper execution 3.995 seconds. Corrected source: **5/5 PASS**, wrapper execution 4.160 seconds. Zero browser page errors, media requests, or message-send requests were observed. Both runs closed their browser context, browser, and loopback server, and verified that the product and canonical server source remained unchanged during execution.

The focused TypeScript 5.9.3 check passed in 4.650 seconds with zero diagnostics. Exact command and compiler options are in `typecheck.json`. The earlier seven chat-context scenarios were not repeated and retain their separate evidence at the earlier exact source.

### Fixture boundary

This suite reuses `tests/e2e/fixtures/chat-panel-context.tsx` unchanged from the preceding delivery. It runs actual ChatPanel, React/ReactDOM, React Virtuoso, LiveKit RoomContext, and the original request function.

A loopback HTTP fixture holds a synthetic edit acknowledgement, lets real user actions advance the composer, then releases the response. The fixture records the exact synthetic edit request bodies and returns a controlled message revision. It also handles local typing/read-receipt requests. There is no live recipient, canonical room, persisted chat service, or connected LiveKit room. The fixture is test data, not an additional product writer or authorization service.

No packages were installed for this delivery. It reused the isolated runtime and the pinned UI dependencies recorded in `../chat-context-v4/dependencies.json`.

## Evidence integrity

| Item | SHA-256 |
|---|---|
| Baseline ChatPanel | `1624b1d1e73b826fd1bf80bca30dbed8cfb5bd517b93bfff7324adaabfce0a1d` |
| Corrected ChatPanel | `a6fb1660364a3715f0d29d6ba52f283ac4825f846e1952b43aecfe6a5f0a40a2` |
| Driver, both runs | `f1b0a6e9091fba5603d6308d20236b98f80526213db562422956dbc1bf62d40d` |
| Existing fixture, unchanged | `29fff080e5e78b46c4a1363634d54c6214bc9b6523d4db8e3e8c81d9b67663e7` |
| Canonical server, unchanged | `a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e` |
| SourceReader, unchanged | `bc24cbf21f51069372670da9a7b402fbbcf9ac894ba7cc04da60f561e078a2ca` |

Raw receipts are `baseline/result.json`, `baseline/run.log`, `fixed/result.json`, `fixed/run.log`, and `typecheck.json`. UTC timestamps in the receipts are authoritative. The two generated vendor-containing bundles were retained under ignored `.runtime/chat-composer-v4/`.

From the Meetings directory:

```sh
PLAYWRIGHT_BROWSERS_PATH=/opt/sentinelx-cloud-core/.cache/ms-playwright \
node tests/e2e/chat-composer-context.mjs \
  --dependencies .runtime/readiness-harness \
  --ui-dependencies .runtime/chat-harness \
  --output .runtime/chat-composer-reproduction
```

## Continuation checkpoint

Worktree: `/mnt/development/projects/meetings-web-avigail-v4-472ffadb`. Branch: `fix/meetings-render-readiness-v4-20261214`. Base: PR137 / `d0d10e0540553f015df0c5fbdfebebec979d992e`. The original checkout at `/mnt/development/projects/itorah-meetings-f3696f61` was not changed.

The delivery sequence is:

1. `50ea15dffc46d29573601454fdddaadb145fe9f5`: real image/PDF layout readiness and one-time scroll restoration; `../reader-readiness-v4/`.
2. `52ba527408703ca41e353e062fde0198b19e2eea`: PDF search ownership and StrictMode lifecycle; `../reader-lifecycle-v4/`.
3. `3bb1fa051fd6cd3d6f30052e8d0a528f000e5b54`: chat query/snapshot ownership and canonical moderation controls; `../chat-context-v4/`.
4. The commit containing this checkpoint: edit acknowledgement and draft ownership; this directory.

All product changes across this sequence remain in SourceReader.tsx and ChatPanel.tsx. The current source hashes above identify the exact continuation independently of a branch pointer. Each evidence directory records its own tested source; earlier suites are not relabeled as a new full regression run.

The owned `.storage-pin` marker remains outside git. Dependencies and generated bundles under `.runtime/` are retained for coordinated reuse. Root's separate `.runtime/root-firefox-reader-v4/` evidence is owned by Orly and must not be removed or modified by this worker. Root owns its Firefox findings and consolidation.

MEET-B, MEET-C, and MEET-D remain open. Main/Codex still owns integration and the broader product gates. Full Next, live chat and server-authorization acceptance of these UI changes, native/physical acceptance, complete shared-document editing through the original Unified Documents authority, public deployment, RTC/TURN, and release/TestFlight are outside these component receipts. No alternate writer, engine, Apple access, service authorization, or room-cap change was introduced. This checkpoint creates no scheduled or post-conversation activity.
