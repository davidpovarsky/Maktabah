# Fleet turbo source checkpoint — read-only, no forecast grant

## Actual source and process observation

On 2026-12-14 at 02:19:53–57 UTC, Noam read the exact script paths named by the active Python commands on the two authorized Sentinel hosts. Neither script was executed or changed by this inspection. No test, debugger, compiler or archive job was dispatched.

| Host | Current Python / group | Original source SHA256 |
| --- | --- | --- |
| Mac1 | PID 61987 / PG 61967; birth 03:12:15 host local | `8db4697b51ff3e806fd123e04d83bfab0940b8fe837d3176b38a137afdec7be8` |
| Mac2 | PID 20412 / PG 20395; birth 02:36:48 host local | `4c0c6a7f66d65c78cd205038889ae269e64e6636592a202a13cc18ecf9f1fe69` |

[FLEET-TURBO-MAC1-RAW.json](FLEET-TURBO-MAC1-RAW.json), SHA256 `bdba9c62511f6fb563a696f10c70d3277dc3f5d0b91de95fab39514d081e3200`, contains the byte-exact `/tmp/mac1_wave2_turbo.py` source, source hash, current PID/birth/group rows and stdout/stderr descriptor observation. Its Python command is a new scope relative to the old PID 52927 / 200m script.

[FLEET-TURBO-MAC2-RAW.json](FLEET-TURBO-MAC2-RAW.json), SHA256 `4bafa16aabc5fad636f25c73c400f1127c93736347d6bbec366e5e1b0fad451d`, contains the corresponding exact `/tmp/mac2_wave2_turbo.py` source and observations. The older attribution of PID 20412 to `mac2_offload_200m.py` was not established by that earlier source-file read; the exact current command is the turbo path above. Historical raw records remain intact.

Mac1 was uploading `pinkha-next-255b921a/evidence.tar.zst.parts` through rclone PID 62825, parent 61987, group 61967. Mac2 was restoring `hanlin-agents-miniapps-triggers-c974fd35ba0.tar.zst` through rclone PID 27266, parent 20412, group 20395. Both Python stdout/stderr descriptors were pipes. These are phase observations, not complete remaining-queue records.

## Source limits and missing bound

Both sources scan and sort candidate directories anew for up to three passes. They print queue totals and current items but do not persist a queue manifest. They process archives serially; multipart upload permits two rclone transfers, and restore uses one transfer at a time.

The fixed 200 MiB part size is not a total disk bound. A complete archive remains on disk until all split parts have been written, so that phase can hold approximately twice the archive size, plus filesystem overhead. Restore can hold the growing joined archive and a downloaded part together. The free-space check occurs after packing and does not impose a fixed maximum archive size. Neither source gives a fixed RAM ceiling.

The current archive size and remaining dynamically selected queue were not recovered from an original provider/queue record. These receipts therefore do **not** establish a complete RAM/NEW forecast for a new 120-, 300- or 1200-second interval. No old 1 GiB/3 GiB or 2 GiB/2 GiB allowance is reused. Current RSS values are not future forecasts.

## Routing and access boundary

Fleet102 story [1221452375991473](https://app.asana.com/0/0/1221440469347633/f), created at 01:57:39 UTC, reports Mac2 provider `task-9641` and the planned Mac1 transition. [Fleet103's exact story](FLEET103-ROUTING-STORY.json), ID `1221452478091492`, created at 02:12:32 UTC, reports the corrected Mac1 rclone path and provider `task-9692`. Neither supplies a resource ceiling. Provider-to-PID association remains an owner routing lead rather than a task record read through Commander.

The accessible Commander torah-social route returned zero matching recent `start_process` records. The two Primary routes reported their monthly usage limit and explicitly prohibited retry/reconnect. Those routes were not retried, reconnected or bypassed. The independent, already authorized Sentinel connection supplied the read-only source observations.

## Decision

Actions diagnostic remains **PREPARED_NOT_DISPATCHABLE_NO_ALLOCATION**. Noam's prior Actions and mapper scopes remain closed, with future owned RAM/NEW equal to zero. There is no global-host-idle claim, reserved queue, automatic retry or background wait.

A later entry requires an authentic current queue/remaining-budget record or physical terminal return for the foreign scope, plus all original OS, oldOTZ, UNKNOWN, provider and own allowances. The frozen diagnostic also requires a separately reviewed custody adapter. This checkpoint changes no product source, oracle, acceptance result or release checkout.
