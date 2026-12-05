# Zayit repository state and cancellation — 2026-12-05

The recovered FINAL01 product change is ready for integration. The focused Swift component regression is green; native Rust/Tantivy and application acceptance remain separate.

## Source and ownership

- Base and sole parent: 2a2193d3d0d004499e6385fd795b111ae68e867a.
- Branch: otz/integration-search-state-82e3b3e5.
- Mac1 workspace: /Users/m1/builds/otz-integration-search-82e3b3e5.
- Integration owner: OTZ-INTEGRATION-RELEASE-PRO, conv-82e3b3e5c46a40c0b1fb8f431a3bba27.
- Product delta: only Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift.
- Original producer: OTZ-FINAL-01, conv-e402d7e1c0bc49db8ddf49575f871f5d. Recovered read-only from /mnt/development/projects/worktrees/Maktabah-otz-final01-search-20261203.
- The adopted product file is byte-identical to that original uncommitted FINAL01 file. No process was observed using the original worktree. It was preserved unchanged; current owner authorization covers this isolated continuation.

| Source | SHA-256 |
| --- | --- |
| Repository before | 758c535ad2c1fe09807e6ebdbf701730036b02760118c306c881e014ecfc9dd0 |
| Repository after / original FINAL01 | 3d1906a6310a6cfd6316e471df36a1cfe2a350f4e7791b3d940284741c553e0c |
| Unchanged bridge | 47d644af4d52e28aaa51995bbe72245a3a01c9cd4711abdf0738b63261891c1f |
| Unchanged models | 91c9d4893ab6a5292e604e222db597cf7876b2932887e5e543b55c1a9a8296d9 |

## Behavior

A failed replacement open now leaves configured false and closes any newly acquired handle. Cancellation before configure preserves the currently usable engine. Cancellation during a synchronous open closes the replacement when control returns to Swift. Searches reject already-cancelled callers before entering the native ABI and discard successful results when cancellation arrives during that synchronous call.

The original bridge, models, Rust engine, C ABI and read-lease methods are unchanged. Cancellation is cooperative at Swift boundaries; this change does not interrupt native work already in progress.

## Focused regression

The same harness compiles the original repository, bridge and models with a test-only C ABI fixture. The fixture controls native open failure and uses condition-variable gates to place cancellation deterministically during create/search. It records calls, live handles, duplicate destruction, allocated/freed response strings and gate timeouts. It returns one synthetic page through the original JSON decoder; it does not implement search.

| Source | Compile | Runtime |
| --- | --- | --- |
| Baseline 2a2193 | C and Swift exit 0, no diagnostics | 11 pass, 5 fail; exit 1 |
| Recovered FINAL01 candidate | C and Swift exit 0, no diagnostics | 16 pass, 0 fail; exit 0 |

The five reproduced failures are stale configured state after replacement failure, pre-cancelled search entering native code, pre-cancelled configure destroying the live engine, cancellation during open retaining a new handle, and cancellation during search returning a page.

Candidate finishes with zero live handles, zero duplicate destroys, 16 allocated/16 freed response strings and zero gate timeouts. Strict Swift 6 concurrency and warnings-as-errors are enabled. Exact compiler, source hashes, commands, times and results are in baseline.json and candidate.json. Raw logs/binaries remain in the Mac1 workspace under build/zayit-state/{baseline,candidate}/.

Reproduce from repository root:

~~~bash
python3 Tests/HQ/search/run_zayit_repository_state.py --label baseline --baseline-ref 2a2193d3d0d004499e6385fd795b111ae68e867a
python3 Tests/HQ/search/run_zayit_repository_state.py --label candidate
~~~

The baseline command intentionally exits 1. Synthetic paths /fixture/seforim.db, /fixture/lexical.db, /fixture/index and /fixture/deliberately-missing are ABI inputs only; no corpus or user database is opened.

## Acceptance limits and follow-up

This qualifies the Swift repository lifecycle/cancellation component. It does not qualify Rust/Tantivy, full-v40 search, real pagination/filtering, iOS execution or the full application. The original Mac1 FINAL01 native build has a partial dependency target and no completed matching engine library in the inspected validation/core/DerivedData locations. No Rust build was started or duplicated. The original ZayitRepositoryNativeTests.swift remains available in the preserved FINAL01 worktree for a source-matched native follow-up.

The integration owner must bind this reviewed vendor leaf delta in the successor source manifest. This branch performs no shared merge, SDK change, signing, archive, or TestFlight upload. The broader Zayit Asana task 1220539465608963 remains open.
