# SourceReader renderer readiness — 14 December 2026

## Candidate and scope

Base: `d0d10e0540553f015df0c5fbdfebebec979d992e` (PR137).
Branch: `fix/meetings-render-readiness-v4-20261214`.
Owner: אביגיל, delegated by אורלי in `conv-472ffadb60a4481babd2e9e6b11a03e8`.
Product file: `Meetings/apps/meetings/components/SourceReader.tsx`.
Tested product SHA-256: `ae216d833ef8f90a186e58b4f76c51bbf9e82756113f911e80e4ca015d7a6453`.

This is a downstream Meetings component correction. No upstream Meet, native SDK, server, room authority, lockfile, integration branch, signing or release was changed.

## Problem and correction

The previous effect applied an accepted scroll fraction as soon as file bytes arrived. An image had not acquired its intrinsic dimensions at that point, and PDF.js had not finished painting the selected page or its text layer. The saved fraction was applied to a placeholder or to the previous page height.

The component now binds payload, image and PDF state to the selected content. A navigation creates one pending restore tied to its source/location/page; image load or the current PDF render completion makes it eligible. The request is consumed before writing scrollTop. A subsequent local zoom or repaint does not replay that navigation. Interim layout scrolls and the restore itself do not publish an anchor echo. A newer navigation replaces the pending request, scope changes invalidate stale work, and unmount clears pending timers. Cancellation is rechecked after asynchronous PDF text extraction and cache writes.

## Actual evidence

The component harness bundles the actual SourceReader and its original content cache/API/i18n modules, React 18.3.1, ReactDOM 18.3.1, lucide-react 1.91.0 and PDF.js 6.5.438. Playwright 1.66.0 drives the retained Chromium 160.0.8195.19 binary. It uses generated, explicitly synthetic PNG and two-page PDF files in an isolated loopback page. The actual PDF worker is served with a controlled initial delay. There is no account, broker, room, LiveKit, message recipient or media permission.

The original component baseline completed in 9.956 seconds: **3 PASS, 5 FAIL**, with no page errors. Image and PDF initial scroll stayed at zero instead of 65%; switching to the taller PDF page applied a requested 30% to the old height and ended at 19.1%; pending navigation and copying-disabled PDF restoration also failed.

The corrected component completed in 8.913 seconds: **8/8 PASS**, zero page errors. Checks cover image/PDF readiness, changed page height, private scroll followed by local zoom, replacement navigation while the worker is loading, unmount cancellation, cancellation by a navigation without a scroll target, and PDF rendering with copying disabled. The cancellation case uses PDF in the corrected driver to ensure an actual delayed-load window; the original baseline used an image. Therefore the reports are separate runs, with seven identical scenario bodies and one improved cancellation fixture, not an invented eight-for-eight controlled comparison.

Focused TypeScript 5.9.3 checking of SourceReader and its actual imported modules passed in 3.236 seconds with no diagnostics. The original project dependencies and lockfile were not changed; the narrowly pinned harness packages are under ignored `.runtime/readiness-harness`.

- [Original raw result](baseline/result.json), with its [attempted driver](baseline/attempted-driver.mjs) and [attempted harness](baseline/attempted-harness.tsx).
- [Corrected raw result](fixed/result.json) and [run log](fixed/run.log).
- [Focused typecheck](typecheck.json).
- [Image](fixed/image-restored.png) and [PDF](fixed/pdf-restored.png) component captures.

Both browser contexts and browsers closed, and the owned loopback HTTP server closed. Product hashes were unchanged throughout each run. The generated component bundles remain in the ignored runtime directory, identified by the hashes in the receipts; no vendor bundle is committed.

## Limits and next integration

This closes the demonstrated **component** readiness defect. It does not establish two-client synchronization, full Next application behavior, Firefox ICE, Safari/iPadOS, actual Otzaria content, account identity, public Internet/TURN, physical-device accessibility, native integration, signing or TestFlight. MEET-C and the parent product tasks remain open for their remaining acceptance gates.

Codex can integrate this branch and the independent native/Firefox changes in dependency order. Reuse the previous room/SDK evidence only within its original source and scope; perform a new targeted application interaction check for this changed renderer at the coordinated integration gate.
