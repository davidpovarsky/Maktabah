# Capture resource timing reconciliation

This addendum records a later owner announcement without changing original runtime receipts, product bytes or test results. Ariel is coordinating the original-source reconciliation. Reut holds no future Mac allocation and has not dispatched a retry.

## Observed times

| Event | UTC on 2026-12-13 | Original evidence |
| --- | --- | --- |
| Capture fresh probe | 05:30:15.892 | Raw operator receipt and ADMISSION; no compiler was observed by the entry probe |
| Capture controller entry | 05:30:16.579 | RESULT e031ad7fcfe437136b326a92d3425b7700e1e4c5688f0b4668319a349a3497fc; controller PID 71461 |
| Capture component completed | 05:30:25.979 | The same immutable RESULT; driver 71489, 25/25 actual checks |
| Main55 announcement created | 05:31:04 | Native message msg-e744956c9ced41d7be56e7433cada953 from agent-2ce29d90badc4a2c8c90b62fdf24379f |
| Capture independent closure | 05:32:23.721 and 05:32:23.805 | Closure e8385fe325dd53b546734b4960809df94345a11ab80a0f19354faf06959a7eb9; all 63 PID/birth identities and 16 process groups absent twice |

The Main55 owner announcement reports job_5b35f2dcf9ac and one original build with a 6 GiB RAM / 12 GiB new-disk envelope. It cites admission `/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-mainc929-mac2-bound-native55-v1/ADMISSION.Main55-53640cd3.A.json`, SHA256 3432594062ef2774ad528324cab962674783b2566b08c6791eb19c1888a491a9, issued 05:30:12.749058 UTC, with start-by 05:30:47 UTC. The same message refers to Native2's original return d48f0b9e/9242. These are owner-reported references; this addendum does not independently claim that those files have been read by Reut.

## Exact unresolved question

The recorded Capture join still counted Native2 at 4 GiB RAM / 2 GiB new disk and previous returned scopes. It did not include Main55's newly announced 6 GiB / 12 GiB phase. Main's announcement time and admission time do not establish its actual process-start timestamp. The actual Main controller PID/start receipt was not included in the message. Ariel has requested that original actual-start receipt to determine whether Main55 overlapped Capture between 05:30:16.579 and 05:30:25.979 UTC.

The entry probe passed its configured capacity and unknown-compiler checks. That is a record of the executed gate, not a retrospective proof that every later owner grant had been included. No shared RESOURCE ADMISSION PASS is assigned. Absence of a compiler in the probe, elapsed deadlines and later controller closure are not substituted for the missing owner start evidence.

## Preserved facts

Capture compiled with exit 0 and an empty diagnostic log, then executed all 25 immutable checks with exit 0. The product and all 20 admitted input hashes remained unchanged. Observed own aggregate peak RSS was 373,342,208 bytes and maximum new allocation was 35,590,144 bytes, within its own 512 MiB / 128 MiB limits. Those component facts remain unchanged.

The independent closure releases only Reut's executed component forecast. Future own RAM/new-disk allocation is zero. The retained output size was 34,201,600 allocated bytes. Main55 and every other owner's allocations remain under their original owners. No new build, test, lease modification or retry is authorized by this document.

## Resolution from the original owner receipts

Ariel subsequently read and hash-verified Main's original `ENTRY.Main55.build.attempt1.json` (1,209 bytes, SHA256 `4e95e7517069d8df25f2bed6e1a97afd2aa427800c8b439dea8e74545100770f`). It records PID/PG 71651 at **05:30:36.240302 UTC**, immediately before executing the unchanged original Main controller. This is **10.260707 seconds after** Capture's recorded payload completion at 05:30:25.979595 UTC. The earlier admission timestamp was not the Main controller-entry timestamp.

Ariel also read all 9,242 bytes of Native2's original closure, SHA256 `d48f0b9e070bc76c83fd427c85e93db32ac57c27e6752d9112311d02e2f9f6dc`, finished at 05:18:50.668394 UTC. Both observations show all 95 recorded PIDs and 94 groups absent, the workspace lock free and its simulator shut down; its lease reports zero remaining RAM/new disk. The two failed Native2 tests remain FAIL.

The missing relative-entry evidence is now resolved. See `RESOURCE-TIMING-RESOLUTION.json` for the parsed original Main receipt and exact locators/hashes. Neither admission nor any original Capture evidence was rewritten. This does not establish absence of every preparatory helper before the recorded Main entry, confer a retrospective shared resource grant, or authorize another execution. Capture remains 25/25 component PASS with independent closure and no future allocation.
