# STUDY-11: shared, bounded linked-text hydration

## Product change

The existing reader-owned LibraryStudyRepository cached settled text, but simultaneous panes or visible rows could each start the same original provider request before that cache was populated. The three-request limit in each row did not limit all visible rows in the repository. This is a substantive lazy-hydration gap in STUDY-11 (Asana 1220976317117303).

The repository now shares in-flight text by its existing ordered target locators and selected version, retaining the exact provider and work identity. At most three original text loaders run in one repository. Independent callers hold individual leases: cancelling one caller returns promptly without cancelling another caller's request; cancelling the last caller cancels the native operation. A cancellation-resistant callback retains its physical slot until it actually finishes. Cancelled queued work never enters the loader. Failed requests can retry.

Completed shared values remain available while callers perform the original resource-generation, epoch and source-identity validation. Invalidation cancels/discards outstanding requests; old completions cannot publish a cache value or release a newer request. The previously accepted cancellation check after the asynchronous generation probe is unchanged. Original cache sizes, public API, graph path, provider loaders and UI components are unchanged. The concurrency scope is one reader-owned repository, not a process-wide pool or cross-window cache.

## Native component evidence

All work and Swift execution occurred directly on Mac1 in /Users/m1/builds/otz-reader-study-e4c21e0a. Apple Swift 6.4 compiled the five complete original production files byte-for-byte with -swift-version 6 and -strict-concurrency=complete. The fixture uses the repository's existing injected generation/text-loader boundaries; it does not rewrite product sources.

| Run | Source | Outcome |
| --- | --- | --- |
| baseline02 | 08452d5555c32108d2fe3a38910d0d52f61931d7 | 4 PASS, 8 FAIL, 0 fixture errors |
| candidate01 | Same sources plus this repository change | 19 PASS, 0 FAIL, 0 errors; 111 assertions |

Twelve new black-box cases use identical fixture bytes for RED and GREEN. Seven existing text cancellation/resource cases run with their original unchanged fixture because this change affects their text path. The seven previously accepted graph cases were not repeated: the graph path and its validation implementation are unchanged; their earlier receipt remains in docs/hq-integration/20261206-study-repository-cancellation.

Observed changes include simultaneous equal-target loader calls 2 to 1, twelve different targets' maximum active native loaders 12 to 3, and a cancelled queued target's loader calls 1 to 0. Separate versions/backends remain independent. All callers and native continuations reach terminal outcomes in every case, including resource replacement, explicit invalidation, one/all caller cancellation, failure retry, and late callbacks that ignore cancellation.

Both actual native compiles exited 0. The candidate production file SHA-256 is 800c9b6acd26eeb07b602b62d009ec48355da0725c7fb5b153e0900bbbbc3848. SOURCE_BINDING.json records all five source hashes and exact fixture hashes; both runs preserve compile commands, raw results and supervision/admission evidence.

## Admission and preserved failure

The first attempted baseline wrapper used the Xcode-only mac-storage build command with a Python component runner. That wrapper exited 64 before any Swift compile or test; baseline01-supervisor preserves this failure and is not counted as test evidence. The subsequent runs used the existing component supervisor's mac-storage Python API: original plan, exclusive workspace lock, peer lease totals, 512 MiB estimate plus the existing 4 GiB free-space margin, lease finish and lock release. The native supervisor is retained beside its actual receipt. No policy or acceptance guard was weakened.

Raw executables, compiler module cache, exact compiled input copies, per-case stdout and all rejected-wrapper evidence remain in the original Mac1 run directories. This committed packet carries the complete structured assertions/results and compile/supervision logs, while the production/test source bytes are preserved by Git. No existing run output was overwritten.

## Acceptance boundary and continuation

These are deterministic native Swift component checks of the actual repository, not a provider-corpus performance benchmark, full application build, simulator UI acceptance, physical-device test or TestFlight verification. STUDY-11 and the Study parent remain open until their broader original acceptance criteria are met. There is no new Xcode source membership or dependency/lock-file change.

Parent integration owns the already frozen urgent candidate and may cherry-pick this commit as the second wave. Reuse the 19 checks when the five production input hashes and both fixture hashes match; do not rerun solely because of an unrelated integration SHA. A full-app compile remains necessary in the existing build owner's lane.

Original Study22 still requires all 19 iPad and 3 iPhone UI selectors plus the genuine embedded observer (11 RPC = 9 payloads + 2 resource fences) using the original 13-inch iPad/full-v40 source oracle. The Release136+2 selector overlap does not replace that device/source-bound proof. Continue from the existing hq-stage2-focused-apple.py original-editor build-for-testing prerequisite, SIMULATOR_BUILD_FOR_REAL_UI_PASS, the default runtime27-hosted-source-inputs.py, the original three-provider oracle/34-file capture and source-oracle seal/package flow. These prerequisites were delivered directly to build_release; no duplicate full-app/UI run was started here.

Git whitespace validation passes for product, fixtures, documentation and JSON. The two raw supervisor stderr files retain the Swift driver's original single trailing space; those receipt bytes were deliberately preserved.
