# Share retry after an explicit rights change

## Product issue and correction

A completed or cancelled upload remains bound to the rights chosen when the original upload was created. After a publication error or cancellation, changing the license or copy checkbox in ShareDialog previously reset the share client ID but retained that upload. The next attempt reused the old upload while sending the new rights, so the existing canonical publisher rejected it.

This correction invalidates the current upload reference when the effective trimmed license or copy choice changes, resets the visible transfer progress, and uses the existing scoped cancellation path for an unfinished upload. A subsequent submit creates an upload carrying the newly selected rights. A retry without changes keeps the original upload and client ID. Completed uploads are not deleted by this change; their original expiration/retention applies.

Only `apps/meetings/components/ShareDialog.tsx` changes product behavior. The broker, store, upload API, permissions, bytes, source identity, and original publisher are unchanged. This is the user's chosen file-sharing UI; it does not enable MEET-D shared document writes.

## Original contract inspected

- `server/store.py:create_upload` binds the selected rights into the upload record and rejects conflicting idempotent input.
- `server/store.py:publish_share` requires a complete upload owned by the authenticated member, checks its content hash, and compares the upload's original rights with the share rights. A mismatch is rejected with HTTP409 and `rights_mismatch`.
- `server/store.py:retry_upload` restarts the same cancelled upload; it does not rewrite its rights.
- `packages/communication-web/api.ts:uploadFile` reuses the provided original upload for status/retry and creates a new one only when no prior upload is supplied.

Unchanged API SHA-256: `744ac314d61ec63c93e4f4bdbf2e6310680934d66935b6d01d9769e6a1db329d`.
Unchanged store SHA-256: `a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e`.

## Focused browser acceptance

The exact same driver and fixture run against the actual ShareDialog, React18.3.1, React Aria, original request/upload helpers and synthetic selected file:

| User operation | Original source | Corrected source |
| --- | --- | --- |
| Publication fails, license changes, user retries | FAIL | PASS |
| Publication fails, user disables copying and retries | FAIL | PASS |
| User retries publication without changing the selected rights | PASS | PASS |
| User cancels transfer, changes license and retries | FAIL | PASS |

Baseline: **3 FAIL / 1 PASS**, with the three affected operations never completing successfully before their finite UI deadline. Fixed: **4 PASS**, zero page errors or media requests. The first two changed-rights cases create exactly two uploads with the correct final rights. The cancelled old transfer remains cancelled, with no retry of its old ID. The unchanged case creates exactly one upload and retains the publication client ID.

The HTTP service in this harness is explicitly synthetic and loopback-only. It validates the selected bytes/hash and mirrors the inspected original rights-equality boundary; it does not execute the production broker/store or create a real room/account. No third-party files, messages or permissions are accessed. Each context, browser and server closes after its finite run. Raw baseline/fixed receipts are retained byte for byte.

- Original ShareDialog SHA-256: `95c8e63818192f71e7523a342b733213687ce6c05b89556bcc17c8eb28c343d1`.
- Corrected source SHA-256: `71328656a58ab2499a3379df7e3d6779210752d1f67282ef2d35a394d3035931`.
- Same driver SHA-256: `9247501505ff613c1176cbcac3fdf6c49d6dcc423271986aa375ba329845a157`.
- Same fixture SHA-256: `d41ecdba307ef4edf805cbe8db9c4a205c424bda6790309951e065fa3e1e73f7`.

Command from Meetings:
`node tests/e2e/share-rights-retry.mjs --dependencies <existing isolated harness runtime> --output <new evidence directory>`.

## Type check and evidence scope

The full existing Web TypeScript project passed with TypeScript5.9.3, `--noEmit --incremental false`, exit0 in9.271seconds, no diagnostics. The product, API and store hashes were unchanged during the check; see `typecheck.json` and its raw empty diagnostic log.

No additional Firefox, live RTC, production build or deployment was run for this small UI change. The prior production build1911131 belongs to74b5eb6, and the Firefox7/7 proof belongs to1881239/d3a3534e. Both remain preserved and separate. This source and focused acceptance are delivered through the existing development branch and PR137; public/native/owner/document/signing/TestFlight acceptance remains open.
