# Atomic canonical identity claim

This is a second, independently tested fix in `LegacyIdentityRegistry.swift`.
It starts from published commit `c02b16f3a19feb6ddb34e33805ccd6e5a871f026`
and retains the complete persistence fix byte for byte. The changed method is
`CrossBackendBookIdentityIndex.canonicalID(for: LibraryWork)`.

## Product change

The former method checked availability of an exact title match under one lock
and registered the resulting claim under a later lock. Two different work keys
from the same backend could both return and publish the same canonical ID.
The candidate performs the existing lookup, prepared-catalog check, unique
exact-title match, same-backend claim check and publication within one NSLock.
It accesses the dictionaries directly inside that lock instead of recursively
calling another locking method. Catalog preparation and matching rules are
unchanged.

Baseline product blob: `4d29fff1a26c4aea3f3ec9258d4a1e655944fd2f`.
Candidate product blob: `131afc38d474a1805eba743870e393d49a063b90`.

## Actual component result

Apple Swift 6.4, explicit Swift 6 language mode, strict concurrency, one compiler
job, original complete Registry and Models files. The driver calls the real
public APIs on 16 actual threads; it does not reproduce the identity algorithm,
insert a product scheduling hook or sleep to force a result.

| Variant | Cases | Assertions | Duplicate-claim rounds |
|---|---:|---:|---:|
| Baseline | 5 pass / 1 fail | 18 pass / 1 fail | 21 / 128 |
| Candidate | 6 pass / 0 fail | 19 pass / 0 fail | 0 / 128 |

Each variant completed 2,048 contested calls, 256 same-work calls and 16 calls
for independent titles. Other controls retain sharing across different backends,
prepared-catalog order, explicit registration and refusal of ambiguous/unmatched
titles. Duplicate-claim samples and all counters are in the original logs.
These are six cases covering one race; 21 failing rounds are not 21 product bugs.
The first persistence fix's seven valid cases were not rerun.

## Admission and physical process closure

The one actual entry was `2026-12-13T04:40:30.552048Z`, after the original Core22
owner explicitly returned its 3 GiB RAM / 2 GiB NEW scope in Asana story
`1221443319246059`. The admission retained all other named forecasts, including
an extra conservative VReader allowance: 7.25 GiB RAM / 18.7890625 GiB disk.
No foreign compiler was running in the admission or runtime-start census.

Both compiles exited zero with empty stderr: 4.680 s and 2.247 s. Runtime phases
took 0.449 s and 0.204 s. Peak sampled aggregate RSS was 372,719,616 bytes and
maximum allocated NEW data was 33,955,840 bytes. The monitor counted the
controller, transitive descendants and authenticated phase groups every 100 ms.
This is a sampled peak, not a continuous hardware maximum.

Independent closure observations at `04:41:24.523792Z` and `04:41:24.603398Z`
found controller 56764, all 14 known PID/start identities and all 12 phase groups
absent. All five original inputs matched their admission hashes after execution.
The 512 MiB RAM / 128 MiB NEW future reservation was returned; 33,939,456 bytes
of products, cache and evidence remained on disk. Nothing unique was deleted.

Remote evidence root:
`/Users/m1/builds/otz-avner-canonical-4d29fff1-20261213`.
The eleven raw admission/result/log/closure files in `acceptance/results` were
copied with identical SHA256 hashes (`LOG_JOIN.json`).

- RESULT: `7ee0704354245533d9b31dbc1a152a1b7067b3330e18f21ce0b5b95fbd755197`
- Independent closure: `669797cf5210eb003f63ace2f7562d8e76f91a255210ea26b84a82102f8e234e`
- Driver: `b7c2965c3b0ec5e5b54885699d977dcfb300eef03a9a181250d8c1cc09750d3c`

The earlier 04:36:21 admission refusal is preserved separately: the RAM gate
failed before staging and before any test execution. The later entry followed
an actual owner return; no original acceptance threshold was lowered to run.

## Scope

SOURCE / Foundation component: PASS within the boundary above.
Application BUILD, NATIVE, PHYSICAL product acceptance and TestFlight: NOT_RUN.
Shared-database ports are explicit compile-only fail-fast boundaries and did not
execute. The original PERF02 task remains open for its wider acceptance gates.
Release and shared native runner ownership remain with Eitan/Codex.
