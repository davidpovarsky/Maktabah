# Meetings browser board proof

Run in Meetings with Node 22 and pnpm 10.18.2. This is the downstream Web editor for rooms with the board broker installed. LiveKit Meet upstream stays at 489508e43b4a8fb6bce1137b48cd029e20d940b8.

- The official MIT package @excalidraw/excalidraw is pinned to 0.18.1 and its integrity and transitive dependencies are locked in pnpm-lock.yaml. No separate diagram library, storage service or relay was added.
- The browser projects iTorahBoardKit's ordered elements into a 1600 by 1000 scene. Rectangle, ellipse, diamond, text, line, arrow, PNG/JPEG and pressure samples map to Excalidraw. Opaque properties stay attached to their IDs. Unknown kinds are locked, listed and excluded from edits. App state, cursor packets and local viewport do not enter the journal.
- Draft export on conflicting edits contains the local operation only. No automatic merge occurs for the same ID or related group/binding. Revisions are read from the room broker. The live pointer uses the lossy itorah.board.pointer.v1 room topic. Snapshot refresh currently polls every 2.5 seconds.
- This proof does not establish production readiness. Pencil brush fidelity, native binding/group editing, z-order changes, filtered undo, offline restart recovery, presenter following, real LiveKit pointer tests, five simultaneous clients and full dependency/license review remain open.

## Fixtures

Copies under apps/meetings/components/board from Modules/iTorahBoardKit, SHA-256 at import (LF).

| Source | Digest |
| --- | --- |
| Web/board.ts | d70cc974aa10bcf6e36c910801a0151843af6c6a99c0e2c4f2f7d50790d8b099 |
| Fixtures/board.json | d5bab4eb20dd20d6c5bc0c5e8abcd3aab2c3174b2e90e0576395df6b10391dff |
| Fixtures/asset.json | 592ccc99a8652a4ab62ee0007fa1b95674979a18f794efc39e9b728d94dfd42d |

## Reproduction

Install with pnpm install --frozen-lockfile, and pnpm exec playwright install chromium webkit.
Start pnpm dev with BOARD_PROOF=1 on 127.0.0.1:4317. The fixture page requires development mode. Use a separate terminal.

```sh
pnpm typecheck
node --import tsx --test tests/contracts/board-rebase.test.ts
pnpm exec playwright test tests/board --workers=1 --browser=chromium
pnpm exec playwright test tests/board --workers=1 --browser=webkit
```

board.spec.ts uses intercepted room responses for a controlled fixture and requires no server credentials. BOARD_INPUT and BOARD_OUTPUT optionally specify local JSON paths for interchange with Apple tests. broker.spec.ts starts the loopback fixture from tests/server/board_browser_fixture.py or BOARD_FIXTURE. This uses synthetic host and guest sessions on port 4318. Run sequentially. It inserts a competing operation under the same authorized host before a captured browser edit to force the two CAS cases.

The optional authorized native test requires a prepared BoardLiveTest executable in the Mac module's .build/debug directory. Set BOARD_NATIVE=1 and BOARD_MAC_MODULE to the remote module path starting with ~/ on scaleway-mac. The test forwards loopback 54318 to the local fixture for the helper lifetime only and pipes synthetic session data through stdin. It asserts that the same rectangle moved 16 points and then commits an ellipse from the browser. Do not use a live room, enable traces or capture session data.
