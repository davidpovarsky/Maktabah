# File and PDF UI acceptance — isolated build 149491

Owner: עמית · Meetings Content & SDK. Existing coordinated frontend: `http://127.0.0.1:4317/`. Build `8E-Qbs_zpVWEAim7IIoqO`, Chromium 160.0.8195.19. This worker did not start/restart a service or build, change product code, activate media, or record a trace.

## Accepted gates

Nine assigned content gates are accepted from **eight passing gates in the first run plus one focused corrective run**. The first report's failed observer assertion is preserved; it is not silently rewritten as a successful run.

| Gate | Actual evidence | Result |
|---|---|---|
| Upload cancel/retry | First chunk was held only in this test context; the user-facing Cancel action left the owned transfer cancelled and published no share. Explicit retry completed the same transfer ID. | PASS |
| Actual PDF renderer | Original two-page PDF, 1307 bytes. PDF.js canvas 480 × 624 had 4872 non-white ink pixels; real text layer contained 4 spans. The host reused verified upload bytes with 0 file GETs. | PASS |
| Second participant PDF | An admitted viewer explicitly clicked Follow presenter, then received exactly 1 GET/1307 bytes with the fixture SHA. | PASS |
| Page/search/zoom | Next/previous reached the actual pages; full-document search found BETA-FIXTURE on page 2; host zoom increased canvas width and did not change viewer zoom. | PASS |
| PNG reader | Original checkerboard PNG, 315 bytes, rendered at 128 × 96 natural pixels; viewer bytes matched SHA, host made 0 file GETs. | PASS |
| UTF-8 file reader | Original 204-byte Hebrew with niqqud and English text rendered byte-faithfully; same-fetch browser arrayBuffer SHA matched fixture/manifest/storage; viewer 1 GET, host 0 GET. | PASS after observer correction |
| Exact cached content | Viewer switched away and reopened the exact PDF twice, with 0 additional file GETs. | PASS |
| Integrity refusal/recovery | Only the test viewer's one authorized response was replaced with a one-byte corruption. The reader displayed an error and no PDF canvas. Removing the test interception and reopening recovered the correct PDF. | PASS |
| Authorized late join | A new guest used an invitation generated through host UI, was admitted, then explicitly followed the persisted PDF on page 2; one exact-byte transfer and actual rendered page 2 were verified. | PASS |

Setup and room cleanup are not counted as additional product tests. Root-owned general chat, follow, presenter, reconnect and permissions suites were not duplicated.

## Exact fixture identities

All fixtures are generated in the driver and explicitly labelled TEST ONLY. They are original acceptance data, not Torah corpus content, invented book IDs or final product content.

| Fixture | Bytes | SHA-256 |
|---|---:|---|
| Two-page PDF |1307|`3ffdfb05ed5dbac808d8a2c8a8b221bc8e81bbded2dbcfef7d14d94ccff3b65f`|
| PNG checkerboard |315|`a5ec2122182fd762cd919efd6d329f3075ec8bf6e7b450b00e47981985070cc8`|
| UTF-8 text file |204|`4ba95eaa47033f8468960708150f12f0cf9b1ee4f4c806823ccef7bb61a39338`|

## UTF-8 observer correction

The first run completed the real text render and its exact DOM text assertion, but the Playwright `response.body()` observation reported 319 bytes and SHA `55f3beb7084059017c7550c0c59b3bc124b11b23551199d7f48590c23ccad301`. An initial chat update incorrectly described that value as the published hash; this was corrected after inspecting the owned isolated upload and manifest.

The actual upload metadata, server file and published content hash all matched the 204-byte fixture. A single focused rerun observed the **same fetch** using `response.clone().arrayBuffer()` inside the browser, with no extra network request. That observation returned 204 raw bytes and the correct SHA. The parallel debugging-protocol body representation still returned 319 bytes and the earlier different SHA for `text/plain`. This proves the failed assertion concerned the observation path, not altered product bytes. No product integrity check or content was weakened or changed.

The driver now takes byte integrity receipts from the in-browser raw response and keeps the automation body hash as explicitly secondary diagnostic evidence. The other eight gates were not rerun.

## Original receipts and independent screenshots

- First run: [result.json](content-ui-1797120393410/result.json), with original failure preserved.
- Focused UTF-8 run: [result.json](content-ui-1797120683362/result.json).
- Consolidated accepted gate mapping: [content-acceptance.json](content-acceptance.json).
- Driver: `Meetings/tests/e2e/content-ui.mjs` (run from Meetings; `--focus=utf8-file` repeats only that gate).

The reviewer directly viewed the original screenshots of PDF search/page 2 and local zoom, PNG rendering, authorized late-join page 2, the original text-file failure capture, and the focused successful UTF-8 reader. These show actual application rendering, not generated illustrations. Original screenshot SHA values are retained in each report.

## Cleanup and limits

Both owned test rooms ended through the host UI. The first run closed its 3 browser contexts; the focused run closed its 2 contexts. Each consumed owner ticket file was removed. Invitation/session values were kept in protected local storage or memory and excluded from output, screenshots and traces. The shared stack and other workers' rooms were left running.

The test ran concurrently with integration acceptance. Its elapsed time is not a product performance baseline. The cache gate concerns exact shared files in the current web room; it does not establish installed Otzaria corpus resolution, edition mapping, native engine integration, or cross-room persistence. These results do not establish physical-device, public Internet, installed Safari/Edge, LiveKit media, screen-reader or production account acceptance. The separate visible-prejoin-label gate remains open until the next coordinated build.
