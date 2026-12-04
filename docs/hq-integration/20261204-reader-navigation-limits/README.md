# Reader navigation limits: publish only for the current source

The original detached navigation-limit calculation could publish an old book's part/page limits after the reader changed book, part, connection, database or backend state. It could also continue publishing the remaining fields after an original synchronous observation callback changed that source.

This change is confined to `Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift`, inside `updateNavigationLimits()`. It captures the original connection, database, archive and existing backend metadata once. The same three original query functions run on that captured connection. Before each observed field assignment and the existing macOS callback, the method checks the current book object, legacy locator state, part, connection, database, archive, backend identity/generation and adapter enablement against that captured scope.

The original early returns, part clamping, weak capture, query implementations, caches, callback, surrounding navigation methods and all other source files are preserved. Replacing only the new method with the recorded original method restores the entire original file byte for byte.

## Qualified result

| Phase | Product checks | Separate setup checks | Compile | Runtime / wrapper |
| --- | --- | --- | --- | --- |
| Original `baseline03` | 121 passed, 93 failed, 214 total | 81 passed, 0 failed | 0 | 1 / 1 |
| Corrected `candidate01` | 214 passed, 0 failed, 214 total | 81 passed, 0 failed | 0 | 0 / 0 |

Both phases ran on the same Mac2 host with the same Apple Swift 6.4 compiler, SDK, runner, 214 ordered product expectations and 81 ordered setup expectations. Compiler and runtime stderr were empty. Every owned process was terminal after each phase. All 38 source inputs were stable during each execution; 37 dependency files are identical between phases. Only the allocated product file and its derived Reader receiver differ. The runner independently enforces the exact ordered inventory, unique names, actual/expected verdicts, complete child execution and subprocess exit codes.

The 30 groups cover ordinary part values and clamping, repeated cached reads, absent or backend-qualified entry state, disconnected entry, changed/cleared book and part, a different book object with the same ID, mutation of the same book's backend locator, connection replacement, reconnection of the same connection object, archive replacement and disconnection. They also cover original backend commit/resource-generation changes, exact book/part ABA, an unchanged resource witness, normal initial-content completion, source changes during each of the three observed writes, and a genuine rejected old-scope calculation followed by a successful calculation for the new source. The final retry has four additional assertions for the rejected first result.

## Original implementation and boundaries

The fixture compiles 26 complete original files and four derived Swift files, for 30 compile inputs. Thirty-eight original source/reference snapshots are bound to the allocated base Git tree. The derived receiver uses 22 exact source fragments, including the complete allocated method, original observed properties/current-book observer, edition invalidation and connection accessor. The complete original `BookConnection`, `SQLiteDatabase`, models, cache, content coordinator, backend coordinator and macOS-disabled Otzaria adapter are retained.

There are two reversible transformations of original code in the fixture:

1. The full original `BackendCoordinator.shared` initializer receives a new disposable `UserDefaults` suite and the same intended initial backend. Original commit and resource-witness methods run without registered providers or participants. The exact original initializer is recoverable by the recorded inverse.
2. The original detached Task expression is assigned to a test-only local handle and appended to an observation array after creation. Its body is unchanged. Every negative case awaits the actual `Task.value`; there is no replacement scheduler, artificial delay or sleep-based oracle. The whole original method is recoverable by the recorded inverse.

The archive-path and availability ports admit only two new disposable SQLite files. Both are created through the original SQLite implementation and opened read-only through the original `BookConnection.connect`. A thread-safe, top-level C trace callback records the real SQL statements without changing them. Unrelated compressed-data and abbreviation endpoints fail if reached. Original model and text helper declarations are either whole files or exact recorded members; no replacement query or model implementation is introduced.

The suite verifies actual SQL values/traces, task completion, confined fixture-book queries, database byte and inode preservation, trace detachment, and removal of the isolated defaults values. Original Observation callbacks cause the reentrant source changes. The retry evicts only its own book's original ID-keyed total-parts cache and consumes remaining one-shot observation callbacks before arming the retry; the original cache policy is unchanged.

## Limits of the claim

This is a **current-scope publication check**. Exact scope-preserving book or part ABA is deliberately accepted. It is not a general request-generation cancellation mechanism. The connection's database/archive and global adapter/backend metadata are sampled through existing APIs; the change does not introduce an atomic cross-thread database/backend snapshot. It cannot prove an unobserved adapter or database change-and-return between samples.

The real query route exercised here is the original macOS adapter-disabled SQLite route. The original backend coordinator's metadata changes are exercised with no provider registration. Actual iOS adapter/provider/corpus transitions, full Reader lifecycle, rendered navigation controls, UI automation, SDK builds, device acceptance and full App/native campaigns are outside this component result. The source guard includes adapter enablement and the existing backend identity/generation, but this packet does not claim to have executed an enabled iOS adapter.

## Retained setup failures and correction history

No rejected setup attempt is counted in the qualified result:

| Attempt | Actual outcome | Qualification |
| --- | --- | --- |
| `baseline01` | Compile failed because original cache model dependencies were missing from the fixture closure | No runtime/product/setup completion claim |
| `baseline02` | Compile succeeded; runtime terminated with SIGTRAP before complete case evidence | Existing own crash report identifies MainActor inheritance in the test-only SQLite trace callback |
| `diagnostic01` | LLDB refused before inferior launch because this noninteractive session lacked debug permission | No stack or product execution obtained; debugger was not retried and no host/security permission changed |

The existing system report, incident `A475F568-6D6F-4253-9C6A-92E04CA06805`, traces the test callback's actor check through the genuine SQLite/BookConnection query. Its exact 11,916 bytes have SHA256 `2152968563aa236fd9ac03d558f0fc8bd0bdca839b915e0803648a6ed9ce1ec3`. The correction moved only that C callback to file scope, retaining the original thread-safe recorder and fixed inventory. Both qualified phases then used the same corrected runner. The failed attempt's uniquely named defaults suite was separately inspected and cleaned; only its known `activeLibraryBackend.v1` value existed, and the actual post-cleanup export was empty.

Six pre-native preparation snapshots are retained separately as runners, source manifests and fixed inventories. They are preparation history, not additional test executions. The corrected qualified runner is SHA256 `2f574944461d8b8449e2871d599f52430616d342aec61b38fc034ef6a53549f7`.

## Immutable evidence

- Base: `82ed7d0c6f89a730ea24cdb56f387f450d353ce8`.
- Product before: `5df1249a6f4adab791c54c06e9c02af1e0252650d77327dc5b7bb00f0ecfef6f`.
- Product after: `493faa9900538d798bab1bc6ad88ce040a53784e078de8c36541ffe7d559b22a`.
- Fixed 214 + 81 inventory: `d1b125881efe228f0c1b1b7bad5d6e61ed62bd25a65944c21f6913112ec85428`.
- `NATIVE-RAW.tar.gz`: `9d32157f951a39d226be9058bd40a76130b357d172b20410cb278a1f69a5d464`, 373 raw files plus their index. This includes all retained attempts, complete source snapshots, generated Swift, commands, raw case outputs, fit/admission/process receipts, the original crash report and the debugger refusal.
- `RAW-INDEX.json`: `ce4d73fd62d865bd89154162b508cf50a2c39b13a63baee926edbc843895d433`.
- `PAIR-QUALIFICATION.json` recomputes both exact inventories, rehashes the archive/unpacked files, reconstructs all 60 qualified generated inputs, verifies the 76 qualified source snapshots and binds 38 original preimages to the base tree. It also records the exact compiler and all qualified RESULT/INPUTS/CASES hashes.
- `PRODUCT.patch` contains only the allocated method change. Its original blank context lines are retained as raw diff evidence.

The new runner is `Tests/HQ/reader/ReaderNavigationLimitsControls.py`. Raw qualification can be independently inspected without rerunning native work: unpack the archive to a fresh `darwin-receipts` directory beside the proof files and inspect the original sources, commands, inventories and outputs. `QUALIFY.py` performs that static reconstruction/Git binding in a fresh evidence directory. Original full native campaigns remain under their existing owners.
