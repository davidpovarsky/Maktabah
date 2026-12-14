# Shared notes lifecycle — 14 December 2026

The actual SourceReader component at merged V4 commit `119c8b9c92910e0356e431061e663b0b2e99139b` reproduced five failures in seven browser scenarios. The same unchanged driver and fixture passed all seven after this product change. Original Firefox/build410485 evidence is retained at its original scope. These results are separate synthetic HTTP component acceptance.

The fix scopes the panel to its actual room, participant, session and source; cancels its outstanding requests when that scope disappears; fences duplicate submissions immediately; consumes only the submitted draft revision; and applies the original server Note acknowledgement without a stale follow-up history replacement. Continued edits retain the acknowledged expectedVersion. Poll snapshots merge by canonical note version, including deleted rows, so older observations cannot replace newer revisions. The notes route, bearer authorization, author restriction, expectedVersion CAS and original server writer are unchanged. This does not enable MEET-D shared document writes.

## Actual evidence

- `baseline.json`: 5 FAIL / 2 PASS. Failures: new draft erased, previous source draft leaked, duplicate POST, continued edit erased, and a history GET after unmount. Stale-poll and current-error cases already passed; they are not claimed as newly reproduced failures.
- `fixed.json`: 7 PASS, no page errors, no media requests, source unchanged, context/browser/server cleanup recorded.
- The exact driver and fixture hashes match across both results. Chromium 160.0.8195.19; Node24.22.0. Actual React/SourceReader/request code is used. The isolated HTTP fixture implements the original Note response and expectedVersion interface; it is not a live room, canonical server acceptance or external provider result.
- SourceReader SHA-256 before: `bc24cbf21f51069372670da9a7b402fbbcf9ac894ba7cc04da60f561e078a2ca`; after: `3c3f1069587c887ed74c6d50d6c972e1f3bae148959b22752d2d4f40814968a8`.

## Reproduce

From Meetings, run the committed `tests/e2e/notes-panel-lifecycle.mjs` with `--dependencies` pointing to a directory containing the pinned React, esbuild and Playwright packages and `--output` pointing to a new evidence directory. The harness refuses to reuse an output directory. Set PLAYWRIGHT_BROWSERS_PATH to the installed browser cache if required. The current retained dependency root is `/mnt/development/projects/meetings-web-avigail-v4-472ffadb/Meetings/.runtime/readiness-harness`; it is read only. Raw run bundles remain in this worktree `.runtime/notes-v5-baseline` and `.runtime/notes-v5-fixed`. No original worktree, artifact or evidence was modified.
