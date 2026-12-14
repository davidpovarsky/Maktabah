# Original Meetings session cleanup — 14 December 2026

After integrating the first V5 product cohort at `5de2b3c16a228abb67c7c8fa7d9462944137311b`, source review found that MeetingsApp unmount disconnected RTC without calling the original canonical leave route. Explicit leave awaited two SDK disconnects before that route, so a rejected disconnect skipped canonical cleanup and produced an unhandled rejection.

The fix adds one stable releaseSession callback for both paths. It drains the existing owned connection chain between two bounded-by-SDK disconnect attempts, catches a rejected disconnect, and then attempts the original room/session-bearer leave request. Unmount captures and clears the original active session before cleanup. This preserves one membership release and fences a late connection via the existing generation checks. The server API, original account, media consent and issuer are unchanged. A failed HTTP leave is still handled as it was previously; these component results do not claim cleanup after browser termination or loss of the network.

## Actual regression

The actual original MeetingsApp and React component, including its lifecycle effects and original request API, runs in Chromium160.0.8195.19. Only external RTC, prejoin and unrelated panels are controlled boundaries, and the HTTP authority is a local synthetic fixture; this is not real LiveKit/server/account acceptance. The committed boundary source documents every substitution. No live room, device permission, provider or shared document write is used.

- Baseline: **4 FAIL / 3 PASS**. Connected unmount and pending-connect unmount did not release canonical membership. Explicit leave and unmount with the first disconnect rejecting skipped canonical leave, retained the controlled connection, and each emitted an unhandled rejection.
- Fixed: **7 PASS**, zero page errors, all contexts/browser/server closed, actual source unchanged during the run. The exact driver/fixture/boundary hashes match between baseline and fixed receipts.
- The existing normal leave, cancellation of an in-flight redemption and StrictMode cleanup without a session already passed and remained passing. They are not counted as newly reproduced failures.
- The first harness setup used the wrong relative component import and failed before a browser test. Its setup-attempt1.log is retained separately. The import was corrected before the real baseline; no product assertion was changed between baseline and fixed.

Source SHA-256: before `075d50394275ba3db2388a9a915d7646da9668fe7d2d64988387243ab5b3b3ed`; fixed `e2adb1613358c92fbaa4fca586b9b035da4697eae55cf8ceb68174dc1a145629`.

Reproduce from Meetings with `node tests/e2e/meeting-session-lifecycle.mjs --dependencies <pinned esbuild/Playwright root> --output <new evidence path>`. Original component/browser dependencies were read from the retained V4 readiness-harness. Both raw bundles remain under `.runtime/session-lifecycle-baseline02` and `.runtime/session-lifecycle-fixed`. Earlier Notes and build1881239/Firefox acceptance remains valid at its original source scope and was not replayed to create this regression result. Current-source production build and real two-client acceptance are recorded in the subsequent build/Firefox receipts.
