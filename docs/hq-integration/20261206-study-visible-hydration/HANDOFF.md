# Native visibility drives original Study linked-text hydration

## Status and source

The isolated next-wave product and source-bound focused proof are complete.
Product/fixture source: **e03a3b904e79cc16413e48083c5f75016db8768d**, based on the
unchanged frozen app source **7e9909992589ce51a06dc3937a110fb9235f3a84**.
Branch: **otz/study-visible-hydration-e4c21e0a**.
Mac1 source: /Users/m1/builds/otz-study-visible-hydration-e4c21e0a/source.

This later branch has not replaced the frozen consumer. Its LibraryBackend tree is
different and needs a new reviewed source binding before a future full-app freeze.
No provider receipt, frozen source, workflow, original acceptance threshold or
currently running application build was modified by this lane.

## Concrete product gap and change

The approved Study master and STUDY-11 require metadata first and body hydration
only for selected, visible items. The old LinkedTexts surface used one parent task
that iterated its entire selected-links array, three requests at a time. A lazy
source row did not make the individual commentary bodies lazy: merely showing
that source row scheduled all its selected bodies below the viewport.

The only production change is
Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift:
**8,216 bytes**, SHA256
**872cad51b75241fd1aa2bd12c883206a772b72bf7b87bc0d7821226ef7aa1d22**.
The exact original preimage is 6,560 bytes, SHA256
d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325.

The original reference/progress placeholder now receives the public native
onScrollVisibilityChange callback. Its own SwiftUI task invokes the original
repository only for that visible publication. The repository remains unchanged:
it owns the global physical three-load limit, target coalescing, independent
consumer cancellation, source-generation validation and bounded caches.

Request, Snapshot UUID, currentSnapshot/isCurrent, fragments, reference buttons,
annotation context, provider/edition routing and existing column geometry are
preserved. A typed (publication UUID, original link ID) is the placeholder identity;
the original ForEach link identity also remains. No per-segment ViewModel, copied
engine, parallel cache, generated Xcode membership or upstream reader edit was added.

Visibility is separate from publication. Hiding one placeholder cannot replace
its request or clear other loaded/error bodies. Old callbacks and late results
cannot publish into a new source, edition, mode or equal-Request replacement UUID.
Cancellation of one shared consumer does not cancel another visible consumer.

### Lifetime boundary

Per-link visibility changes retain loaded/error state while the linked-text
surface remains mounted. Whole source-row disappearance retires that surface's
publication and clears its local state. A remounted row gets a fresh UUID and must
receive fresh native visibility; validated text may come from the original bounded
repository cache. Failed requests are not cached. No indefinite retention across
LazyVStack row destruction is claimed.

## Actual focused results

The first actual compiler/runtime phase was native02 on Mac1, 2026-12-06
23:28:55–23:29:21 UTC. No previous 568 assertion suite or other accepted suite was
replayed.

| Scope | Actual result |
| --- | --- |
| Six new matched baseline scenarios, three provider identities | 58 checks: 40 PASS, 18 expected FAIL |
| The same six scenarios on the candidate | 58/58 PASS, unchanged oracle |
| 36 additional candidate lifecycle/cancellation scenarios | 270/270 PASS |
| Candidate total | 42 scenarios, 328/328 checks, no pending provider callbacks |
| Complete changed view, actual iOS27.2 SDK | Compile and link PASS; IOSSIMULATOR, minOS27.0, SDK27.2 |

The paired controls expose the concrete unnecessary work: with eight selected
links and no visible item, the original starts eight body requests and the
candidate starts zero. With two selected placeholders made visible, the original
starts eight while the candidate starts only those two. These are controlled
component callback counts, not full-v40 performance measurements.

New scenarios cover visible subset identity, unchanged complete original text/
fragment reconstruction, repeated visibility, retained loaded/error state,
explicit retry, late hidden completion, independent coalesced consumers, canceled
native callbacks retaining their physical slots, fresh queued work, equal-Request
replacement UUIDs, stale disappearance, whole-row retirement/cache reentry, and
stale provider/unit/edition/mode/exact-source-byte/generation callbacks.
Test-only reflection observes actual original repository consumer counts so the
fixture does not assume task scheduling order. No repository instrumentation was
added.

All eight Foundation production dependencies and the original controller identity
methods are source-bound. The native state fixture preserves the original SwiftUI
View value / nonmutating State setter boundary. Provider completion and scroll
visibility are explicitly injected through supported component boundaries.
The matched baseline still runs its complete unchanged parent TaskGroup.
The candidate runs its exact new per-link methods. This is not a live provider or
rendered viewport assertion.

The changed complete Swift file was separately compiled and linked, without
extracting its body, using actual Xcode27.2/27B52 and Apple Swift6.4.2
(swiftlang-6.4.2.1.9). The retained explicit reader/controller/UI dependency
boundaries are recorded in PREPARATION.json. Its actual iOS SDK link identity was
verified using vtool. iOS compile13.114s; baseline/candidate component compiles
7.771s/4.102s. All three compile STDERR files and both runtime STDERR files are
empty. These timings describe this focused phase only; the different total
runtime workloads are not a before/after performance benchmark.

## Genuine admission correction and closure

supervisor-native01 is preserved as HELD before any lease, compiler or test. Its
wrapper had newly added a blanket foreign-xcodebuild check, which was not an
original mac-storage workspace/resource rule. It saw an independent HanlinLauncherLab
test and unnecessarily stopped despite fitting disk/RAM. Root reviewed that policy
error; no product acceptance or test assertion was relaxed to correct it.

supervisor-native02 retains the original workspace flock, actual live leases,
0.5GiB own output forecast, 4GiB OS margin and measured 1GiB minimum reclaimable RAM.
It records an explicit conservative 1GiB remaining-output forecast when the
observed unleased warm test is present; that is our forecast, not the foreign
owner's declaration. By the fresh23:28:51 admission the foreign process had ended:
nativeProcesses=[] and peers=[], so the actual added foreign forecast was zero.
There is no claim that this pass overlapped that foreign test.

Actual admission: 7,891,247,104 free bytes vs4,831,838,208 required, with
5,192,548,352 reclaimable RAM bytes. The original attempt01 HOLD digest remained
unchanged. Nothing was killed, deleted or modified in another owner's workspace.

Actual owner PID84809, driver PID84830; lease
**093a32f90de3d78f47ccf7dd**, profile
original-study-visible-native-e4c21e0a-02, closed23:29:21.563921 UTC with exit0,
remaining estimate0 and child_pid=null. Both owned PIDs were independently observed
absent at23:31:52 UTC. No native process or rerun remains in this lane.

## Durable evidence and limits

The first proof-only publisher05 stopped before archive/Git mutation on a Python
JSON-literal serialization error. Its raw failure, admission and closed exit1 lease
are preserved. Publisher06 corrects only that serialization, verifies the already
written exact scripts and reuses all native receipts without replay.

RESULT.json SHA256:
**1c0013ab9a2a108a5c2dea073135d4a79478e5da477875ee29e9ddc5e8ac2ccd**.
Immutable input preparation SHA256:
**461940d221403d88db7fce112c3b213da617e2fd99944cc9d2172f53cd6409af**.

VISIBILITY-RAW.tgz and RAW-MANIFEST.json preserve all source inputs, exact extracted
component declarations, commands, binaries, empty stdout/stderr files, observations,
admissions, closed leases, original HELD attempt, scripts and Sentinel job records.
NATIVE-SUMMARY.json contains the unchanged parsed result/admission/closure and actual
post-exit process observation. FINAL-SOURCE-BINDINGS.json pins the product, fixtures
and all original production inputs. PRODUCT.diff.json preserves the complete patch
losslessly; the earlier reviewed source-only diff is retained separately.

The original app/SDK, live native visibility/scroll geometry, all three live
providers, Study22, full-v40 UI/performance, physical-device gates, signing and
TestFlight remain open under the release owner. The component result does not
grant those acceptance claims.
