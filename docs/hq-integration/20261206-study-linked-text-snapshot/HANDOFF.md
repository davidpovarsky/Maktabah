# Linked-text publication identity — native component outcome

## Change and source

The clean behavior change is commit `dc8d72b013f2205c5438eaa526620f00f16eb26e` on `otz/reader-study-display-publication-e4c21e0a`, directly after the separate minimal compiler candidate `8e4b660cdf7af4ed3b4b0bcd03e83244f974f2d6`. The failed explicit-inout trial is not part of this branch.

The original View retained loaded text and failures under an opaque relationship ID. A reader source, edition, mode or controller publication could change before the asynchronous task cleared those dictionaries. Its annotation authorization closure observed only the current controller, so a closure created for obsolete text could become authorized again after a later controller publication.

The View now stores one request-bound Snapshot with a fresh publication UUID. Every body read and annotation context uses one synchronously validated accepted Snapshot. An old annotation closure must match both the complete Request and the exact currently accepted publication UUID. Hydration publishes only into its own still-current Snapshot. Already-canceled and retired-model work cannot clear or republish accepted state. Independent rows retain their own state, and original repository/provider loading, three-request scheduling, ordering, caching and structured cancellation remain in place.

Only `Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift` changes product behavior. Its candidate bytes are 6,560 bytes / SHA256 `d30fdf3c6aaa0ecc3fa9ef9cd1e9a42c0681deefc43abf93a088002801683325`.

## Actual matched native component pair

The original, unchanged 568 assertion fixture ran on Mac1 on 2026-12-06, from 18:15:41 to 18:15:54 UTC. Both variants used exactly the same fixture, assertion identities, expected-baseline classifications and original production source dependencies.

| Variant | Assertions passed | Expected baseline failures | Pending provider callbacks |
| --- | ---: | ---: | ---: |
| Original behavior + checked Sendable compiler annotation | 391 | 177 | 0 |
| Request/publication-bound Snapshot | 568 | 0 | 0 |

The original baseline fails exactly the preregistered 177 regression assertions; there are no missing expected failures or unexpected failures. Candidate passes every assertion. Both native processes exit 0, and the driver separately enforces the expected-failure set and candidate success. This preserves a failing original product oracle instead of interpreting its process exit as product success.

The real fixture exercises all BackendID values with controlled provider completion callbacks. It covers provider/work/unit/edition/text-mode/source-byte/request-token/readiness/error/generation transitions sharing an opaque link ID; stale body and error reads before and after controller publication; original paragraph and UTF-16 annotation contexts; identical-Request reuse and replacement by a fresh Snapshot UUID; old annotation authorization after replacement; canceled and late completion; retirement and failed retry; and isolation of another row. The original repository performs the actual coalescing, cancellation and text loading logic. There are 111 provider-boundary calls for baseline and 108 for candidate, with zero pending callbacks in both. No benchmark claim is made from this small fixture.

Compilation took 6.400 seconds for baseline and 4.573 seconds for candidate; runtime took 0.438 and 0.254 seconds. The supervised pair took 12.408 seconds. Immutable production inputs were verified again after execution and remained unchanged.

## Proof boundaries

This receipt is a portable exact-source component proof on Apple Swift 6.4.0.34.1 / Xcode 27.0, macOS arm64. The original Swift 6 language and complete concurrency checking remain enabled. It does not claim the required Xcode 27.2 app gate, full app compilation/linking, native iOS rendering, UIKit selection, real-provider I/O, SDK acceptance, Study22, Release114, device acceptance, signing or TestFlight.

The driver copies the original Request, hydration, fragment construction and state/annotation predicates directly from the production View, with byte-range and hash witnesses. Whole original model/repository/presentation/paragraph/source-identity/annotation-context files compile unchanged. The fixture explicitly represents SwiftUI State storage with nonmutating value semantics and a shared storage object per View identity, and adopts the real SwiftUI.View protocol; its unused EmptyView body does not claim rendered UI acceptance. Reader publication and asynchronous provider delivery are explicit controlled boundaries. The original controller identity predicates execute unchanged.

The baseline includes only `group.addTask { @Sendable @MainActor in`. Removing `@Sendable ` reconstructs the original 5,573-byte source SHA256 `4a7332a5c5a1a2c465667fd4d8a3abb0a6fa9705811885666cc53f1f0c7118f5` byte-for-byte. This preserves the original structured task helper, ordering, budget and cancellation. The separate build owner qualified the unchanged original and failed inout trial on the genuine Xcode 27.2 toolchain; its changed-file compiler/link receipts remain separate and must be assessed on their own terms.

The initial unchanged-fixture compilation failures are retained, not converted into passes. The Mac1 failed inout trial and its closed lease are published at `2c73521f671035294549f47f63d43639b6bd304a` on `otz/reader-study-taskgroup-compiler-e4c21e0a`. This successful component pair uses the clean Sendable source branch and does not carry that failed trial.

## Exact identities and custody

- Native result: `native05/RESULT.json`, SHA256 `f514b65f21306336e043eb678b65aa4afa8d522d12b8918e794cdbd5abe313e7`.
- Fixture unchanged since first preparation: SHA256 `22aeba996c26ea6e7ae0be59ab9efd57142ec465e5b30cc2c70a335f64372adf`.
- Baseline source: 5,583 bytes, SHA256 `59d43b9076f764793f52b31223bc116a9e455bfb1f887cf9b9975a8f60549938`.
- Preparation: SHA256 `729d8bcb315513a34b310cfe377a1659d5241d22f65e8b734fd89c941fc6c5e8`.
- Complete source packet: `SOURCE-PACKET.tgz`, 43,694 bytes, SHA256 `c14ba24d4bbcc301b67a1886d350bd218eacb3bbf9bbc4bd9f1ce60f42c2fa2d`.
- Baseline observation: SHA256 `b3991a999f2cfda599e2b80de21440b04c78cd9b7392d7e77ac511825512e61b`.
- Candidate observation: SHA256 `6f75f353a701f40d354bbdd87711badf2f1b02f49e8a967932f42e36803ffcf3`.
- Supervisor Sentinel job: `job_980f3311108d`, via the authorized GCP → Mac1 SSH route.
- Native workspace: `/Users/m1/builds/otz-study-display-state-verified05-e4c21e0a`.
- Source workspace: `/Users/m1/builds/otz-reader-study-publication-e4c21e0a/source`.

The first source-only preparation refused a fallback Graph source whose Git blob differed from the branch index. That partial preparation is retained. The successful preparation used the already retained immutable input packet, SHA256 `500210b3796f90d2766259e0470ba8edee253fcb391e5e188086d2a8d7b3eb3d`; the unchanged strict index/blob checks then passed. No acceptance or source guard was weakened.

## Resource closure and continuation

The original mac-storage admission recorded 25,219,944,448 free bytes against 4,831,838,208 required bytes, 3,029,221,376 reclaimable RAM bytes against 1 GiB, and no peer lease. The declared incremental bound was 0.5 GiB plus the unchanged 4 GiB OS margin. Existing foreign physical-device tests were observed and left untouched; this component used no simulator or UI.

Lease `44dce7de91face865803e9ff` finished at 18:15:54.229879 UTC, exit 0, estimate 0 and child PID null. Owner PID 22778 and driver PID 22791 were subsequently observed absent. The native executables remain at their exact variant paths on Mac1; their SHA256 identities are in RESULT. The complete source, exports, commands, raw logs, observations, admission and closure are included in this Git evidence packet independently of the Mac.

Do not replay this unchanged pair. The build owner retains the genuine Xcode 27.2 whole-file and full original app/SDK/UI gates. The accepted shared-hydration 19 checks, graph equality/performance receipt, real-v40 composition oracle, and capability-cache pair remain separately reusable. They do not replace the still-pending native rendered Study22 and multiwindow/keyboard/offline acceptance gates.
