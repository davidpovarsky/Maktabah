# Original Share55 recovery — prepared, never dispatched

**PREPARED_NOT_RUN.** The original 55 Swift cases, three original unsafe controls, 35 product/fixture pins and 41 dispatched inputs were recovered. No Share parse, compile or runtime phase was dispatched by Yael. All prepared entry deadlines are expired. This packet is a continuation checkpoint, not an admission or a successful acceptance receipt.

## Preserved source and identity

The original Share product was published at `a059e7e9069097938a7b3a4c4b51ee51b50524e9`; its carrier correction is `8891f4e8b8175a0909503c20c4c874865eb6eb09`. `ORIGINAL_PACKET.tar.xz` has SHA256 `2cc3784a6f579b7d701ceeab4f681c55240245a976d05ff431ee01641ffa0955`. The recovered original files are under `original/docs/verification/2026-12-13-ariel-reader-share/`.

`CURRENT-SOURCE-EQUIVALENCE.json` records exact equivalence of all 35 pins and all three product files to observed PR138 head `93639f34ff11bebf8ea6f892835edfadd9a83b3c`. The original PINS file is SHA256 `931de0ff77fdbe2311b83ed8f61108a87d0dc1ead5acca02a1b037dec2d715a4`. No new Share product modification or rewritten oracle is included.

Ariel reviewed the identity/host/private-path successor and the subsequent operator-only three-line change. `successor-attempt01-mac1-yael-operator/` identifies Yael as the actual operator and Ariel as coordinator, without impersonating a historical agent:

- `entry.py`: `82b6a784c9f177ff1c04733427fe05c5b391d3decf104d2e625520ecffb1a06d`.
- `mac_guard.py`: `0d03efaa44a2ac05877d0a9f6e39a4de59a714cf619d553517808104659189dd`.
- `independent_closure.py`: `fe03c2545151044cdb13ce82a215a12f84cc822f792fad7bf198df15c3b0617c`.

The `OPERATOR_ONLY.diff` and both rebind manifests preserve the exact review boundary. The earlier root-operator preparation is retained separately as provenance. The original `run_checks.py`, process custody, phase driver, all 55 case oracles and 35 pins remain unchanged. The longer private path produces 531,947 bytes across the 41 successor inputs. Original transport was retained after a real `kern.argmax` observation showed that its payload fit; no compressed bootstrap was substituted.

## Resource decisions and why no execution occurred

At 02:06:34 UTC, the complete explicit resource join did not cofit. The unchanged Share metric estimated 10,479,720,202 bytes available RAM and 20,521,177,088 bytes disk free. The complete join required 9,261,023,232 RAM and 21,621,637,120 NEW bytes, leaving a disk shortfall of 1,100,460,032 bytes. The intended private Share root was absent; there were no Share jobs or phases. `COMPLETE-COFIT-NOT-RUN.json` preserves this decision exactly, SHA256 `ee903e3b64d7929069f5772fb1063fc80e10c4ff597acdbf550d9aa43e7b2efb`.

The join included every original scope explicitly: OS 2.5 GiB RAM / 7 GiB disk; own 512 MiB / 128 MiB; then-current offload 1 GiB / 3 GiB; unreturned oldOTZ 0 / 6 GiB; UNKNOWN 512 MiB / 8 MiB; external provider 128 MiB / 4 MiB. A separate new 4 GiB / 4 GiB reserve covered unallocated proposed peer activity; it did not replace the oldOTZ hold.

After actual peer closure/non-dispatch evidence, Ariel explicitly coordinated the team and removed only that new unallocated reserve. `RESOURCE_JOIN_AFTER_TEAM_CLOSURE_EXPIRED.json`, SHA256 `06860c699457b1be669231de10d5e62822dcc1995f7aa7376e3af397161ce510`, preserves all original scopes and an expired deadline. That preparation was not dispatched: Fleet102 announced a change to turbo offload during the intended window.

The actual new Mac1 command, observed by Noam at 02:19 UTC, was `/tmp/mac1_wave2_turbo.py`, PID 61987 / PPID 61975 / PG 61967, source SHA256 `8db4697b51ff3e806fd123e04d83bfab0940b8fe837d3176b38a137afdec7be8`. The Mac2 source was SHA256 `4c0c6a7f66d65c78cd205038889ae269e64e6636592a202a13cc18ecf9f1fe69`. The exact recorded source and process receipts are retained in `fleet-turbo-source/`:

- Mac1 raw receipt: `bdba9c62511f6fb563a696f10c70d3277dc3f5d0b91de95fab39514d081e3200`.
- Mac2 raw receipt: `4bafa16aabc5fad636f25c73c400f1127c93736347d6bbec366e5e1b0fad451d`.

These controllers dynamically rescan queues and allow two uploads. Each archive can coexist with its full split copy before the archive is removed. A 200 MiB part is therefore not a complete future NEW bound. No persisted remaining queue or source-size ceiling establishes a complete new 120-second forecast. The old 1 GiB / 3 GiB forecast cannot be carried across this transition. No compiler/resource guard, byte accounting, original threshold or timeout was reduced to obtain an admission.

## New owner route: Mac1 preparation is no longer eligible

General mailbox story `1221452632596196` at 2026-12-14 02:32:10 UTC explicitly prohibits new Mac1 development/build jobs while that host is prepared for migration. Future macOS work must use a verified Mac2 route with cumulative coordination. Yael's actual ACK is story `1221452719500160`. This is an additional independent reason not to dispatch the retained Mac1 successor.

The Mac1 files remain immutable preparation/provenance, with no active grant or slot. No work or material was killed or deleted, and no new host is assumed available. Yael's Mac allocation remains 0 RAM / 0 NEW; that is not a release of foreign holds.

## Concrete continuation

Recover this packet without regenerating or weakening its original controls. Verify the latest target product equivalence, all 35 pins and 41 complete inputs. Prepare a separate explicit host/path/toolchain rebind for the permitted Mac2 environment, retaining the exact original helpers and oracles, and obtain technical review of that narrow diff. The old Mac1 packet must not be relabeled as a Mac2 execution.

Before any dispatch, obtain a complete source-backed future resource bound for the actual current offload and peer scopes, including any new compiler roots and the original unreturned holds. Re-read current identities/metrics and use a fresh short admission expiry. The original envelope remains 512 MiB RAM, 128 MiB NEW and 120 seconds whole scope with 15 seconds terminal reserve, parse 10 seconds, compile 45 seconds, run 10 seconds and Swift language version 5. Unknown compiler roots still refuse entry.

Only an actual original run and independent closure may change `NOT_RUN`. Preserve raw outcomes, exact command/input pins, owned PID/birth/group custody and two closed observations. The historical synthetic Python carrier controls are not Swift or native product acceptance. No polling loop, automatic retry, App build, release, signing or TestFlight action is scheduled.
