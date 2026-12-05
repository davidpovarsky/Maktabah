# Original global-search result selection lifecycle — wave 2

## Outcome

The existing deferred UnifiedSearchSessionController.openResult route now retains the query/mode/distance selected by the user and checks the original search/source identity before library lookup and again before navigation.

One actual Apple Swift component run on the baseline passed **13/27** cases and failed **14/27**. The identical test driver and cases on the candidate passed **27/27**. Both compilations used Swift 6 mode, complete strict concurrency and warnings as errors. No case was removed, skipped, retried or relabelled as a native UI acceptance.

The tests execute the complete original method and original configuration getters on the real Swift task runtime, with explicit in-memory library, backend/profile activation and navigation boundaries. **Native Reader UI, live engines/databases, actual device behavior and full application acceptance remain NOT_RUN here.**

## Source, ownership and task

- Task: [Advanced Global Search](https://app.asana.com/0/0/1220546245946205). All parent notes were reviewed; its current Asana API response contained zero subtasks.
- Parent: 3c948a5e35c9f4f1f3567a36093dc487b6c9a18b.
- Branch: otz/integration-search-wave2-82e3b3e5.
- Workspace: /Users/m1/builds/otz-integration-search-wave2-82e3b3e5/source, Scaleway Mac1.
- The current original upstream HEAD was read from the remote and pinned to 4203de5fd77beb119e5826e039be1a61325f7be0. Its complete nontruncated Git tree does not contain the edited controller.
- Classification: downstream-owned search coordinator, with a shared reader-routing seam. The change stays inside that existing coordinator; it adds no engine, reader, store, navigation adapter or dependency.
- Product file: Source/ZayitSearch/UnifiedSearchSessionController.swift.
- Test file: Tests/HQ/search/GlobalSearchOpenResultLifecycleTests.py.
- Before whole-file SHA256: 5510458c0ee1d932dadd960faaee915b66aa614b261b88c6d1179f8f8553f6c8.
- After whole-file SHA256: 3e0bcd3bc621f4e92a32344dcc5268e3e42188871fc4262fd56fae22f1d870f7.
- Root explicitly assigned the original routing repair and its regression. Existing workspaces, SDK producers, frozen consumer, runtime drivers, cancellation repair, lockfiles and original upstream code were preserved.

## Reproduced problem and repair

The existing initial guard rejects an already-dirty/cancelled result. Its fallback then schedules a Task. Before this change, that task had no later generation, source or cancellation check and read the session's mutable query/mode/distance when it eventually navigated.

The original resolver and the fallback both use the original library lookup. A first unresolved lookup can therefore queue a later retry. The regression supplies an explicit first-miss/second-hit library boundary and runs the real resolver/method. Immediately after openResult returns, the test changes session/source state without suspending the main actor. Consequently the queued task necessarily sees the later state; there is no race decided by an arbitrary sleep.

The repair snapshots the existing search generation, existing requestConfiguration and active data-profile ID. The unmodified configuration getter already includes backend ID, backend generation, selected books, query, scope and the applicable engine options. It intentionally excludes the loaded-result display filter. Both new guards also retain the existing dirty/cancelled checks. No replacement identity algorithm was introduced.

The result value and edition/highlight payload remain captured by the original method. Query, reader mode and distance are now captured before scheduling. This also preserves the exact selected spelling when a later whitespace-only edit is equivalent under the existing trimmed request configuration.

The original table/content-ID interpretation, lookup, MainActor.run, history preference, manager.openBook, resolved-book/locator registry route, errors and Zayit adapter remain in place. The repair does not interrupt a synchronous library read; it rejects a stale handoff before it can open a reader.

## Focused executed coverage

| Group | Actual scope |
| --- | --- |
| Queued identity fences | New search generation, reset, query, selected books, mode, advanced option, backend ID, backend generation, data profile, cancellation, and invalidation |
| Lookup boundary recheck | Profile or backend generation changes during the controlled lookup are rejected before navigation |
| Selected request preservation | Equivalent trimmed query retains the exact selected query; local loaded-result filtering does not invalidate a valid selection |
| Existing fallback behavior | Otzaria, legacy b table and numeric table content IDs; missing book and unparseable table |
| Existing immediate behavior | Resolved book, exact locator/edition through the original registry route, registry failure |
| Existing Zayit behavior | Current hit uses the original adapter; stale hit keeps the original rejection |

Every case also observes that the task-owned navigation manager is released. This verifies completion of queued work even when a new guard returns without any library access. The test does not infer task completion from a timer.

The driver compiles nine complete original production files and the unchanged original SefariaRef declaration. It copies eight complete production declarations verbatim from the controller/presentation files; each declaration's line, SHA256 and source are recorded. All live engine, database, UI, keyboard-dismissal and persistent history work is outside the stated component scope.

## Commands and receipts

The actual driver command follows this form for baseline and then candidate:

~~~sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
/opt/homebrew/bin/python3.12 Tests/HQ/search/GlobalSearchOpenResultLifecycleTests.py \
  --repository /Users/m1/builds/otz-integration-search-wave2-82e3b3e5/source \
  --variant baseline \
  --baseline-ref 3c948a5e35c9f4f1f3567a36093dc487b6c9a18b \
  --output /Users/m1/builds/otz-integration-search-wave2-82e3b3e5/baseline-attempt01 \
  --module-cache /Users/m1/builds/otz-integration-search-wave2-82e3b3e5/modules \
  --swiftc /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc
~~~

The candidate command changes only variant and its distinct output directory. All exact compiler commands, original input bytes, toolchain output, stdout/stderr, result records, source preparation and original storage plan/lock/closed lease receipts are preserved in the raw packet. The baseline's actual nonzero result is retained.

- Baseline Sentinel job: job_57b79cac4942 — compile exit 0, runtime exit 1, 13/27.
- Candidate Sentinel job: job_ef680fd22113 — compile exit 0, runtime exit 0, 27/27.
- Toolchain: Apple Swift 6.4 (swiftlang-6.4.0.34.1, clang 2100.3.34.1), arm64 macOS 27.0.
- Original mac-storage admission reserved 512 MiB incremental for each component phase, with observed foreign leases and the shared 4 GiB margin. Both leases closed after their actual child exited.
- No simulator, Rust build, engine build, SDK build or Google workspace was used.

See SOURCE.json, BEFORE.json, AFTER.json, PACKET-MANIFEST.json and the complete compressed raw packet alongside this handoff. These receipts qualify this component and exact source. Root retains application integration, UI/regression acceptance and release responsibility.

## Review and rollback

The inverse of the two inserted guard blocks/snapshot block and three argument substitutions reproduces the complete original controller byte-for-byte. The public change is one ordinary commit with [skip ci]; no automatic cloud build is requested. Reverting this single product delta restores the prior routing behavior without a data or schema migration.
