# Session cleanup: production build receipt

This is the second V5 product change, on source commit `74b5eb679642e4495cb064bde3aaf001b7480784`.

## Product behavior and focused acceptance

`MeetingsApp.tsx` now drains its owned RTC lifecycle and calls the existing canonical `leave` endpoint for the captured original session during both explicit leave and React unmount. A rejected disconnect no longer skips the canonical release. Existing generation fencing and the original session token, room, writer, and permissions remain in use.

The unchanged actual React/MeetingsApp component harness reproduced **4 failures / 3 passes** on the parent and passed **7/7** on this source, with no page errors. See `../../ui/session-lifecycle-v5/REVIEW.md` and its raw baseline/fixed receipts. The RTC, prejoin, and unrelated UI boundaries are controlled test doubles; HTTP is a synthetic loopback fixture. This does not claim live LiveKit transport, membership-server execution, real account acceptance, or guaranteed delivery after browser termination/network loss.

Source SHA-256: `e2adb1613358c92fbaa4fca586b9b035da4697eae55cf8ceb68174dc1a145629`.

## Actual production build

- Started: 2026-12-14 17:20:48.021093 UTC.
- Finished: 2026-12-14 17:23:49.541522 UTC.
- PID: 1911131; duration: 181.52 seconds; exit: 0; timeout: false.
- Build ID: `3YYHewe4TirIupfOLZLam`.
- Command: pinned pnpm 10.18.2 `build`, invoking the original upstream verifier and `next build apps/meetings`.
- Original sources: 39 byte hashes unchanged before/after, including this product change; 20 dependency metadata/version records unchanged.
- Node v24.22.0; Next 15.5.29; React 18.3.1; TypeScript 5.9.3; LiveKit client 2.25.0.
- Upstream LiveKit Meet remains pristine at `489508e43b4a8fb6bce1137b48cd029e20d940b8`, tree `a22afb6589fa6a1de0ac8920b01638aaeac51114`.
- Original served `pdf.worker.mjs`: SHA-256 `43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9`.
- Build log SHA-256: `31b4fc63fa36fc32dfc66d444b44ac0796c48d45195c0f771fb64077d2fdd9de`. The raw log is preserved byte for byte.
- Original packager capture exit: 0. Frozen artifact receipt SHA-256: `040d864342d4cd1b3187398bbfa21cddadf794dc15da721534b322d75b6f08ba`.
- Artifact binding SHA-256: `61b9264563a0a75167b85ba2bdc9c9d1224d286dab65c8e08a8c2d755cefd11f`.
- Entry capacity: 8,516,128,768 bytes MemAvailable; 42,609,917,952 bytes disk free.
- The owned build process had exited on readback. No deployment or long-lived runtime was created.

`executed-wrapper.py` is the actual wrapper used for this run, retained without changing the receipts. The accepted prior `.next` output was preserved at `.runtime/accepted-build1881239-next`; only its cache was reused for this new build.

## Evidence boundaries

The separate original seven-gate Firefox run belongs to build **1881239**, source `d3a3534e`, and the integrated evidence head `5de2b3c`. It was not rerun or relabelled as acceptance of this cleanup change. This phase adds the focused lifecycle baseline/fixed checks and a fresh production build/type check. No new candidate assembly, browser end-to-end run, public deployment, Native/device, signing, or TestFlight acceptance is claimed.

All previous failed build/setup attempts and old Firefox evidence remain retained. PR137's pre-existing unavailable `bismillah-100/jules-pr-reviewer` action remains a separate CI blocker. Safe integration goes to the existing development branch `feature/itorah-meetings-study-20261213`; the PR base and release gates remain unchanged.
