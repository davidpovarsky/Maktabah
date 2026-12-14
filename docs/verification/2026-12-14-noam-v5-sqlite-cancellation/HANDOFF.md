# SQLite read cancellation — Ariel / Noam V5

## Product result

The original `OtzariaSQLiteConnection.read` did not observe Swift task cancellation after dispatching its closure onto the serial SQLite queue. Cancelling an obsolete reader could still execute its queued closure, keep an expensive query running, and publish its result.

The change keeps the existing read-only WAL opener, serial queue, close/deinit behavior, error type and unconstrained generic API. A private cancellation owner belongs to each read:

- A cancellation before admission resumes the original continuation once and skips the caller's queued closure.
- An admitted cancellation interrupts only that read's SQLite handle. The same lock protects interrupt and handle detachment.
- A per-read SQLite progress callback covers cancellation before the first SQLite statement starts.
- Both success and failure remove the progress callback and detach the handle before resuming the continuation.
- The original connection remains alive through this cleanup. Cancelled results become `CancellationError`; uncancelled SQLite errors keep their original type.

Official API semantics used in this design: [sqlite3_interrupt](https://www.sqlite.org/c3ref/interrupt.html) is safe from another thread but requires a live handle, and has no effect when no statement is running. [sqlite3_progress_handler](https://www.sqlite.org/c3ref/progress_handler.html) handles that before-SQL race and is disabled before the next serialized reader.

Product path: `Source/Otzaria/Core/OtzariaSQLiteConnection.swift`.
Baseline: `5305efcdda686ca16e78642c73f0e724a7929fb3`, after the accepted PR141 WAL lineage.
Tested product SHA256: `2c02742551552a809eed51e0fc5cc2982daea9c9bdbfd165b601e168170a22b7`.
The wrapper is downstream Otzaria code; it was absent at verified upstream HEAD `2b7165f553def4c43b0fb5d671a0e154867c34f9`. No upstream implementation or shared document contract changed.

## Actual native evidence

The fixture compiles the complete original connection, statement and error source files with Apple Swift 6 in strict concurrency mode. It uses real SQLite databases, original statements, actual SQLITE_INTERRUPT observations and deterministic coordination barriers. It does not substitute a SQLite engine or reproduce the product algorithm.

27 checks cover ordinary errors and close behavior, cancellation before invocation, prompt cancellation while queued behind a held owner, isolation from another running query on the same connection, interruption during SQLite execution, cancellation before SQL starts, successor reads, cancelled result publication and cancellation concurrent with explicit close.

| Execution | Actual result | Qualification |
| --- | --- | --- |
| Attempt01 baseline | 13 / 27 pass; 14 cancellation assertions fail; fixtureErrors 0 | Original unmodified baseline, actual Apple run |
| Attempt01 first candidate | Compile failed | Swift 6 rejected transferring generic Result through a nested withExtendedLifetime closure; raw failure retained |
| Attempt02 first entry | Refused before allocation or compile | A newly active Nim compiler lacked a frozen join; no guard was weakened |
| Attempt02 corrected candidate | 27 / 27 pass; fixtureErrors 0 | Candidate compile and runtime both exit 0; same fixture and baseline inputs |

The compiler repair keeps the original generic signature. It uses the original direct success/error continuation shape and retains the connection with `defer { withExtendedLifetime(self) {} }`. Both paths clear cancellation hooks before publishing.

Attempt02 deliberately reuses the already executed baseline; it does not replay it. `BASELINE-REFERENCE.json` pins the prior raw output, original result, independent closure and the four unchanged baseline inputs. The candidate and baseline evidence therefore come from two explicit finite provider executions.

- Native host: Mac2 `host_a7a5c99a2800101b`; hostname `b9c3396a-d75c-4700-870e-9cb7387c97ae`; uid 501 / gid 20.
- Toolchain: Apple Swift 6.4, strict concurrency; SQLite 3.54.0; native arm64 macOS.
- Final provider: `job_e0f115af514c`, 2026-12-14 17:02:21.646–17:02:27.644 UTC, 6.0 seconds.
- Candidate compile: 3.564 seconds, exit 0, empty stderr. Candidate runtime: 0.712 seconds, exit 0.
- Sampled aggregate owned RSS: 308,461,568 bytes. Final budgeted allocation: 33,705,984 bytes.
- Inherited finite bounds: 512 MiB RSS, 128 MiB allocation, 120 seconds including a 15-second terminal reserve; compile 45 seconds and runtime 5 seconds.
- Exact current Pinkha BFT03 resource forecast was joined. The current original route_probe selected Mac2; M4 remains valid and was not treated as retired.
- Two original closure observations and two independent observations at 17:03:32.652 / 17:03:32.740 UTC found no owned process or group. Six source/reference pins and the controller remained exact. Own future RAM and allocation are zero; retained evidence/cache is not claimed as freed disk.

## Custody and review

`attempt01-mac2/` contains the original baseline, failed candidate source/diagnostic, receipts and closure.
`attempt02-mac2/` contains the corrected original source, unchanged fixture, reference, receipt, result, logs and independent closure.
`ATTEMPT02-CUSTODY.json` pins the retained raw files.

- Baseline output SHA256: `c046d2ad71d38dee8b859611050b6175e13084e98f347072829b41b661c7a276`.
- Final result SHA256: `9b0b2d5ae52f8ef27a33e5e2c4264fb154812d02d4b172b66aaccb85d52358b3`.
- Candidate output SHA256: `63b8d7752a298c961cb19530f161dbd9abbfc9c0658ef32790224bee6c2697e2`.
- Independent closure SHA256: `38ccda72c396837df32a5fdb726f65ac3719a22c2d73abed2e930fbc00fa80a9`.
- Fixture SHA256: `4101cb051219a10b0dcf22772883eb60167a459cf4e12b4c3940c35965bfeb8d`.

Ariel independently reviewed the source structure and the inherited resource guards before dispatch, and reviewed the direct-continuation compile repair. All original time, resource, joining and cleanup guards stayed intact. The new runner exits nonzero unless its qualified result succeeds.

## Integration and remaining scope

The source delta belongs in the new Ariel product development branch, which already contains the WAL141 lineage. The protected release candidate remains with Codex. This is native SQLite component evidence, not a full app, native UI, physical-device or TestFlight acceptance.

The original lifetime fixture is explicitly Linux-only because its descriptor oracle reads /proc/self/fd. It was not represented as an Apple pass and was not replayed. Existing WAL evidence remains scoped to its accepted original test; the read-only opener is unchanged here.

Relevant existing task: PERF-02 `1219613714507780`. Its wider MainActor, cache, corpus and native acceptance work stays open. No duplicate task was created.

Reporter: Noam `/root/noam_search`, agent `agent-f9f5e97be4914298805813b89af55a4b`, run `chat-f2fe07f03b0942bc81f3fcc060643833`, under Ariel conversation `conv-7f1757a35c5a4a8eb58c62eff20d30ae`.
