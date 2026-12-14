# Finite Firefox / LiveKit room diagnosis — Orly V4

## Status at source publication

**Prepared, syntax checked and read-only preflight verified. Full room execution is NOT RUN at this checkpoint.**

The preflight at 2026-12-14 00:48:29 UTC verified the original build, all 39 source inputs, original backend sources, exact two license fixtures and original package verifier. The canonical room database had 16 reservations in its unchanged 86400-second window and zero remaining capacity. The next natural slot observed was 2026-12-14 01:03:17 UTC. No wait loop, cap reset, alternative issuer, room or browser was launched by either preflight.

The earlier preflight is retained as a failure: the sealed candidate's original verifier refused one file-mode difference (0644 expected, 0664 observed) on next/dist/build/polyfills/polyfill-nomodule.js. All 2659 inventory entries and all file bytes matched otherwise. A private copy restored **only that recorded mode**, and passed the unchanged original verifier against the unchanged manifest. The original candidate was not modified. This reuses build 410485; it is not a new build or release. See candidate-mode-recovery.json in the sibling firefox-v4-diagnostics directory.

## Source and admission

- Original product source: a789ec61873b3dd610510779d64c23de2fc6526f; original build invocation 410485, BUILD_ID 1FesgjSldpo35fyoQir3y.
- Manifest SHA-256: a5e3b4e73ee110c1cc64cbdd74b544bc79ed01febb568dd88a06fc76a7a941fb.
- Original package verifier SHA-256: 5a2a196ae72381ab116838a8236ec44bae779894c81ba9527ba9592cc1284810.
- The seven original scroll/chat gates, numeric thresholds and exact original license fixture bytes are retained from study-sync-scroll-final.mjs SHA-256 1ed432675114685d415161c4032990bff44f941006e0e8a8e465c6718587a9af.
- Temporary Firefox profile with default preferences. No loopback preference override, no media request, no substituted LiveKit/RTC implementation.
- The original broker and canonical database are used. Admission is checked read-only before service startup and again immediately before the single original owner-ticket call.
- Fresh process receipts bind PID/start time/cmdline digest and the original source, executed artifact, driver hash and canonical database. Historical closed process receipts are not reused.

## Execution

The runner defaults to read-only preflight. The same command with --execute makes one finite attempt only when all current conditions pass:

    python3 tests/e2e/firefox-room-diagnostics.py \
      --source-root /absolute/original/Meetings \
      --candidate /absolute/exact-verified/private-candidate \
      --playwright-package /absolute/original-playwright-harness/package.json \
      --livekit-client-license /absolute/original-livekit-client/LICENSE \
      --execute

The runner uses its own private configuration, fresh local TLS certificate, private execution copy, exact original LiveKit 1.14.0 binary and original TLS proxy/backend. It starts no scheduled service. Source/build hashes, real port availability and measured resource margins are rechecked. Runtime is finite; cleanup targets only observed owned process identities. Private credentials, logs and certificates remain in ignored mode-0700 runtime storage.

The runner records final cleanup and sealed-input verification before selecting its exit code. Room creation comes from successful host redemption, not a rolling-window count difference. Owner-ticket request intent is persisted before invocation; successful issuance is recorded afterward. If the browser driver starts but completion evidence is missing, issuance/room state remains unknown rather than falsely reported absent.

## Review and proof boundary

Avigail independently reviewed the seven gates, source/fixture identity, canonical quota, symlink containment, YAML structure and process cleanup. Two reviewed reporting defects (exit code after finally, room creation inferred from count) were corrected and read back. A third persistence finding was corrected by Orly afterward; no new runtime result is inferred from that source-only correction.

The preflight receipts identify the exact source revision they executed. Later reporting-only changes passed Python compilation and Node syntax checks. A future actual run must record its own current hashes and result. A successful local direct Firefox peer test and the separately completed Firefox reader15/15 component checks do not close the full LiveKit gate.

## First execution admission and source correction

The finite attempt at 2026-12-14 01:03:52 UTC passed original artifact/source/quota checks and started its own local services, then stopped before launching Firefox or requesting an owner ticket. The browser driver refused a process command digest captured too early: livekit and TLS had transient empty /proc/cmdline bytes immediately after spawn. The original hash guard correctly rejected the mismatch. steps=[]; canonical window count11→11; all owned processes stopped and sealed verifier passed afterward. The raw runner and driver receipts are retained in their dated sibling evidence directories.

The source correction captures command bytes only after all four endpoints and HTTP200 are ready. PID/start identity must still match before and after the read, bytes must be nonempty, and the browser driver still enforces the exact captured digest. Independent review by Avigail confirmed this change and the earlier issuance-persistence correction. Reviewed runner87ce70748155d05555d9c712b989387f3e1de32fea5ec037477e0f458f5b1d18; driver78b7241e5101f5029e7af4bf3b704f7c7cdad23a4df0303db8d5de7a76a70fc8. This preparation failure supplies no Firefox/RTC outcome; a fresh finite attempt requires the original checks again.
