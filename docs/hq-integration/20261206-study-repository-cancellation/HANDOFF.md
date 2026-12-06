# STUDY-11 — cancellation after the original resource-clock await

## Result and scope

The original Study repository now rechecks the caller's cancellation after awaiting its resource generation. The baseline returned a graph or text from all four cancelled validation paths. A cancelled cold request also seeded the cache. The candidate rejects those four results with CancellationError, preserves valid warm cache entries, and leaves resource-generation and explicit-invalidation rejection unchanged.

This is a focused native Swift/Foundation component regression. It is not an application, live Sefaria Embedded/Hermes, SQLite, UI, simulator, device or performance acceptance. The first release consumer and its running HQ build were not modified.

## Exact production delta

Base: 968a7b987929b76a876df5b0ed5c59f2737de557.

Sole production path: Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift.
Before SHA256: 353bf67b012fa201ee6b3ad4172dbe4aaa5b88e14a3f4e0c1c2d3b27fdad283c.
After SHA256: 34be0763f96b9886d7e45283e80ccffbe6f57b5b1d267e0247a4bc89a6683b9a.

Only validate changed (+3/-1): keep the existing entry cancellation check, await resourceGeneration into a local value, check cancellation again, then apply the same generation/epoch predicate. The whole-file inverse is exact. Cache keys, memory limits, loader dispatch, cancellation forwarding, invalidation, cache writes and graph/text identity checks are unchanged.

The original LibraryStudyRepository+Backend.swift (SHA256 2971cd56fd3e3897d61d0c7558507bddee9d1d6aeed58ca073cc2a2047125f1b) supplies generation through LibraryStudyResourceClock.current(). Its Embedded route awaits the original bridge sessionEpoch and resourcesAreStable. Those original source awaits establish why this repository boundary is reachable; the focused fixture does not run Hermes or claim provider acceptance.

## Actual regression

| Run | Result | Assertions | Compiler | Terminal UTC |
| --- | --- | --- | --- | --- |
| Original baseline | 10/14 pass, 4 fail | 98 | exit 0, 5.01 s | 2026-12-06 02:21:39 |
| Candidate | 14/14 pass, 0 fail | 98 | exit 0, 4.19 s | 2026-12-06 02:22:26 |

Both runs used the same driver, fixture, expectations and five complete original production files. No product source was extracted or rewritten for compilation. The original repository initializer provides the injected generation callback and graph/text loaders. The fixture pauses only the final generation await with checked continuations, cancels the owning Task, and resumes that callback. Each case is a separate process and verifies that every continuation is closed.

The fourteen cases cover cold/cached graph/text cancellation; cold/cached successful validation; resource replacement for cold graph/text; explicit invalidation for cached graph/text; and cancellation before entry for graph/text. Follow-up live requests prove that a cancelled miss did not seed the cache, that a valid warm cache was retained, and that restored values are reused without a duplicate load. Four cancellation cases failed on the baseline; all ten controls passed. There were no fixture errors, skips or unrun cases in either run.

Apple Swift 6.4 and the original macOS 27.0 SDK were selected through /Applications/Xcode.app/Contents/Developer. These timings document the focused runs, not application latency or memory budgets. No accepted large Reader/Study suite was replayed.

## Execution and custody

Branch: otz/integration-study-repository-cancel-82e3b3e5.
Physical checkout: /Users/m1/builds/otz-integration-study-repository-cancel-82e3b3e5/source.
Raw root: /Users/m1/builds/otz-integration-study-repository-cancel-82e3b3e5/raw.
Baseline Sentinel job: job_a3d69e7781e5. Candidate: job_e00834df943f.

The exact commands, source snapshots, logs, per-case JSON and original storage-admission records are retained in raw/baseline01, raw/candidate01 and their supervisor directories. Each native run used a fresh original storage plan, workspace lock and a 512 MiB lease, including live peer reservations and a 4 GiB OS margin. Both leases are finished. Source preparation and publication use separate 64 MiB reservations. Original build inputs, executable and module cache remain under the protected raw root; the compact Git evidence archive contains the source/log/receipt closure, not those reconstructible caches.

Reproduction entry: Tests/HQ/study-layout/study_repository_cancellation_checks.py --output <fresh-output>. Add --source-ref 968a7b987929b76a876df5b0ed5c59f2737de557 for the baseline. Use the original Mac storage admission and /Applications/Xcode.app/Contents/Developer before running; never overwrite an existing result directory.

## Independent review and remaining acceptance

Core read the exact +3/-1 product delta and its surrounding cache/loader paths. SOURCE REVIEW CLEAR: both cold and cached graph/text paths already pass through validate; the generation/epoch guard and all other repository logic remain intact. The peer did not rerun fourteen cases or award provider/UI credit.

STUDY-11 remains open for the separately required full application, original provider, real corpus load, MainActor, memory and rendering measurements. This patch closes only the demonstrated late-cancellation/cache-publication defect. Release integration and native acceptance remain with the root owner.
