# Private system evidence transport

R2–R5 add a private evidence packet to the original runtime27 release flow. The
original public artifact remains text metadata only. The original complete raw
failure-retention job and every native/release verifier keep their ownership.

`Scripts/CI/system_phase_evidence_packet.py` follows the mandatory record graph
from the actual system-surface result. It includes nested build/input receipts,
compiled Hebrew strings, original hosted exports, XCTest summaries/trees/logs,
process observations, and every mandatory attachment. It excludes application
products, corpus data, credentials, raw result bundles and optional recordings;
those keep their original owners. No evidence document is rewritten.

`Scripts/CI/system_phase_private_evidence.py` uses the original pinned private
Publisher/Parts, source and run/job identity helpers. It publishes a dedicated
draft packet only after the actual phase verifier passes, authenticates a full
readback, and emits the public pointer last. The original staging verifier gets
a separate private evidence directory. The final CLI used by owner/manual and
TestFlight consumers retrieves that directory again from the exact successful
historical run and production job, checking source, selection, assets, timestamps
and bytes before and after retrieval. A prior local cache cannot replace that
historical authentication. Transport receipts grant no native acceptance.

The main-only R1 route remains a no-op. There is no change to original public
metadata names, UTF-8/no-NUL checks, raw-capture exclusion, per-case allowances,
selectors, corpus requirements or verifier predicates.

| Operation | Maximum time |
| --- | ---: |
| Publication plus authenticated readback | 1,800 seconds |
| Same-job private-cache recheck | 120 seconds |
| Historical final-CLI fetch | 900 seconds |

The producer reserves 1,920 seconds within the existing 6,600-second setup and
artifact margin. Original process-group interruption/timeout handling owns the
bounded child processes. The packet retains the original 6 GiB transfer and
12 GiB unpacked limits, with at most 4,096 regular files and 128 MiB per file.

## Controls

Run `check_private_phase_evidence.py` with Python 3.12 from a checkout containing
the exact committed original transport bytes. Its 16 groups exercise real Git,
file hashing, tar creation/extraction and the original transfer primitives with
an explicitly synthetic GitHub boundary. Binary and nested-record roundtrip,
source/run/attempt/phase/worker changes, partial or altered publication, asset
timestamps, unsafe archive members and repeated historical authentication are
covered. These are transport controls, never app products or XCTest evidence.

The retained proof also runs the unchanged original R1 release-gate and private
handoff suites in the original R1 CI/tools layout with only the five reviewed
transport files overlaid. The original pipe-downloader control needs POSIX and
Python 3.12; its Windows socket refusal is retained separately. The proof states
each platform and result instead of converting environment failures into passes.
