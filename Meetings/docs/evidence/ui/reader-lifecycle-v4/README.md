# SourceReader search and effect lifecycle — V4

## Delivery scope

Avigail / אביגיל under Orly / אורלי, conversation `conv-472ffadb60a4481babd2e9e6b11a03e8`, agent `agent-bbc15f16811848218f616f208fa50af9`, run `chat-304f592b7a1449a296fb2cc3cc68f5b6`.

This change follows the independently recorded layout-readiness delivery `50ea15dffc46d29573601454fdddaadb145fe9f5`, on PR137 / `d0d10e0540553f015df0c5fbdfebebec979d992e`. The source change remains confined to `apps/meetings/components/SourceReader.tsx`. It neither changes the engine contract nor changes MeetingsApp, the room server, RTC, native adapters, or dependency lockfiles.

The current app configuration explicitly enables React StrictMode. The first readiness delivery preserved one pending navigation for ordinary production effects, but its unmount cleanup did not reset the corresponding navigation token. React 18 development effect replay therefore cleared the pending request and did not recapture it. The new cleanup resets that token so the live setup can apply the requested position after actual layout is ready.

The existing PDF search also accepted every asynchronous result. A scan could publish an old query, overwrite a newer result, or move the reader back after a newer navigation. Rejected text extraction escaped as an unhandled promise rejection.

## Source changes

- Each search has a generation and a captured document, content identity, and query. Query/document changes, a newer search, and unmount invalidate the earlier generation.
- Every awaited page or text operation checks that ownership before continuing or committing results. Only the current request changes the searching state or reports a search error.
- Search errors have separate state from file/load/render errors and appear through the existing reader alert.
- A completed scan may expose its result buttons, but it automatically navigates only if the anchor, navigation revision, and visible scroll position still match the place from which the user started the search. Independent reading remains at the current position.
- Effect cleanup resets the consumed navigation token along with its pending restore and timers, allowing StrictMode setup replay to initialize a fresh pending restore. The normal once-per-navigation restore behavior is preserved.

## Actual validation

One new component suite was executed against the preceding delivered source and then against the correction. The driver and fixture are byte-identical between those two runs.

| Scenario | Baseline 50ea15d | Corrected source |
|---|---|---|
| React StrictMode replay retains a pending 65% PDF restore | FAIL: fraction 0 | PASS: fraction 0.649905 |
| Query changes while text extraction is pending | FAIL: old Page 2 results | PASS: no stale results or navigation |
| New search completes before an older search | FAIL: old Page 2 overwrites Page 3 | PASS: Page 3 remains, only Page 3 published |
| Navigation while a scan is pending | FAIL: moved back to Page 2 | PASS: Page 3 and scrollTop 527 retained |
| Current text extraction fails | FAIL: unhandled rejection | PASS: visible error, no unhandled rejection |
| Ordinary search succeeds | PASS | PASS |
| Unmount during a pending scan | PASS | PASS |

Baseline: **2 PASS / 5 FAIL**, wrapper execution 10.558 seconds. Corrected source: **7/7 PASS**, wrapper execution 8.585 seconds, zero page errors. Both runs closed their browser context, browser, and loopback server; both receipts verified that the tested product source remained unchanged during execution.

In the independent-reading scenario, the results bar changes the available viewport from 582 to 552 pixels. The physical scroll position is unchanged at 527 pixels; its normalized fraction consequently changes from 0.25 to 0.246492. This is not a claim that a fraction remains numerically identical across changing viewport dimensions.

The focused TypeScript 5.9.3 check passed in 3.357 seconds with zero diagnostics. Its exact compiler options and command are in `typecheck.json`. It checks SourceReader and its imported dependency graph, not a full Next build.

The earlier eight readiness scenarios were not repeated. Their receipts remain in `../reader-readiness-v4/` and describe the earlier exact source.

## Harness boundaries

The suite runs the actual SourceReader component, React/ReactDOM 18.3.1 in development mode, PDF.js 6.5.438, and the matching real PDF worker. It renders a synthetic three-page PDF in Chromium 160.0.8195.19 through Playwright 1.66.0. The fixture labels are alpha, needle, and omega.

For deterministic races, test code holds one outgoing `GetTextContent` worker request and later forwards that same request unchanged. For the error scenario, test code throws once at that same request boundary. No PDF results are fabricated, no search implementation is duplicated, and the production source is not instrumented. The raw baseline intentionally records the injected extraction failure as an unhandled rejection; the corrected run records its normal UI handling.

This is **component regression evidence**. There is no room, broker, API account, LiveKit connection, other participant, or message recipient in these runs. It is not two-client, full-app, Firefox, native, iPad, physical-device, public-network, TURN, TestFlight, or release acceptance. Those product gates stay open for their coordinated owners.

## Reproduction and integrity

From the Meetings directory, with the already pinned isolated dependencies and installed browser cache:

```sh
PLAYWRIGHT_BROWSERS_PATH=/opt/sentinelx-cloud-core/.cache/ms-playwright \
node tests/e2e/source-reader-lifecycle.mjs \
  --dependencies .runtime/readiness-harness \
  --output .runtime/reader-lifecycle-reproduction
```

The dependency setup is documented in the preceding readiness evidence. This delivery installed no additional packages and changed no lockfiles. The baseline is the parent commit `50ea15dffc46d29573601454fdddaadb145fe9f5`; use an isolated checkout to compare it.

| Item | SHA-256 |
|---|---|
| Baseline SourceReader | `ae216d833ef8f90a186e58b4f76c51bbf9e82756113f911e80e4ca015d7a6453` |
| Corrected SourceReader | `bc24cbf21f51069372670da9a7b402fbbcf9ac894ba7cc04da60f561e078a2ca` |
| Driver, both runs | `5177ea4da1f3e0139e1abc019f5941fdcd9c96496ada9d058ae28ad1945a046c` |
| Fixture, both runs | `f077b7f56b7cc6892340905528c197a07930ae5d6336e5b601131852ddca2b4e` |

Receipts are `baseline/result.json`, `baseline/run.log`, `fixed/result.json`, `fixed/run.log`, and `typecheck.json`. Their UTC timestamps are authoritative. Generated vendor-containing component bundles were retained under the owned, ignored `.runtime/reader-lifecycle-v4/` directory instead of being committed. The original source checkout and older evidence were left intact.

## Continuation

The source branch is `fix/meetings-render-readiness-v4-20261214`. Main/Codex can integrate the two scoped SourceReader commits without taking over a new engine or RTC implementation. Product tasks remain open: this delivery is a source correction with focused evidence, not a completion claim for Meetings or Nim.
