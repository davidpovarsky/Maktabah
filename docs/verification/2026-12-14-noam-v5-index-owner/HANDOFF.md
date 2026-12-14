# Search index operation ownership — 14 December 2026

## Delivered behavior

The search view model now gives each index build or package installation its own task and operation identity. A completion or progress callback can publish only while that identity, status generation, search generation, selected database observation, data profile and database path still match.

This fixes three related failures in the original source:

- A build or button-triggered installation could publish readiness or failure after a source change, source removal/republication, or readiness invalidation.
- The terminal path of a superseded build/install could clear the busy flags and task of a newer operation. The awaited managed-install path had the same flag-release problem.
- Index cancellation and terminal cleanup shared `currentTask` with searches. Cancelling or completing an index could cancel or erase a later search task.

Index cancellation now targets the task owned by this view model. Awaited caller cancellation is forwarded to that same task. The original artifact service already propagates cancellation to its own precise installer task; the view model no longer calls the service-wide cancel method.

Terminal cleanup still releases the current owner's flags after a source/status generation is invalidated. It cannot release the replacement owner's flags. Late progress is rejected after ownership ends. Cache invalidation for a completed physical installation remains bound to the actual database path.

Product scope: `Source/Otzaria/Search/OtzariaTextSearchViewModel.swift` only. Public method signatures, persistence formats, resource validation, the original indexer/installer and the existing document contracts are preserved.

## Exact sources and review

- Git baseline: `802058017d4c47e2388fc8716cd826988579cb6f`, including the separately accepted SQLite cancellation fix.
- Baseline view model SHA-256: `ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3`.
- Tested candidate view model SHA-256: `2b20fe63c3b6300604cc5ab0bb4e961870fccfde4ba4f91c36a948268025404b`.
- Maya reviewed the complete product delta and the original artifact-service cancellation wrapper: CLEAR at the view-model ownership boundary.
- Ariel independently reviewed the product and controller: CLEAR.
- Own branch: `otz/noam-v5-search-owner-7f1757a3`. Intake is through Ariel's existing product development branch, then its existing PR138 path. No release branch, signing or publication was changed.

## Actual Apple execution

Provider job `job_64839ffd5de7` ran on Mac2:
`host_a7a5c99a2800101b`, hostname `b9c3396a-d75c-4700-870e-9cb7387c97ae`.

Provider start/end: 17:42:52.072602–17:43:02.273375 UTC, 10.20 seconds including staging. The component allocation began at 17:42:52.510904 and its receipt completed at 17:43:02.248473. Provider exit code 0; output was not truncated.

| Execution | Cases | Assertions | Result |
|---|---:|---:|---|
| Original baseline ownership cases | 6 PASS / 14 FAIL of 20 | 180 | Original defects reproduced |
| Candidate, identical ownership cases | 20 PASS / 0 FAIL | 180 | PASS |
| Candidate, unchanged managed-install controls | 17 PASS / 0 FAIL | 183 | PASS |

All three Swift compilations exited 0 with empty stdout/stderr. Compiler: Apple Swift 6.4, macOS27.0 SDK, Swift6 strict concurrency, warnings as errors, one compiler job. Actual compile times were 3.357 / 1.454 / 1.456 seconds; runtime times were 0.367 / 0.305 / 0.286 seconds.

The 20 owner cases cover current build/install success and failure, actual owned-task cancellation, source changes and ABA republication, explicit readiness invalidation, replacing build with install and install with build, replacing an awaited install, and preserving a later search task. Original held service boundaries and captured task handles determine terminal order; these controls contain no sleeps or timing-based completion guesses.

The retained 17 managed controls are byte-exact:
SHA-256 `a8df8d44dbce98c97fc629295f4fd556631f0979d626f3559bce73746d6b2bff`.
Their original success/failure/cancellation/busy/source-change/current-progress oracles are unchanged.

## What this evidence proves

The generated Swift files contain complete, verbatim production declarations for the affected view-model entrypoints, ownership helpers, readiness invalidation, source selection observation/publication and the original artifact-service single-owner/cancellation wrapper. Every excerpt and source input is recorded in `prepared01/INPUTS.json`.

The original managed fixture predates the artifact service's removal-admission field. Preparation includes the current original `isRemovingIndex` field verbatim; it does not weaken the service's admission guard. Additional index-service and checkpoint-presentation boundaries are explicit in `Tests/HQ/search/OtzariaIndexOperationFixtures.swift`.

The physical indexer, SQLite corpus, Rust engine, artifact download/extraction/activation, picker/bookmark persistence and native UI are boundaries. Tiny fresh files are used only by the original fingerprint function. The search-generation/task-slot handoff is an explicit fixture boundary; this suite does not run an engine query or pagination.

Accordingly this is native Swift component evidence for original ownership logic. It is not a whole-view-model app build, full corpus installation, iPad/physical-device, performance, release or TestFlight acceptance. Existing broader Asana gates remain open.

## Resources and closure

Original route probe SHA `6ac15157afe33fa89046827c3cf02cb64abc9fa9eb94ffe95c5c9fc864cb20ff` was run at 17:36:04 UTC through the verified GCP identity. Mac2 was selected after current capacity/source observations. The new M4 remained available; its retired predecessor's constraints were not reused.

The finite component envelope was 1GiB combined RAM, 256MiB new allocation and 240 seconds including staging and a 15-second terminal reserve. Per compilation/runtime limits were 60/15 seconds. Original process identity, descendant/group, resource, foreign-compiler join and terminal guards were retained. Notebook Context9's source-backed 2.125GiB/2.5GiB forecast was joined in full alongside the unchanged OS margin.

Actual sampled peak owned RSS: **321,191,936 bytes**.
Final budgeted new allocation: **35,155,968 bytes**.
The sampled peak is not a continuous hardware maximum.

Independent post-provider snapshots at 17:44:11.751269 and 17:44:11.843030 UTC found the controller PID72799 and all 12 witnessed child identities/groups absent. All five staged inputs and the controller matched their pins. Own future RAM/new allocation is **0/0**. Retained artifacts remain; no freed-space or foreign-process closure is claimed.

## Evidence map

- `attempt01/PROVIDER.json`: provider exit/time receipt and complete stdout.
- `attempt01/RESULT.json`: all native cases, compiler/runtime commands, resources and original terminal observations.
- `attempt01/INDEPENDENT-CLOSURE.json`: separate PID/group closure and input readback.
- `attempt01/*.log`: exact compiler/runtime stdout and stderr.
- `prepared01/`: original inputs, excerpt manifest, generated Swift and the actual preparation script.
- `run_index_owner.py`, `stage_index_owner.py`: exact dispatched carrier sources.
- `CONTROLLER.diff.gz`: exact lossless comparison against the accepted SQLite02 carrier. It is compressed so preserved diff-context whitespace is not mistaken for new source whitespace.
- `REPRODUCER-COMPATIBILITY.json`: the maintained preparer accepts descendants of the reviewed baseline, including this eventual commit, while retaining exact dependency guards. All six generated Swift files were reproduced byte-for-byte; the actual executed preparer remains preserved under `prepared01`.

Key hashes:

| Artifact | SHA-256 |
|---|---|
| RESULT | `54dbe75ef0e1f68665a5438d5f3932946ef7e84b4bd98845f8ee3ae6891f0c2b` |
| Independent closure | `e2b29996293e5369f747788cf0e59cd12c49add0960581c4ebb6d02b2f254de5` |
| Baseline runtime stdout | `ddafefa3b8e287741e4306b22377b896ed86e10e7799db9c59051165a06ede98` |
| Candidate runtime stdout | `bd0cc598a82fdf91c21fc3c154cd0b4aafc6b534aaa987460c1299bd1c700dc4` |
| Managed runtime stdout | `01613f08fe3a4c97a74669ecce733d35f637be4002a8e83fb5bfb6370bd94128` |
| Controller | `1d86ebf4bc17f00a873002827fd2b9f00350f2ce6d3e40dc4e9f354fb65d7f64` |
| Stage | `091c58925032cc8a7927203b9089219b3ab23ced96f3cc8f0a44910bca430c9d` |

Reporter: Noam, agent `agent-f9f5e97be4914298805813b89af55a4b`, run `chat-f2fe07f03b0942bc81f3fcc060643833`, shared Ariel conversation `conv-7f1757a35c5a4a8eb58c62eff20d30ae`.
