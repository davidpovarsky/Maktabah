# Meetings V5 source integration — 14 December 2026

## Product and original histories

Original Meetings head `d0d10e0540553f015df0c5fbdfebebec979d992e` is retained. The three non-fast-forward integration commits preserve the complete original V4 web4aed1911, nativeb4e88b87 and Firefox2da36e45 histories. `source-continuity.json` proves the complete native SDK tree, ChatPanel and Firefox driver are identical to those original scopes. Existing source/evidence was not replaced. Original reader adapter fda28f12 belongs to the separate Otzaria consumer PR143 and was recovered without merging its unrelated application history here.

The new product fix is `d3a3534e4161670863ab698b2d488243952fcd9c`: SourceReader shared notes retain new drafts, isolate actual room/session/source lifetimes, fence late replies and duplicate submissions, and use the canonical Note acknowledgement and revision. The original broker/writer/authentication and API remain unchanged. The actual component regression reproduced5 failures before the fix and passed7/7 afterward with identical harness/fixture hashes. See `../ui/notes-lifecycle-v5/REVIEW.md` and `API-CONTRACT.md`. This does not enable shared document writes.

## New build and preserved earlier attempts

- `final1867349`: real build timed out at220s during Next trace collection after compilation/typechecking. It remains a failure, with source39/dependencies20 unchanged. Its partial build is retained at `.runtime/failed-build1867349-next`.
- `final1876637`: real warm build completed0/79.94s. Its measurement wrapper incorrectly sampled the minified PDF worker while the original route and packager require the unminified worker. The original raw source/result/artifact receipts are retained unchanged; this attempt is **not eligible for candidate assembly**. Its artifact is retained at `.runtime/unqualified-build1876637-next`.
- `final1881239`: a new actual warm build captured the correct served `pdf.worker.mjs` before and after the build. It completed0/146.741s; source39/dependencies20 stayed unchanged, original upstream was pristine, and the original unchanged packager captured the frozen artifact. Build ID `Rmui-eoWrysAqOc1KCZhh`; product source `d3a3534e4161670863ab698b2d488243952fcd9c`. Executed wrapper sources are retained beside every result.

The strict original packager assembled and verified2139 regular files,26 symlinks and90,794,818 file bytes. Manifest SHA-256 `e95b6816dbf917fa68d271150a29b7abfd0ddb14fd74396e4f02cc2f1b3405cc`; payload inventory `63bc4e957f59abd99cc472b64a79a1de18b847d113ba4d6d6f92ee77882da9d0`. The candidate and its original manifest stayed byte-identical before/after runtime. It is retained at `.runtime/candidates/meetings-v5-1881239`. The manifest retains its original NOT RUN field; actual acceptance is recorded separately below, not inserted retrospectively.

## Current-source Firefox acceptance

`tests/e2e/firefox-current-source.py` accepts an explicit current build/manifest binding and uses the original V4 browser driver byte-for-byte (SHA-256 `78b7241e5101f5029e7af4bf3b704f7c7cdad23a4df0303db8d5de7a76a70fc8`). All seven original assertions, thresholds, browser defaults and ownership/cleanup checks remain unchanged. The original Firefox4104857/7 evidence remains historical; this new run has its own source/artifact receipts. The legacy V4 names in the unchanged browser driver are not a claim that old evidence executed on this build.

Actual current result: **7/7 PASS**, Firefox162.0, no page errors, both devices off. Checks covered real two-client RTC join, chosen sources and explicit tabs, presenter scroll without receiver echo, shared pointer, opt-out/private place and return, quiet canonical polling and sequence, and chat/reply/source-card UI. The original room was ended through its canonical API (HTTP200, canonicalEnded=true); browser and owned service processes closed.

The same retained original authority SQLite database is reached through a same-inode worktree alias; it was not copied or reset. One owner ticket/room was used,3→4 reservations within the original16/86400-second cap. HTTP uses loopback; RTC uses the measured original private ens4 interface with supported LiveKit mDNS. This does not claim hermetic network isolation, public deployment, physical devices, native app acceptance or account-provider acceptance.

- Runner: `../ui/firefox-current-source-v5-20261214T170327Z-ba6995/runner-result.json`, SHA-256 `cee4df7743b124737c0d6e7118b21a6f419dc57d5af5be252b1d7cd499a258e4`.
- Browser: `../ui/study-sync-firefox-v4-firefox-1797267814425/result.json`, SHA-256 `882810d45704b5ba4c7acdd79a39a66670e6b9deb8b02ec216aa714079808166`.

## Remaining product and release gates

MEET-A–G remain open for their complete acceptance. MEET-D still needs the authenticated Meetings target owner/provider/workspace/original document reference, live original consent/source witness and qualified original writer/native cohort. Matan's verified Hanlin HostIntegration seam does not supply document ownership. No alternate writer, permission store or sharedWrites grant was introduced.

PR137 remains the original integration route to its existing base; no protected release branch or public service is changed. Its historical Jules review failed because GitHub could not resolve `bismillah-100/jules-pr-reviewer`; that failure is retained separately from product tests. License/distribution, original issuer, Apple/native/physical, signing and TestFlight gates remain explicit.

## Follow-up: canonical session cleanup

Product commit `74b5eb679642e4495cb064bde3aaf001b7480784` fixes canonical session release on unmount and rejected RTC disconnect. The same actual component harness moves from 4 failures / 3 passes to 7 passes. Fresh production build1911131 passed with 39 source and 20 dependency records unchanged; original frozen build capture succeeded. Details: [session review](../ui/session-lifecycle-v5/REVIEW.md) and [build receipt](../build/final1911131/README.md). The Firefox7/7 proof above remains scoped to build1881239; it is not acceptance of the follow-up source. Root reviewed the source, original leave/LiveKit contracts and test boundaries before development integration.
