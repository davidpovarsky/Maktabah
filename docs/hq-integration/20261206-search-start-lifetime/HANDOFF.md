# Search start lifetime: retire before a new provider task is created

## Result and scope

A real gap in the original SearchViewModel start/stop lifecycle is fixed in one product method. A task that has been cancelled, stopped, superseded, or retired by an actual backend publication can no longer return from an actor precheck and acquire a new search generation. The unchanged fourteen native boundary cases moved from 5 PASS / 9 FAIL to 14 PASS / 0 FAIL.

This is a separate next-wave handoff above 6be5c87f502a281db208c244492b1310fe5772a4. It does not change the frozen application consumer, SDK, original search engine, ABI, search scope mapping, provider implementation, or pagination commitment logic. It grants no engine, database, UIKit/SwiftUI, simulator, or full-application acceptance.

## Ownership and exact product delta

- Mac2 checkout: /Users/m1/builds/otz-integration-search-start-lifetime-82e3b3e5/source
- Branch: otz/integration-search-start-lifetime-82e3b3e5
- Parent: 6be5c87f502a281db208c244492b1310fe5772a4
- Sole product file: Source/Features/Search/ViewModel/Extensions/Search+Execution.swift
- Sole changed declaration: func startSearch() async
- Before: 13,731 bytes, SHA256 170c63332d8c380660ba6ccf7bd5ff6e3864e1285f5bf00eedae88faafe6fa4e
- After: 14,628 bytes, SHA256 a7d1b977d226fcc776e5bc01d0187d3b30a69eef997841245f56d7298aa439df
- Outside that declaration: all 8,627 bytes unchanged, SHA256 65da5136149993114d148de2ec2757c08ba58d70b6fd7d8d2b9e3c9d89f14528
- Full-file inverse is proven in PRODUCT-INVERSE.json.
- UnifiedSearchSessionController remains SHA256 410cccf80635ab1f04436d8b033c68bf98ca95c86c88cec9cff885f02620665f.

The change checks Task cancellation before entering, captures the existing backendSearchGeneration and the original coordinator's backend/generation, and checks the same predicate after each of the four precheck awaits. No new owner, cancellation mechanism, engine, state counter, or public API was introduced. All original code after those prechecks is unchanged.

The current user/root authorized this bounded fix after the actual RED baseline. Historical owner audit records, policies, keys and admission verifiers were not edited.

## Causal source path

The original runSefariaSearch creates a Task that calls startSearch. The original stopEngineWork cancels that Task and invokes stopSearch. However, startSearch originally awaited currentlyPaused/isRunning (and potentially resume/pause) before creating searchWork and taking its backend generation. Cancellation at those earlier awaits did not prevent a new unstructured provider Task from being created after stopSearch had completed.

This is not merely a stale response test. In the baseline, a fresh provider call actually occurred with Task.isCancelled false after the old starter was retired. Its original page ledger accepted the new commitment.

The real backend-change publication also reaches this path: BackendCoordinator commits the new backend/generation, iOSNavigationManager calls unifiedSearchSession.handleBackendChanged(), and the original model notification Task stops and clears the query. With the old precheck then released, the baseline dispatched an empty query to the newly selected provider. In the replacement case, the newer search completed first, then the retired starter dispatched a second copy of that newer query and replaced its page commitment.

The boundary fixture compiles the exact original committed-publication statements, navigation call, controller reset methods, and notification Task expression. It does not execute the complete backend transition transaction or UIKit navigation owner.

## Native evidence

| Phase | Job | UTC time on 2026-12-06 | Compile / native process / driver | Cases |
| --- | --- | --- | --- | --- |
| Baseline01 | job_ce2ecb7ac002 | 01:53:33.728424–01:53:39.625788 | 0 / 0 / 1 | 5 PASS, 9 FAIL, 0 NOT_RUN |
| Candidate01 | job_2a9f31e98ff4 | 01:54:59.937915–01:55:04.644581 | 0 / 0 / 0 | 14 PASS, 0 FAIL, 0 NOT_RUN |

The baseline and candidate used the same driver, fixture, controls, expectations, toolchain and original dependencies. No fixture compile/runtime failure occurred, and there was no rerun of previously accepted v40, SQLite, Rust, paging, framework or app gates.

- Swift: Apple Swift 6.4, swiftlang-6.4.0.34.1, clang-2100.3.34.1
- Target: arm64-apple-macosx27.0.0
- DEVELOPER_DIR: /Applications/Xcode.app/Contents/Developer, local environment only
- Compiler flags: -swift-version 6 -strict-concurrency=complete -warnings-as-errors -parse-as-library
- Baseline binary SHA256: cf8efa4f9cfcfa41e6666899c6441ba3c21012d8a1725796f920586ccf29d321
- Candidate binary SHA256: dce79e834ec97faee06ed0d9f4bdb7c5155a57c2295b1928e85084bdeee37e3a

The exact absolute argv, compiler output, native JSON, source copies, input/excerpt hashes, binaries, admission, child process IDs and closed leases are in RAW.tar.gz. The selected plain receipts are provided next to this handoff.

## Fourteen unchanged cases

| Case | Baseline | Candidate |
| --- | --- | --- |
| Current Legacy success | PASS | PASS |
| Current Embedded success | PASS | PASS |
| Current paused search resumes | PASS | PASS |
| Current running search pauses | PASS | PASS |
| Global cancellation before queued Task entry | FAIL | PASS |
| Global cancellation at currentlyPaused await | FAIL | PASS |
| Global cancellation at isRunning await | FAIL | PASS |
| Cancellation during resume await | PASS | PASS |
| Cancellation during pause await | FAIL | PASS |
| stopSearch without parent cancellation at precheck | FAIL | PASS |
| Legacy → Embedded through original publication/reset at precheck | FAIL | PASS |
| Embedded → Legacy through original publication/reset at precheck | FAIL | PASS |
| Global clear at running precheck | FAIL | PASS |
| Replacement completes before retired precheck returns | FAIL | PASS |

Assertions check actual provider dispatches, model state, backend generation, original page commitments and replacement preservation. All owned checked continuations are drained and the actual scheduled stop calls are awaited.

## Source closure and boundaries

Compiled verbatim from the original source:

- startSearch, stopSearch, clearResults, request options and scope construction, and recordOriginalBackendPage.
- The original nonisolated search/completion task cancellation helpers.
- runSearch, runSefariaSearch, stopEngineWork, cancelSearch, clearFilter, clearResults, handleBackendChanged, observation and request-configuration predicates.
- Coordinator search/perform/validate.
- The successful backend publication's cancellation/generation/active-backend statements, the actual navigation search-retirement call, and the full original backend notification Task expression.
- OriginalSearchPageLedger, generic models/protocols, pagination state, modes and the generic-backend predicate.

Explicit boundaries:

- A controlled actor holds only currentlyPaused, isRunning, resume or pause. It does not implement a production search engine or claim internal engine interruption.
- A recording provider returns one deterministic result and cooperates with cancellation. No network, index, database or production provider runs.
- Catalog and presentation conversion are minimal declared boundaries; book resolution, stable locator conversion, formatting and scoped-book correctness are outside this regression.
- The legacy scanner is an explicit fatal boundary and is not entered.
- Backend publication is represented by its actual original statements and callbacks, not by the entire transaction/UI environment.
- The original observation method is compiled, but UI observation/rendering is not accepted.
- No iOS native continuation hook is exercised by this macOS boundary executable.

An engine pause/resume already entered before cancellation may still finish inside that actor. This change prevents the retired method from subsequently changing model pause state or creating new work. It does not promise to interrupt or reverse an already-entered engine operation.

## Test source identities

- GlobalSearchStartLifetimeFixtures.swift: 11,543 bytes, SHA256 836f678a5c3f6edc12f8f0a7cf3a699836a4f512165c47348cb76703d6cada7e
- GlobalSearchStartLifetimeControls.swift: 10,398 bytes, SHA256 a50065ade8159f197e834f9d21bfc16853ad498575dfd347ae19ef3f95f88cb6
- GlobalSearchStartLifetimeTests.py: SHA256 aeb2e7200444353db3936e144167dc9569727852ff1d8aa638700958bce909a8

Original dependency and declaration hashes are recorded independently in both INPUTS.json files. The driver rejects changed non-product inputs. The product inverse and normal Git diff constrain this handoff to the one declaration.

## Capacity and retention

All source editing, compilation and Git publication occurred directly on Mac2. Each native phase used the unchanged mac-storage plan, workspace lock and atomic lease with 512 MiB incremental allowance, fresh live-peer accounting and the original shared 4 GiB margin. Observed peer lists were empty at both native admissions; free space was 16,647,598,080 and 16,614,813,696 bytes respectively. Both leases were closed after the actual child exited. Preparation/publication use 64 MiB each.

The owned root has both original retention markers. Original source, baseline failure, candidate proof, binaries and module cache remain on the Mac. The compact RAW archive is checked member-by-member after writing. No existing corpus, index, SDK cache, foreign process or workspace was changed.

## Intake requirements

Use a normal reviewed merge into the appropriate next wave, matching the before/after product identities. Do not infer app acceptance or delay the active frozen first candidate for this handoff. Global-search parent acceptance remains open until the actual integrated application gate is completed.

## Independent source review

Reader/System independently read the actual a7d1b977 delta against parent6be and the original MainActor declarations. Verdict: SOURCE REVIEW CLEAR. The review confirms the four await fences, synchronous ownership checks, unchanged downstream path and stated already-entered pause/resume limitation. The reviewer did not rerun the fourteen controls or grant engine/UI/app acceptance. See INDEPENDENT-REVIEW.json.
