# Inspector source navigation — Reut / Ariel

## Product change

`openTorahInspectorLocationInNewTab` previously parsed every Otzaria `workKey`
as a number. The original book producer emits a canonical `filePath` whenever
available, so ordinary Inspector source links were silently ignored. The patch
delegates resolution to the existing `resolveBook(stableKey:expectedBookId:)`
and refuses a negative line index. The original resolver also refuses ambiguous
file-path/id matches, preventing an unrelated book from opening.

Only `Source/Otzaria/Reading/iOSNavigationManager+OtzariaLinkedSource.swift`
changes. No UI, PBX, CommunicationKit, source-anchor contract, or release change.

## Source and ownership

- Recovery: product `3b6f6051ee515c215afccb0bf22b55b0ead8a8d3` on
  `61ef2a4e1e7f235116618cf432e9756ec60ccea4`.
- Release source reviewed: `d6de9d1925533d11f1415f16d62af4cf42889778`.
- Ariel isolated intake reviewed: `3b9b45798795ccfcaac4bb50532a5d9752b01105`
  on `otz/ariel-core-v2-1e6cdadf-20261213`.
- Exact preimage at all three product heads:
  `26fed7db27d9e7a2adc884e266111b9835542b31`.
- Candidate Git blob: `e852e51e3d19e424c275c509f59dbaa8378edac3`.
- Original `OtzariaAppContainer.swift` blob at d6de and isolated intake:
  `593448c565430f402d52fe110c42f74ee9939483`.
- Live upstream main read: `4203de5fd77beb119e5826e039be1a61325f7be0`.
  Downstream/upstream merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
  `Source/Otzaria` is absent from upstream at that head. Git history confirms
  this extension is downstream-owned. No protected upstream file is changed.
- Owner: Reut, `agent-990c0444b34b44ecadac47683823483d`, delegated under
  Ariel `conv-1e6cdadff974452ebeaf152dab0f0728`. Eitan/Codex retain release.
- Existing source task: https://app.asana.com/0/0/1219602987688876/f

## Focused check

`run_checks.py` requires an existing compiler and SQLite header, plus a new
output directory. It installs and downloads nothing. Run it only after the
original host capacity/ownership gates admit the finite check.

The full production extension body and original `fetchBook`/`resolveBook`
functions are included verbatim. Only the `#if os(iOS)` wrapper is removed.
Fixture boundaries replace app objects; the resolver uses real in-memory
SQLite. The observed regression is baseline 7 pass / 4 fail, followed by
candidate 11 pass / 0 fail in `job_3850c83c844a` on 2026-12-13. Both versions
compiled successfully without diagnostics. The compiler was Apple Swift 6.4;
the explicit language mode was `-swift-version 5`, with `-j 1`, the original
macOS 27 SDK, and that SDK's SQLite3 module map.

The cases cover canonical and normalized file paths, legacy `book:id` and
numeric IDs, unknown and ambiguous paths, a path colliding with another book's
ID, negative line, wrong backend, wrong position kind, and an expected-ID
mismatch. Evidence is written to the new output directory, including original
compiler/run logs, source hashes, command statuses and `result.json`.

The admitted run entered at 04:14:54.925922 UTC and finished at
04:14:59.834937 UTC. Baseline compilation/run took 3.234/0.259 seconds;
candidate compilation/run took 0.602/0.214 seconds. The four old failures were
canonical path, normalized path, file-path/ID collision, and negative line.
All eleven candidate cases passed. This component pass does not establish
UIKit correctness, production corpus performance, a complete app build,
physical acceptance or TestFlight.
Native acceptance must open the canonical Inspector link and verify the right
book, line and tab while preserving the previous tab's state.

## Status and preserved evidence

| Gate | Observed status |
| --- | --- |
| SOURCE/component | PASS, exact production extension and original resolver, 11/11 |
| Application BUILD | NOT_RUN |
| NATIVE application UI | NOT_RUN |
| PHYSICAL device | NOT_RUN |
| TestFlight | NOT_RUN |

The source task remains open. Its other performance, concurrency, full-corpus,
and native acceptance criteria are not closed by this narrow fix. Publication
and integration belong to Ariel's PR138; Eitan/Codex retain release ownership.

The `raw` directory contains original admissions, outer and component results,
logs, independent closures, and the exact drivers/guards from both attempts.
`raw/REMOTE-MANIFEST.json` verifies the 19 copied source/evidence files against
their remote SHA256 values. No binary or module cache is included. Complete
pre-entry process listings remain in the original private runner directories;
the packet includes their exact paths and SHA256, without publishing unrelated
fleet command arguments.

Previous outcomes remain evidence, not product failures or acceptance:

- `entry-refusal-01.json`: `job_7b22cd5abd45` refused before staging because
  another owner's compiler was present. Zero test executions.
- `entry-refusal-02.json`: `job_c4f18c21a0a5` refused before staging because
  the then-current memory admission floor was not met. Zero test executions.
- `raw/attempt01`: `job_55341b0c0089` entered at 04:11:26.473289 UTC,
  then failed baseline compilation because the harness declared a duplicate
  SQLite3 module. Zero test executions; candidate was not run. The source
  and assertions were unchanged. Independent PID/birth closure was observed
  at 04:12:38.486723 and 04:12:38.557560 UTC.
- `raw/attempt02`: `job_3850c83c844a` used the original SDK SQLite3 module
  after the reviewed driver-only correction in `driver-sdk-module.patch`.
  RESULT SHA256: `31db2c9e3dc6a85d1961aae6c5d6605be231e63b4f504604ed65c60e9ec9bff1`.
  Independent closure SHA256:
  `b510b858a9db58cdcaa5ccf6156cec36ca85b5e90bb8c16427b55526a5fb3412`.

Admission used the coordinated current join: Main55 6 GiB RAM/12 GiB new disk,
OS 2.5 GiB RAM/7 GiB disk, old Otzaria 6 GiB disk, and this bounded check
0.5 GiB RAM/0.125 GiB new disk. The resulting gates were 9 GiB RAM and
25.125 GiB disk. This followed confirmed closure of the earlier Maya/Cherri
forecasts; no owner lease or test threshold was weakened.

The finite guard measured recursive controller descendants together with
known process groups and retained PID/birth identities. Peak aggregate RSS
was 364,183,552 bytes; maximum new allocation was 32,890,880 bytes, within
512 MiB/128 MiB and the 120-second whole-phase budget. Internal closure
was followed by an independent read at 04:18:23.762785 and
04:18:23.839906 UTC: controller 34737 and all seen identities/groups absent.
Source hashes were unchanged. Future RAM/new-disk reservation was returned;
32,010,240 bytes of original evidence/cache remained at that closure read.

The raw host `lstart` birth strings use the Mac host's timezone. Entry,
completion, and closure timestamps above and in JSON are explicit UTC.

## Coordination

The full Reader/Meetings contract was delivered and read back in Asana story
`1221443018587856` on task `1221441993432924`. Orly native receipt:
`msg-df386f74ff9d4ec29791923a4bda7d17`; Maya native receipt:
`msg-1428915f7e624aaa9bb93468cf7b3f7c`. These are delivery receipts, not acceptance
of native sharing. Maya/Orly retain their document/annotation/producer scopes.

Rollback is the inverse of `linked-source.patch`; no persisted data changes.
