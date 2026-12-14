# SQLite WAL visibility — tested development handoff

Owner: Noam, internal reader agent under Ariel V4.
Parent conversation: conv-d6a5d86b81754bb3adec6ba9b7762ceb.
Repository: davidpovarsky/Maktabah.
Base: 0783d78a0c8042a1f301558862b6a00c6d875ac2 (PR138).
Branch: otz/noam-v4-wal-d6a5d86b.
Apple component execution: 2026-12-14 00:30:42–00:30:55 UTC.

## Reproduced product defect

OtzariaSQLiteConnection.openReadOnly appended mode=ro&immutable=1 for every
caller. OtzariaAppContainer uses this connection for the external database
selected through Files as well as managed databases. Selecting a file does not
establish that its contents are immutable. The selection validator already opens
a normal read-only SQLite connection.

SQLite's [URI documentation](https://www.sqlite.org/uri.html) defines immutable
as a promise that the file cannot change and documents that the hint skips
locking and change detection. Its [WAL documentation](https://www.sqlite.org/wal.html)
describes WAL as part of the database state and the conditions for read-only WAL
access. The original implementation can therefore see older main-file contents
while committed data or new tables remain in WAL.

A private SQLite engine diagnosis first reproduced stale data with SQLite
3.45.1 on GCP. This was explicitly engine-only, not Swift product execution.
The subsequent Apple test compiled the three complete original Swift product
files and exercised the actual Connection and Statement classes, with real
SQLite fixture writers and no mocks.

## Source change

Only Source/Otzaria/Core/OtzariaSQLiteConnection.swift changes product behavior:

- Open the decoded file path with SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX.
- Let SQLite apply its normal WAL, locking and change-detection rules.
- Keep query_only, foreign_keys, extended error codes, the serial queue,
  deinit/read/close behavior and existing errors unchanged.

No immutable fallback is added: silently reopening an external WAL database
with an immutable assertion would reproduce the same stale-data bug. A closed,
packaged rollback-journal snapshot still opens read-only; the fixture verifies
that case with a mode-0444 file and a Hebrew filename containing ? # and %.

Normal read-only WAL access requires SQLite's documented sidecar/directory
conditions. This fix preserves SQLite's errors when those conditions are unmet.
It does not modify Files security-scoped permissions or copy/repair user data.

## Actual results

Toolchain: Apple Swift 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1), arm64
macOS 27.0, system SQLite 3.54.0.

| Check | Original source | Fixed source |
| --- | --- | --- |
| Compile complete Connection, Statement, Error and same fixture | exit 0 | exit 0 |
| Real Swift/SQLite fixture | 13 passed, 7 failed; exit 1 | 20 passed, 0 failed; exit 0 |
| Fixture setup/runtime errors | 0 | 0 |

The seven original failures are the initially committed WAL row/text, later
committed row/update, a new table created in WAL, and the two committed-state
counts around an uncommitted transaction and rollback. The fixed source also
passes the original 13 protections: read-only handle, query_only, foreign_keys,
write rejection even with query_only toggled off, no reader checkpoint or main
file change, explicit close, immutable packaged snapshot behavior and refusal
to create a missing file.

The harness requires exactly 20 observations and no fixture errors. Raw output
is retained under mac1-attempt02/logs. No failed assertion was removed to
produce the passing result.

| Evidence | SHA-256 |
| --- | --- |
| Original Connection | 2f15ef14ba6ce1b71176b241db097bf47ec5c713069568a0fc0e5e72377e0978 |
| Fixed Connection | d18dbbe56e5f240379b3592b7ff680ad1f5c0736e7777cc42b5c60a8ccc79f89 |
| Same regression harness | 973f641c9bc59bcefc2a7caf2859f881f3ba47adcc5ebc3964ea2b33625344fe |
| Actual RESULT.json | a397a548157dac9b0e21d914a29f17ba4b0e585fbbe42a45ff050d2df6590a7b |
| Actual CLOSURE.json | 4add1822f34a79f6b04e737ad58096318efec39d11278b02486723cd55dbd2df |
| Original failing stdout | 1e20e894e42ff70fb53762a6c56955ecaaee2c6d6436308d8a016bd9615b6995 |
| Fixed passing stdout | d181d2f42cd5eb89cd9a91fd6f5257e1dc772d44fa8cc0247d92ea0245763c76 |

Provider job: job_ffc339c49738, actual success at 00:30:55.021908 UTC.
Finite component duration: 12.584672083 seconds. Sampled peak owned RSS:
333,529,088 bytes. Sampled peak allocated new bytes: 33,296,384.
Original limits remained 512 MiB RAM, 128 MiB new disk, 120 seconds work.
The controller retained a 2.5 GiB RAM / 7 GiB disk OS margin and the conservative
source-based offload allowance. It did not require other compilers to be idle.

The independent 00:31:31.735240 UTC closure found all 11 recorded PID/PG
identities absent, no remaining owned commands and all transferred source pins
unchanged. Only this test's future RAM/new-disk allocation returns to zero;
retained files were not deleted and no other owner's allocation was released.

## Preparation attempts retained honestly

MAC1-PREFLIGHT-FAILED.original.json records job_78f6411c9549, which exited
before any product compiler or fixture at 00:20:06 UTC. The first admission
observed a new Taskvis compiler. Its result is a failed preflight, not a test pass.

The Mac2 controller was staged for an alternative route but never dispatched.
mac2-controller-attempt02.py is retained as unexecuted preparation. After the
actual Niv/Amit Mac1 terminal status and process absence were read, the finite
Mac1 attempt02 ran with source pins unchanged. Both the successful and failed
controllers/receipts are preserved. Provider.record files record the connector's
structured metadata; product RESULT and log files were copied byte-for-byte
and verified by SHA-256 on GCP.

## Upstream, integration and remaining acceptance

OWNERSHIP.json records the upstream/source-origin comparison made before editing.
This is a downstream-owned SQLite file. It preserves the existing original
lifetime and value-fidelity fixes; Statement and Error remain byte-identical to
the tested PR138 base. Their prior focused receipts were not replayed.

Ariel advanced PR138 independently to bdda7d47260908c708649731849a050ed89734cc
for native tab supersession. That change did not touch these three SQLite
sources, so it does not invalidate this focused component result. The WAL branch
is intended as a small draft PR into PR138, not a second release candidate.

Codex remains responsible for combined application integration, Files-provider
and native/UI acceptance, release builds, signing and TestFlight. This handoff
claims a tested SQLite component fix only. It does not close the broader
PERF-02 task or claim a full-app, physical-device or release pass.
