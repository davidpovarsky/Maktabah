# Original Study column planner: exact-cost optimization

## Scope and ownership

Base: 7e9909992589ce51a06dc3937a110fb9235f3a84 (frozen consumer remains untouched).
Branch: otz/study-column-planner-e4c21e0a.
Only planned product file: Source/LibraryBackend/StudyLayout/LibraryStudyColumnPlan.swift.
The original LibraryStudyColumns, renderer, heights, grouping, geometry, typography,
RTL and provider implementations are not rewritten.

Root allocated the concrete STUDY-11 cost after original source review; core cleared
the sole path. Fresh Mac1/Mac2 path status was clean and history points to d476c7d6.
Original file is 3,795 bytes, SHA256 dd13870ae4fa1ef4e64db2a509878948b3fc6e582eb940a4b148cf7f58317eb8.

## Confirmed cost and proposed algorithm

The current function runs columns x ends x all previous cuts on every Layout
measure, including the common one-column case. LibraryStudyColumns measures native
heights and calls this function synchronously in sizeThatFits. This is a concrete
O(k*n*n) pure computation cost, not yet a physical-device scrolling observation.

Preserve the exact original minimax objective and earliest-cut tie order. For finite
monotone prefix sums and monotone previous costs, the two candidate costs move in
opposite directions as the cut advances. Locate their crossing, then the earliest
cut whose suffix cost is at most the exact winning cost. Check the original score
before accepting that cut. Retain the complete original scan as the fallback for
nonfinite or nonmonotone states. A single column returns its same complete range.
No approximate height rounding, search tolerance, greedy partition, changed range
identity or paragraph splitting is permitted.

## Verification plan

First preserve one actual immutable original-baseline execution on Xcode27.2 Swift6
with its actual macOS27.2 SDK. Then run the unchanged input/oracle packet on the
candidate. Record all ranges exactly, not only the maximum column cost.

Reuse the existing 1447 receipt as historical source-bound evidence. Execute only
the unchanged original partitions() controls whose implementation will change;
adaptive counts, direction/pull and paragraph functions remain byte-identical and
are not replayed. Add exhaustive small vectors, fractional/zero/tie cases and
nonfinite/overflow extremes, plus exact retained native frame height inputs.
Larger deterministic benchmark vectors use documented 100/500/2006/4096 fragment
sizes and the original fixture height patterns. These are controlled Foundation
workloads, not a claim that these many real provider bodies were rendered.

Baseline and candidate use identical compiler/SDK/optimization and frozen vectors.
Preserve raw logs, input hashes, range outputs, elapsed native times and all failed
attempts. The actual original workspace lock, live-peer forecasts, 4GiB OS margin,
0.5GiB phase growth and 1GiB reclaimable RAM gates remain. No global process cap.
Full native layout/viewport, live providers, app/SDK and Study22 remain release-owner
gates; no previous component suite is relabelled as native UI acceptance.
