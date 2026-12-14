# Saved Results cache refresh — source handoff

Status: **PRODUCT_SOURCE_REVIEWED / APPLE_NOT_RUN**.

The sole product delta is ResultsViewManager.swift, 15 insertions /6 deletions,
on base93639f34. The original cache refresh now uses the currently applied
query when a tree change arrives. Existing 300ms debounce, cancellation,
reset, original helper/grouping logic and query UI behavior are retained.
The tree-change path requests reload only.

Ariel independently read the complete product diff, Controls24 and Ports,
and approved their source and stated component boundary. The expectation
8/24 baseline versus24/24 candidate, plus four qualifications in each, is
frozen before any Apple execution. It is an oracle, not a test result.

Packet01 and its original controller f037275f are retained. Source review
found five control defects before dispatch. Packet02 changes only run.py
among the21 frozen input files. The corrected controller03 has independent source approval recorded in
CONTROLLER-SOURCE-APPROVAL.json; no runtime approval or resource grant is inferred.
See CONTROLLER-REVIEW-FIX.json and the complete current test README.

Actual checks so far: Python AST parsed prepare.py/run.py; preparation
verified exact baseline and whole-source pins, original receiver members,
literal case inventory and unchanged oracle; Git diff whitespace checks.
No Apple compile/runtime, full app, visible UI, database, physical device or
TestFlight acceptance is claimed. The native pair was never dispatched.

At the01:46UTC observation, the required owned and retained resource
reserves did not cofit the available RAM. A full300-second forecast for the
new Mac2 offload identity was also not obtained. These are preparation
findings, not an executed runtime-guard rejection. No old hold was released
from process absence. Later source publication does not assert that this
observation is a current live allocation. Coordination keeps the original
Share55 attempt with Yael separate.

The upstream manager at4cd8171d has exactly the same baseline blobbbd9f025.
Local merge-base returned1 in the limited history; no ancestry/upstream-sync
claim is made. Original historical task1221006210944604 story1221188925566605
was recovered directly; it records a scoped preparation claim with no
published source correction or native result. Old evidence remains retained.

Rollback is the exact product diff. Keep SYS-R5 open for its broader
original store/editor/system acceptance. Do not infer SDK-cohort or full
product completion from this narrow repair.

Prepared archives include the exact whole source inputs, explicit ports,
literal oracle, metadata and control source. Their hashes are recorded in
PREPARED-ARCHIVES.json. They are reproduction evidence, not execution outputs.

Owner: Tamar, child agent090dfdb5118444ab8b7e447ffb7eee7d under Ariel;
parent conversation conv-d6a5d86b81754bb3adec6ba9b7762ceb.

## Packet03 terminal receipt correction

Noam confirmed that packet02 addresses the earlier process/RSS/cleanup and
absolute-deadline findings, and identified encoded receipt budgeting and
post-write accounting/time edges. Packet03 addresses those two edges while
keeping the same21 inputs except run.py. Packet01/02 remain byte-exact.
The new controller4bb3a64d has Noam's final source approval;
APPLE_NOT_RUN and zero dispatches remain unchanged. Actual terminal time is
recorded after receipt I/O in the provider command receipt.

## Current owner route

Owner P0 story1221452632596196, read and acknowledged in1221452481666888,
prohibits new Mac1 jobs during migration. Future Apple work uses Mac2 only
(host_a7a5c99a2800101b), after actual capacity and coordinated source-backed
join. No new Mac is assumed. No Saved Results JOIN or dispatch exists.
Earlier Mac1 observations are retained as history and are invalid for new
admission. All source work continues in the protected GCP worktree.
