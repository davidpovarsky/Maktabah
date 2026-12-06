# Zayit installation publication belongs to the selected source

## Result and immutable parent

This successor is for the next wave, not the frozen first release consumer. Parent: f8e4b95d5ddf70392795aed9952f45bbbe94808d. Branch: otz/integration-zayit-mutation-82e3b3e5. Mac2 checkout: /Users/m1/builds/otz-integration-zayit-mutation-82e3b3e5/source.

The unchanged parent compiled and executed all 19 new focused cases: 10 PASS, 9 FAIL. With the minimal product delta, the same 19 cases and exact same four QA inputs compiled and passed: 19 PASS, 0 FAIL, 0 SKIP, 0 NOT_RUN. This qualifies the original controller's source-specific publication, not an actual package installation or full application.

## Reproduced defect

The original install method captures its database and lexical input for the service, but every asynchronous progress callback unconditionally writes to the shared controller. Both error catches also publish unconditionally. If selection A changes to B, an explicit original refresh can accept B's ready state before A's next progress/error arrives. That late A publication then replaces B's state with downloading, incompatible, or failed.

The baseline reproduces this with six kinds of source retirement: another database; a new selection of the same URL; A-to-B-to-A; a changed shared selection revision; a profile ID change; and a profile version change. It separately reproduces typed errors after changing database, generic errors after changing profile, and old errors after removing the selected database. All held service calls are completed before the decisive comparison. Baseline failures are retained verbatim in BEFORE.json and RAW.tar.gz.

## Minimal original product change

Only Source/ZayitSearch/ZayitSearchDistribution.swift changed. Inside install, capture the original selection observation and profile alongside the original database. A MainActor Sendable closure checks that observation, profile and current database before admission and immediately before progress/error UI publication. The complete-file inverse check restores exactly the parent bytes.

An installation that succeeds still increments the original revision once and executes the original refresh of the currently selected source. Those two statements are unchanged and are deliberately outside the old-source publication guard. Six stale-progress success cases and a separate old-source success case prove this distinction. The original service remains responsible for mutation ownership, storage validation and cancellation.

The original preflight, service arguments, current-source error mappings, refresh implementation, remove, cancel, all pre-controller code and the engine/ABI are unchanged. No installer, generation field or observer was introduced.

## Exact identities

| Input | SHA-256 |
|---|---|
| Parent product, 49,755 bytes | 4048c159d11c89ea987ba1ac1c55dba1754b029987e65758fba16250a0ac0447 |
| Candidate product, 50,553 bytes | 0cc66c318da715ee78ce06ee1659d9c446e697ce61a76e99b77cc4e58c826367 |
| Parent complete controller | f01f91c27acf9eb8e61aa3c0542710c2163416629f3a4c15c52fb4b97cacbf35 |
| Candidate complete controller | 3fed01b69a60fa75e7ff7a4ea0c3d4b1ee5c1a2578f98e00253ab006ce8c29bc |
| Original state/manifest/error prefix | 75d75c0bca97611fe784d282414e0bfdd86da1f3f7b5a3aabea5bc8430b92c94 |
| Unchanged original boundary fixture | d331d4b624d5421e213360710543f2054ad6674132eefb3bbed52d619be718f3 |
| New install boundary extension | a646eaec823d3847e6f0d930945fc19bb7dfcee7eaa881e8791ddaf520d49d74 |
| New 19-case controls | 5208b8b826189cbdcb0908b4a832a92239aac0bc536e3284de89147f7518bee4 |
| New focused runner | f76ea720c5f7c0d09d425160944d072f6ca6518749660c5e1516a670760eecfb |
| Baseline executable | 9edcd38b508fa44a63cc3f80202d83f2a39b6e04b4a39dfc1b8acfe376a4584f |
| Candidate executable | 93886921e4e4da18d6379199801a3e45d24e1838eb1b73c2d87d00c98f8b858f |

The controller is extracted whole, byte-for-byte, from byte 45,088 through EOF. Its original prefix is bytes 0–4,515. The only added product compiler input is import Combine. Artifact validation, filesystem, network/install service, SQLite and Rust are not compiled by this harness. The unchanged refresh fixture is concatenated with the explicit install failure/progress-drain fixture; it is not a replacement product implementation.

## Actual commands, toolchain and terminal evidence

Both supervisors used the original mac-storage plan, exclusive workspace lock and real running lease, with 512 MiB growth plus the shared 4 GiB margin and observed live peer leases. They closed with estimate zero. No foreign job or workspace was changed. Local DEVELOPER_DIR selected Xcode.app; no global selection changed.

Toolchain: Apple Swift 6.4, swiftlang-6.4.0.34.1, clang-2100.3.34.1, arm64-apple-macosx27.0.0. The runner uses Swift 6 strict concurrency and warnings-as-errors. Compiler stdout and stderr are empty in both runs.

Baseline job job_37c19419fbe3: 2026-12-06 00:50:52.162075–00:50:57.261774 UTC; runner elapsed 4.014188s. Candidate job job_93903f6198a2: 00:52:07.647986–00:52:11.169171 UTC; runner elapsed 3.039790s. There were no failed fixture or compile attempts in this task. The baseline is a real product failure under the same accepted fixture.

Reproduction command, on an appropriately admitted Mac workspace:

    DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /opt/homebrew/bin/python3.12 Tests/HQ/search/run_zayit_install_publication_controls.py --repo /absolute/owned/source --output /absolute/new/output --expected-product-sha 0cc66c318da715ee78ce06ee1659d9c446e697ce61a76e99b77cc4e58c826367

The original controller runs in native Combine/MainActor/Tasks. Each case executes as a separate process under a sandbox denying network and writes to canonical validation, SDK and root release directories. Eight progress callbacks are deterministically drained in each run. The fixture attaches a TaskLocal lifetime token while the held actor invokes the original callback; the original callback's Task copies those task locals, as read from the installed Swift interface. Token release acknowledges actual task retirement, including discarded publication. There is no sleep-based ordering, product test hook, or acknowledgment based on reproducing the source predicate. NATIVE-TASKLOCAL-SOURCE.json retains the exact installed interface identity and relevant initializer.

All 38 case processes ended with zero held continuations. The candidate records 124 executed assertions. Existing refresh18/27, Rust, production-v40 and full-app gates were not rerun or recredited.

## Cases

| Case | Parent | Candidate |
|---|---|---|
| current_downloading | PASS | PASS |
| current_installing | PASS | PASS |
| current_unavailable_error | PASS | PASS |
| current_response_error | PASS | PASS |
| current_generic_error | PASS | PASS |
| current_cancelled_error | PASS | PASS |
| current_operation_in_progress_error | PASS | PASS |
| missing_database_preflight | PASS | PASS |
| missing_lexical_preflight | PASS | PASS |
| selected_database_progress | FAIL | PASS |
| same_url_selection_progress | FAIL | PASS |
| selection_round_trip_progress | FAIL | PASS |
| shared_selection_revision_progress | FAIL | PASS |
| profile_id_progress | FAIL | PASS |
| profile_version_progress | FAIL | PASS |
| selected_database_typed_error | FAIL | PASS |
| profile_generic_error | FAIL | PASS |
| missing_database_error | FAIL | PASS |
| successful_old_source_revalidates_current | PASS | PASS |

## Provenance and limits

The downstream path is absent from the already reviewed untruncated maintained upstream tree bismillah-100/Maktabah at 4203de5fd77beb119e5826e039be1a61325f7be0. PROVENANCE.json retains that prior source receipt with its exact SHA; it does not claim a new upstream sync. AGENTS.md and PROJECT_AGENT_GUIDANCE.md match the reviewed parent exactly. The current explicit root assignment authorizes this downstream scope.

These are explicit service, selected-source and profile doubles. Tests exercise the exact original controller and native scheduling. They do not establish real network/download/storage/engine, UI, multi-window, physical-device or TestFlight acceptance. They also do not introduce an automatic refresh when selection changes: every tested current-source status has an explicit original refresh. The change fences late publication; it does not itself reset already displayed old-source state or serialize overlapping calls. Original service ownership remains unchanged.

Asana1220539465608963 under regression parent1220539630830553 remains OPEN for application/device acceptance. No source was written to the frozen consumer, no CI or upload was dispatched, and no canonical corpus/index was rebuilt or touched.

## Evidence custody

BEFORE.json, AFTER.json, CASE-MATRIX.json, SOURCE-CHANGE.json, TERMINAL-JOBS.json and the exact compressed PRODUCT.patch.gz provide direct review inputs. PATCH-ENCODING.json proves exact decompression; the uncompressed raw patch remains in the pinned Mac workspace and RAW.tar.gz. RAW.tar.gz contains original commands, stdout/stderr, all case results, exact compiled source captures, both native executables and supervisor source/lease receipts; RAW-MANIFEST.json validates each member on readback. Regenerable module caches are excluded from Git but retained under the pinned owned workspace. No cleanup was performed.
