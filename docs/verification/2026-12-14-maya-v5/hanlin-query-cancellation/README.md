# Hanlin connection-query cancellation

The original App Intents connection query converted a cancelled task into the redacted storage-unavailable error in `entities(for:)`. Suggestions did not check cancellation, and matching queries could publish results after cancellation. That made a normal cancelled lookup appear to be an unavailable connection and allowed stale suggestions to escape.

The production change preserves `CancellationError`, checks cancellation at entry and before publication, and leaves all existing identifier/UTF-8 limits, storage calls, error redaction and the existing appIntentsExtension execution target intact. Synchronous storage I/O is still synchronous: the change does not claim to interrupt an already-running storage call.

## Product and exact source

- Baseline product: `93da3d6ffe0040b00cfdea39adf0e858063ad88e`.
- Current development `7373c0a7da11b3e1e6aaf235c3b8f8fe9ba3cd13` was independently read before publication and still has the identical original entity file.
- Original entity SHA256: `c08009d4f57be2d8ab8487f20702b1e44ba9a8f8d619e67ebda86dc80a586a8a`.
- Candidate entity SHA256: `cad126aff01d0a1ec1759374e6243eb3f9c7403bb99497d197973c9b2fd416f3`.
- The component captures the complete original query declaration without rewriting any method body. The complete original failure policy is included unchanged.
- Storage and framework-presentation declarations are explicit test ports. Their implementations neither open Keychain/shared preferences nor contact a provider.

## Actual Apple result

Mac2 through the original strict SSH route, Apple Swift 6.4, 14 December 2026, 18:30:07–18:30:15 UTC:

| Phase | Result | Seconds |
| --- | --- | ---: |
| Original query compile, Swift 6 / strict concurrency | Exit 0 | 2.975 |
| Original query, same 16 controls | 7 passed, 9 failed; expected exit 1 | 0.198 |
| Candidate query compile, same options | Exit 0 | 0.931 |
| Candidate query, same 16 controls | 16 passed, 0 failed | 0.150 |
| Complete candidate entity file, real iOS App Intents SDK | Typecheck exit 0 | 2.105 |

Whole controller elapsed 8.394 seconds. The nine regressions cover already-cancelled empty/nonempty identifier queries, suggestions and matching; cancellation during the final storage read/list; and a storage operation throwing CancellationError. Existing ordering, matching, empty identifiers, duplicate refusal, UTF-8 bounds and unavailable-error controls remain.

The separate typecheck uses the complete production entity file and real App Intents declarations with target `arm64-apple-ios27.0-simulator`. Only storage dependencies are declaration ports. This is not a full app build, mounted Shortcuts UI, provider/Keychain test or minimum-deployment qualification.

## Resource model and closure

The finite successful phase declared own RAM 2 GiB, NEW 512 MiB and 180 seconds. Fresh entry used the original Mac2 memory-pressure percentage multiplied by hw.memsize; it retained OS RAM 3 GiB, unknown-background RAM 512 MiB and provider RAM 128 MiB. Disk reserves retained OS 7 GiB and the original OTZ 6 GiB, plus own/unknown/provider forecast. The independent vm_stat figure is retained as informational data and was not relabeled as the admission metric.

Observed own peak RSS was 300,744,704 bytes and allocated NEW was 56,565,760 bytes. Both original closure observations were empty. An external observer independently found controller 91176 and all captured PID/birth/group identities absent twice at 18:33:37 UTC. All nine source pins matched before and after. Original binaries remain on the owned Mac path with SHA256/size in the closure receipt.

- RESULT: `99b709294c96e077c98ebb9db1df5ff73e3d78eaa44f7c1d17500ba95dd948f9`
- External closure: `d2bd397000abc9740b72bd05e45472c1b1292d165f4444ca01697992d12d5377`
- Provider job: `job_e48be82c6bf1`, terminal exit 0.
- Final future own RAM/NEW: zero. Retained sources, binaries and caches were preserved.

## Prior attempts retained

1. M4 attempt01 refused fresh RAM admission before controller/compiler dispatch.
2. M4 attempt02 entered, then failed a three-second process-observation timeout during original compilation. Its actual compiler RSS also exceeded the initial 1 GiB forecast. The observed compiler/driver sizes justified the separately reviewed 2 GiB forecast. Increasing RAM is not claimed to fix the independent process-observation timeout. Raw failure and external closure `13a49191…` are retained.
3. M4 attempt03 refused fresh RAM admission before controller/compiler dispatch.
4. M4 attempt04 failed a five-second preflight process read before admission/controller dispatch.
5. Mac2 attempt05 is the successful phase described above.

Original and successor controllers, exact inverse-delta proofs, all retained input packets, provider results and raw stdout/stderr remain in this directory. The Mac2 change only adds its live-host assertion and adopts that host's already-used availability observation; process ownership, cancellation/closure rules, disk floor, source/oracle and timeouts remain unchanged. Independent source reviews by Ariel and Noam accepted the product delta. Release integration, signing and TestFlight remain with Codex.
