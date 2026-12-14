# Source-opening results follow the latest user choice

## Reproduced product behavior

StudyRoom's original `open` callback reloads the authenticated shares list when the selected source is not yet in the local list. Previously that asynchronous lookup could finish after the user selected another source and replace both the newer source list and active tab. Its late failure could also show an irrelevant error over the newer choice.

A per-open generation now admits results and errors only for the current `open` request while the room view remains alive. An already-loaded source choice also advances this generation. Room cleanup invalidates outstanding source-opening results. Original source identity validation, authenticated API, server writer, canonical polling, StudyAnchor protocol and permission rules remain unchanged.

This is a narrow guarantee for overlapping original `open` calls and room-view lifetime. It does not claim to redefine ordering across every other reader/presenter operation.

## Actual unchanged-cohort browser regression

| Scenario | Baseline | Fixed |
| --- | --- | --- |
| Missing B lookup finishes after the user opens loaded A | FAIL: B replaces A | PASS: A retained |
| Missing B/C lookups return C then B | FAIL: B replaces C and C disappears | PASS: C retained |
| Old B lookup fails after the user opens A | FAIL: old error appears | PASS: stale error suppressed |
| Current missing-source lookup succeeds | PASS | PASS |
| Current lookup fails | PASS | PASS |

Baseline **3 FAIL / 2 PASS**; fixed **5 PASS**, zero page errors. Both receipts are preserved unchanged. The exact same driver, existing session fixture, existing RTC/prejoin boundary fixture and new controlled child actions are used before/after.

The browser executes the actual MeetingsApp, StudyRoom, React and original request API, and asserts the original StudyRoom tab selection and notice UI. The controlled ChatPanel child calls the same `onOpen` callback that the original ChatPanel source-card uses; it is explicitly not real chat acceptance. RTC/prejoin/unrelated panels/reader rendering use the existing controlled boundaries. HTTP is a synthetic loopback fixture containing only chosen synthetic source records. No live RTC, room authority, real source, account or shared-document writer is involved. Browser contexts, browser and HTTP server close in each finite run.

- Baseline MeetingsApp SHA-256: `e2adb1613358c92fbaa4fca586b9b035da4697eae55cf8ceb68174dc1a145629`.
- Fixed source SHA-256: `b9f7381bfb5b0250369086484746c6df1c8684cb77dee63e416c8273a06217bb`.
- Driver SHA-256: `7f4d0c8b02f96b9f5f47c394e3a2e5cd2c135143e6c249d4933eba573448e721`.
- Reused session fixture SHA-256: `a5bddf7a63ded03ad70da10d7321debeb3f59329656c36b745447fc095710576`.
- Reused controlled boundary SHA-256: `75076a2b57e53302b43956551e86115774a2963551186d7e3358c9017464b485`.
- Child-actions fixture SHA-256: `78545673f443eb71f6c1c62de2138e9597928e65bab4272c8d65020900a1aa67`.

Command from Meetings:
`node tests/e2e/study-navigation-lifecycle.mjs --dependencies <existing isolated harness runtime> --output <new evidence directory>`.

## Type check and preserved evidence

The complete existing Web TypeScript project passed with TypeScript5.9.3, `--noEmit --incremental false`, exit0 in12.53seconds and no diagnostics. Product source remained unchanged during the check. SourceReader and ShareDialog retain their already reviewed source hashes.

No extra production build or Firefox replay was run for this small callback change. Build1911131 remains tied to74b5eb6; Firefox1881239 remains tied tod3a3534e. Their artifacts, previous baseline failures and original410485 proof remain intact. The canonical-session cleanup itself is outside this StudyRoom delta. Public/native/physical/media/signing/TestFlight acceptance remains open.
