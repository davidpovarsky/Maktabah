# Original Zayit readiness refresh — next-wave handoff

Date: 6 December 2026. Worker: OTZ-INTEGRATION-RELEASE-PRO / Core-Search.
Parent conversation: conv-82e3b3e5c46a40c0b1fb8f431a3bba27.
Asana: [Zayit regression](https://app.asana.com/0/1219602719070493/1220539465608963), child of [library/search regressions](https://app.asana.com/0/1219602719070493/1220539630830553).

## Result and integration boundary

The exact original data controller reproduced stale readiness publication. The final source-qualified baseline passed5 and failed13 of18 cases; the candidate passed all18, with no skipped or unexecuted cases. This is native Apple Swift/Combine/MainActor/Task controller acceptance with explicitly controlled dependency boundaries. It does not qualify the network service, package filesystem, Rust, SQLite, full app, UIKit or a device.

This is a separate next-wave branch. Root's first release candidate and physical consumer were not edited. Previous integrated work, including original installer cleanup196249, is the parent and remains preserved. Root alone decides future source intake and app qualification.

- Repository: davidpovarsky/Maktabah.
- Branch: `otz/integration-zayit-refresh-82e3b3e5`.
- Parent: `196249bde20f61c8f570686937b7d178883420bc`.
- Mac2 checkout: `/Users/m1/builds/otz-integration-zayit-refresh-82e3b3e5/source`.
- Sole product path: `Source/ZayitSearch/ZayitSearchDistribution.swift`.
- Before: 48,214bytes, SHA256 `37c74b909d72a3f1f152535fbddfa48f8bcb3859e233b197aa8777f596f1f777`.
- After: 49,351bytes, SHA256 `7031aa7e756a28e545b98237447ab5d8fa9308e7574a5e2ab5ea5ba2f4a86a3b`.

## Actual problem and minimal fix

`SearchDataView` uses the shared controller. Its original `.task` performs discovery, while the original repair/install and removal buttons can initiate independent work. The source caller SHA is `0f2542b10c1f4226f7d9b6a523650c7b6bd1294c39d73e56a1ed241606857e4f`; this is applicability evidence, not an executed UI journey.

Before the change, `refresh` captured a database URL and unconditionally published after each awaited status/discovery call. An earlier status could overwrite a newer result. A discovery error could re-query an obsolete source and overwrite newer readiness through its offline fallback. Selection retirement, task cancellation and a completed package removal did not retire the pending refresh.

The existing MainActor controller now keeps a private refresh generation. Each accepted refresh captures that generation, the original atomic selection observation, active profile identity, package mutation revision and database URL. The same local predicate checks eligibility before the first service request, after status, after successful discovery, before error revalidation and after its status result. Already-cancelled tasks return before registering a new refresh.

The original selection observation includes URL/source, the monotonic local revision and the shared selection UUID. Therefore an A→B→A transition does not become current merely because its path matches again. Package `revision` remains the original successful-mutation counter; discovery does not increment it.

The original offline behavior remains intact: a current failed discovery revalidates the installed package and publishes readiness only when that renewed status is ready. Otherwise it publishes the same original incompatible/failed state. Retired work returns without overwriting the current state. Cancellation here retires publication; this does not promise internal service or network interruption.

Only the original refresh method and its private generation field changed. Whole-file inverse comparison restores every original byte. All installer, service, validation, storage, install/remove/cancel implementations, resource/profile contracts, SDK, engine and ABI are unchanged. No parallel engine or alternate installation route was added.

## Source provenance

The maintained upstream was queried directly at00:02:15UTC: `bismillah-100/Maktabah` main `4203de5fd77beb119e5826e039be1a61325f7be0`. Its untruncated tree contains no `Source/ZayitSearch` path. The affected file is downstream-owned. Actual integration-path history, explicitly queried with parent196249, is separately retained; the default dev-branch history is not treated as integration history.

Original referenced APIs were captured read-only:

| Original source | SHA256 |
|---|---|
| OtzariaDatabaseAccessController.swift | `22e1d816a0fbbf8b54742ab699b6c13df3f5582e009f22427dcd3ed07d5a16ea` |
| OtzariaDataProfileRegistry.swift | `b2dcb938d724eb01619e95d14a915f55de069da4b09ac007c15da92ecdd6d84d` |
| ZayitSearchExistingDatabaseProvider.swift | `4ddba4b745b4d6d28ec015b9806c81b64dd0052d9142eb937e3452c91f1479e0` |
| OtzariaAppContainer.swift, original bridge URL projection | `e3d154fa6f62f20639b7f9cb06418212404cd0962c55c1049daecba9db171e3b` |

The provider delegates to the bridge, whose databaseURL is the original access controller's currentURL. The final fixture uses this same coupled source observation. Profile-change cases qualify the identity boundary with a declared double; they do not claim a live application environment/profile switch.

## Reproduction and execution

Runner: `Tests/HQ/search/run_zayit_refresh_controls.py`.

It extracts the complete controller byte-for-byte from the supplied product and the original manifest/state/error prefix. The sole added compiler-input line is `import Combine`. The original prefix SHA is `75d75c0bca97611fe784d282414e0bfdd86da1f3f7b5a3aabea5bc8430b92c94`. Baseline complete-controller SHA is `649150aeb1d3d6c0120c1cc50076029c06e007a416c71710800e99ca34908941`; candidate is `18b425fa5289a4d4262c12e92fc69e00baef6052f7ff6643d1fea08d139aa5d2`.

Dependency fixtures expose held continuations so responses are completed in an exact order. Combine subscription to the original mutation revision establishes completed removal without sleeps. Task cancellation is actual Swift cancellation. No method in the controller is reimplemented in a fixture. The package/service, selected source and profile APIs are explicit doubles; fake manifests are plainly named fixture data.

Both final runs used identical fixture, assertions and runner bytes:

| Input | SHA256 |
|---|---|
| ZayitRefreshFixtures.swift | `68f46f45c977f49a4ef9e74c088a9e4ebe6e18cb89cc8aadb12a37b92bee3980` |
| ZayitRefreshControls.swift | `c57c081830359763b128429111fa41943c91b7c59c125fcda40c2487da2c36fa` |
| run_zayit_refresh_controls.py | `f7cca09b601f766d83df177fa97c09c30e9c0a948ab634fc5b18332375a58539` |

Apple Swift6.4.0.34.1 / clang2100.3.34.1, arm64-apple-macosx27.0.0; Swift6, strict-concurrency complete, warnings-as-errors. Only local `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` was set. No global compiler selection changed.

```text
/opt/homebrew/bin/python3.12 Tests/HQ/search/run_zayit_refresh_controls.py
  --repo /Users/m1/builds/otz-integration-zayit-refresh-82e3b3e5/source
  --output /Users/m1/builds/otz-integration-zayit-refresh-82e3b3e5/<phase>
  --expected-product-sha <exact before or after SHA above>
```

Full one-line argv, compiler invocation, source inputs, binary hashes, raw stdout/stderr and observations are retained in the packet. Every native case ran in a separate process under deny-network and deny-write rules for canonical validation, SDK and root release paths. The runner verifies all input hashes remained unchanged.

| Final phase | Actual job | UTC interval | Result | Runner time |
|---|---|---|---|---|
| baseline03 | job_e1d2ae00fd82 |00:07:53.728682–00:07:57.575961|5PASS/13FAIL/0SKIP/0NOT_RUN|3.263056917s|
| candidate01 | job_024f6e143562 |00:08:53.813109–00:08:57.212824|18PASS/0FAIL/0SKIP/0NOT_RUN|3.020688834s|

Both compiled successfully without diagnostics. Each of the18 processes ended with zero held continuations. These timings are recorded observations, not a performance comparison.

| Case | Original | Candidate |
|---|---|---|
| `status_success` | PASS | PASS |
| `discovery_success` | PASS | PASS |
| `offline_ready_fallback` | PASS | PASS |
| `unavailable_error` | PASS | PASS |
| `generic_error` | PASS | PASS |
| `newer_status_wins` | FAIL | PASS |
| `newer_discovery_wins` | FAIL | PASS |
| `superseded_error_skips_fallback` | FAIL | PASS |
| `selected_database_changes` | FAIL | PASS |
| `profile_changes` | FAIL | PASS |
| `shared_selection_revision_changes` | FAIL | PASS |
| `same_url_new_selection` | FAIL | PASS |
| `selection_round_trip` | FAIL | PASS |
| `cancelled_status` | FAIL | PASS |
| `fresh_request_after_cancel` | FAIL | PASS |
| `cancelled_discovery_error` | FAIL | PASS |
| `completed_removal_retires_refresh` | FAIL | PASS |
| `missing_database_retires_refresh` | FAIL | PASS |

## Preserved earlier failures and fixture correction

1. Preparation job8f8e0abbf63d failed with Python indentation error before execution. Corrected preparation63b062559dc5 succeeded. Both records are kept.
2. baseline01 job0b9ec48010c4: fixture helper access-level compile error;0 executed cases,19 NOT_RUN. Only the helper's access level was corrected.
3. baseline02 joba098b7c96820: actual5PASS/14FAIL. Read-only tracing then proved that an independently mutable bridge URL was not a supported source boundary. The fixture was coupled to the original observation, that artificial case was removed, and the remaining18 assertions were preserved. baseline02 is retained but its extra failure is not used as causal product evidence.
4. baseline03 is the final causal baseline on unchanged product source; candidate01 uses exactly its18-case inputs.

The original package-readiness and transfer-cancellation suites were read for applicability, not replayed. They cover service/validation/transfer boundaries rather than this shared data-controller refresh race. Existing production-v40 engine, SQLite and install evidence retains its original scope.

## Resources, retention and review

The original mac-storage plan, exclusive workspace flock and real live-process lease were used. Each Swift phase reserved512MiB plus the shared4GiB margin and root's known64MiB source allowance, after reading current live leases. Historical completed reservations were not counted as live. Baseline03 admission observed33,595,465,728B free; candidate01 observed33,560,670,208B. Both had no other live leases in the original registry at that instant. The leases were closed in finally; no compiler remains active in this lane.

Owned base `.storage-pin` and `.fleet-preserve` are retained. No canonical corpus, managed index, shared SDK or foreign cache was altered or deleted. Source, failed runs, candidate outputs and module caches remain on Mac2; only the compact raw packet excludes reproducible module-cache contents.

Independent reader_system source review is CLEAR on the exact7031aa7e product, with no test recount or service/UI acceptance. See PEER-REVIEW.json.

## Remaining acceptance and rollback

The Zayit Asana task remains open for composed-app SearchDataView behavior, actual UIKit search/result opening and device requirements. This change does not turn component acceptance into application acceptance. It does not add source fencing to separate install progress callbacks, nor does it qualify actual package removal through a filesystem double. A new current refresh remains the authority for displaying a retired source's successor state.

The branch has only this product delta, its focused QA and evidence. Root may integrate it in the next wave after review and matching source admission. A normal revert of the product commit restores the original refresh behavior; no data migration or engine rollback is involved.
