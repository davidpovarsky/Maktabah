# Saved Results search refresh — focused component

## Product repair

`ResultsViewManager` caches matching folders and results after its existing
300 ms debounce. Before this change, a later tree notification only reloads
the outline, leaving both caches tied to the earlier model state. Insertions,
removals, moves, renames and replacement objects can therefore remain absent,
remain visible incorrectly, or remain in the wrong folder/sort position.

The repair stores the normalized query when it is actually applied. Both the
debounced search and the tree-change branch use the original in-memory search
and grouping implementation. Tree notifications rebuild the caches for that
applied query and request only `reloadData`; they do not invoke the query UI's
expand/scroll path, reschedule the task or prematurely apply pending text.
An empty query still cancels the task and clears the filter state.

Sole product file: `Source/Features/Bookmarks/macOS/ResultsViewManager.swift`.
No database, original search algorithm, SDK pin, project registration,
ResultWriter, nib, localization or other product source changes.

## Provenance and authorization

The base is `93639f34ff11bebf8ea6f892835edfadd9a83b3c` on the coordinated
DEVELOPMENT-ONLY-V4 source line. Current upstream `bismillah-100/Maktabah`
main was independently read as `4cd8171d38be4260e00472908ff9a989868a5e37`.
Both complete manager files have Git blob
`bbd9f02596d30e3cb40821ef830655f9ed14a698` and SHA256
`290e1328be1614fd7e19335ff569254a1b90e062da10014c2795348def0b14cb`.

| Path | Ownership | Necessary change | Alternative considered | Verification |
| --- | --- | --- | --- | --- |
| Source/Features/Bookmarks/macOS/ResultsViewManager.swift | UPSTREAM_OWNED; exact current upstream blob | Rebuild original private search caches on original tree notifications using the applied query | A separate adapter cannot update the private caches or preserve the existing task timing without duplicating original manager logic; the generic repair stays in the original manager | Whole baseline/candidate files, whole original helpers/models, literal data-source and UI-request assertions |
| Tests/HQ/bookmarks/saved-results-search/* | DOWNSTREAM_OWNED focused verification | New preparation, component controls and bounded runner | No changes to the accepted ResultWriter59 test or its oracle | Frozen input and literal-oracle hashes; independent parent source review before Apple runtime |

Historical SYS-R5 story `1221188925566605` (4 December, 23:46:58 UTC) is a
scoped implementation/preparation claim, not a published fix or native PASS.
The retained original SCOPED-CHECKOUT01 and BASE-INPUTS01 are preserved outside
the new worktree. Their product bytes equal this baseline. The old branch is
absent from the current 914-head remote inventory; GitHub search found only
unrelated saved-results localization PRs. PR139 is the Zayit change.
The owner's V4 instruction supersedes the old internal ownership wait.

This is no upstream sync or wholesale replacement. The product diff is the
rollback unit; the original search bodies and original downstream peers remain
unchanged outside that exact diff. Full application/native UI parity is open.

## Frozen component boundary

`prepare.py` extracts complete original manager baseline, candidate, eleven
whole original model/helper declarations, and two verbatim original receiver
member blocks. It makes no Apple call. `Ports.swift` clearly separates the
original in-memory state/notification members from the database construction
and global reload lifecycle that are not instantiated here.

The component uses actual AppKit `NSApplication` and `NSOutlineView`, and the
whole original manager's data-source methods. The outline is unmounted.
`reloadData` runs through real AppKit. Expansion and scroll requests are
recorded, without performing presentation or claiming viewport parity. Nib
registration and storage setup are explicit ports. Original search/tree
helpers and models compile whole and unchanged. The original ResultWriter59
infrastructure supplied the component-bundle/compiler pattern only; its
59 controls, nib and accepted receipts are neither changed nor rerun.

Twenty-four literal checks cover matching insert/remove/rename/move, folder
rename and identifier reuse, replacement objects, nested visibility, result
sort refresh, unrelated changes, writer mode, pending query timing, debounce,
superseded queries and reset/cancellation. Four qualifications verify the main
thread, absence of mounted windows and the explicit nib-registration boundary.
The frozen expected comparison is baseline 8 PASS /16 FAIL and candidate
24 PASS /0 FAIL, with four qualifications passing in each. Those expectations
are not an execution result. A differing failure set is an honest failure.

## Finite runtime and remaining gates

The new `run.py` follows the source-reviewed mapper's process-birth and
resource-observation pattern (`ff73686b994db77a51e74d0e035967cda270fdc7191863a1a2e7fc1933179c70`),
with its own explicit source graph, literal oracle and reviewed resource
envelope. It is not an identity-only successor of that different test.

The proposed envelope is 1 GiB owned RAM and 256 MiB NEW, 300 seconds including
bootstrap and closure; work stops at 270 seconds. Each sequential compile is
limited to 90 seconds, each runtime to 20 seconds. Sources and small binaries
are bounded; the NEW allowance includes the isolated module cache. Compiler
jobs remain one. Actual overrun or resource excess aborts the attempt.

The runner retains OS 2.5 GiB RAM /7 GiB disk, old-OTZ 6 GiB unreturned NEW,
UNKNOWN 512 MiB /8 MiB, and provider/bootstrap 128 MiB /4 MiB in addition to
owned capacity. A separate source-pinned live `JOIN.json` must cover the full
300-second interval and all current peer forecasts before dispatch. A short
previous offload estimate is not automatically valid here. New unjoined
compiler/archive processes prevent or abort work. Cleanup signals only
positively witnessed owned PID/birth identities; foreign work is never changed.

The initial runner `f037275f` was reviewed before dispatch and is retained in
prepared packet01. Review found incomplete directory/transport/receipt disk
accounting, missing retained descendants in RSS, incomplete cleanup after a
launcher exited, a possible false success after closure failure, and probe
timeouts that could outlast the total deadline. The corrected runner includes
directories and enumerated private transport plus a 16 MiB receipt reserve
inside the same 256 MiB cap. It retains witnessed children after reparenting,
performs central cleanup on every terminal path, and requires successful
closure before the comparison can become RED_GREEN. An unreaped Popen handle
with its verified newly created session is the only fallback when a birth
probe is missing; it never authorizes an arbitrary remembered PID. Probes,
waits and cleanup are bounded by absolute remaining deadlines: 270 seconds
work, 292 seconds cleanup, 298 seconds closure, and the original 300-second
total. Source, 24-check oracle and compiler/runtime limits remain unchanged.

Preparation and source review do not establish compile/runtime acceptance.
Database persistence, CloudKit, visible UI, original nib loading, full app,
physical devices, release/signing and TestFlight remain NOT_RUN by this check.
The parent must review this product/fixture/controller packet before runtime;
a fresh source-backed join is also required. No Mac allocation is created by
this source packet.

A separate follow-up review of packet02 found two terminal receipt edges.
Packet03 serializes the complete result once, checks encoded bytes against
the16MiB reserve, and checks allocated usage and the actual total deadline
after writing and reading back the receipt. A failed finalization replaces
or invalidates only that unqualified result, while phase logs remain. The
actual post-I/O duration/end timestamp are emitted in the provider command
receipt; timestamps inside the earlier file are explicitly before-receipt.
This correction changes no product/control/oracle or resource envelope.

Final source review of controller03 was approved by Noam after independently
verifying21 input pins. Actual Apple qualification must keep the provider
terminal receipt (post-I/O duration and allocated usage), not just RESULT.json.
Owner P0 MAC1-MIGRATION now permits future Apple dispatch only to Mac2 after
a fresh complete join; no live JOIN or dispatch is prepared by these files.
