# Reader jumps: preserve the source of asynchronous results

## Problem and bounded correction

The original `jumpToPart` and `jumpToPage` captured a numeric book ID, then obtained the reader's mutable connection from a detached task and published the result without the existing source validator. If the reader switched books, connections, archive contents or backend state while a query was pending, the result and its follow-up callbacks could be applied to the new reading context.

Only those two original methods in `Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift` change. They capture the original connection and its DB/archive scope before dispatch, retain the original queries and normalization, and pass a source-identity predicate into the already-existing complete `updateContentState(with:validating:)` implementation. The predicate checks the current book object, its still-legacy locator, connection, DB/archive, backend identity/generation and adapter enablement. A qualified book is rejected at the legacy entry point. The original publication implementation checks the predicate between observable assignments and callbacks, including synchronous observer reentry.

The current part and page are deliberately excluded from the predicate because a valid result writes them. Exact source-preserving ABA and ordinary arrivals within the same book remain permitted. No new request token, cancellation mechanism, renderer, query engine, model or storage path is introduced. The previously accepted `updateNavigationLimits` body and every other byte of this file are preserved by a complete two-method inverse.

## Actual execution

The sole original baseline completed all **715 product checks across 63 scenarios**, with **401 passing and 314 failing**. All **269 separately counted setup predicates passed**. Compilation exited 0; the runtime and strict wrapper exited 1 because of the recorded product failures. There were no compiler or runtime diagnostics, and no process remained in the owned group.

The single candidate execution passed **715/715 product checks and 269/269 setup predicates** on the same Mac2 host and compiler. Compilation, runtime and the strict wrapper all exited 0, with empty compiler/runtime stderr, unchanged source and dependency inputs after execution, and no remaining owned process or cleanup signal. The full ordered inventory and every expected value are identical across the pair; exactly the 314 previously failing actual values changed. This is one bounded correction to the two methods, not 314 separate defects.

The candidate source is SHA256 `d605ecd8bda986e1b399366c3437a61dd95db101f2f12b50620ea7c3c6d776a9`, against original SHA256 `493faa9900538d798bab1bc6ad88ce040a53784e078de8c36541ffe7d559b22a`. The frozen runner is SHA256 `0bca94ba7c5d5b96c0df82948f8c74e7352a0a7f070c260e443b45945402502a`; none of its oracles changed after the original baseline.

The fixed controls cover both jumps with changed book identity, a different object sharing the same numeric ID, cleared books, mutable qualified locators, connection replacement before access and during real SQL, reopening the same connection, archive/DB changes, backend identity/generation changes, missing and qualified entries, absent content, normal initial-load completion, same-resource witnesses, permitted source-preserving ABA, repeated valid arrivals, and a rejected obsolete result followed by a successful new-source retry. Seven synchronous reentry stages per method assert exactly which already-completed effects are permitted and which later effects must stop. Three additional page cases retain the original nil/zero/negative part normalization.

## Original implementation and explicit fixture boundaries

The runner retains 44 complete original source/reference snapshots. It compiles 29 whole original Swift files and 33 exact original member extractions in a 33-file compile closure. This includes the actual BookConnection, SQLiteDatabase, cache and models, all three original Zstd Swift wrappers, the macOS-disabled adapter, and the complete BackendCoordinator.

The Reader receiver contains the original observed fields, current-book observer, connection accessor, edition invalidation and complete publication method. Only the two original Task expressions receive reversible local handle observation. Every negative assertion awaits the actual task; no copied dispatcher or timing sleep stands in for completion. A top-level nonisolated SQLite trace callback records and gates a real query. Its bounded semaphore ceiling is a setup-failure guard, never a success oracle.

The original BackendCoordinator singleton initializer alone is reversibly directed to a newly created disposable UserDefaults suite. The original coordinator commit and resource-witness behavior remain intact. Archive location and availability are restricted to two newly created fixture SQLite files; abbreviation metadata supplies an empty original ShortsMapping only for fixture IDs. History, annotation loading and window presentation are declared recording endpoints. The unused qualified-provider persistence endpoint fails if reached. These ports do not claim execution of the production history/annotation stores or a mounted window. The real files' bytes and inodes, original query activity, runtime decoder version, task joins and defaults cleanup are separate setup predicates.

## Exact original dependency

The application pins Zstd revision `f8745da6ff1ad1e7bab384bd1f9d742439278e99`, version 1.5.7. A read-only snapshot of the existing original package cache preserves all 74 required C/header/package/license files and the original 31 translation units. A private sequential build executed 31 Apple clang commands and one archive command, all exiting 0. Its source manifest, actual commands, all 31 object hashes and archive bytes were verified; no source changed during compilation.

The actual static archive is 3,970,288 bytes, SHA256 `3a40f92afbff0a767a4300e59cee3836e2ae891f27502f33297e90d990c7f790`. Both Swift phases must use these exact bytes. This is a new private build of the original pinned source for this component, not a claim that it reproduces the full application's historical package binary. No shared package cache, Homebrew installation, build system or package resolution was modified. The installed 1.6.0 dependency was excluded.

`PRE-NATIVE.md` preserves the proposal before execution. The builder, launcher and raw phase records retain the actual flags, toolchain, resource admission, owned process lifetime, source inverses and setup corrections. Preparation-only failures are kept separate from runtime evidence.

## Retained verification

`RAW-EVIDENCE01.tar.gz` contains 388 original raw artifacts plus their index: both phase inputs, all generated compile inputs, actual commands and outputs, fixed case inventories, real binaries and disposable fixture DBs, the 74-file dependency snapshot and its 31 actual objects/archive, and admission/process-lifetime records. The archive is 5,927,677 bytes, SHA256 `1efd7af404fbe9f3b3b0bed19c32657142e47015b61bacc1e8e7c0131467e47f`. Reproducible module caches are explicitly excluded; all raw artifacts remain on their original host as well.

`PAIR-QUALIFICATION.json` independently joins the archive and unpacked bytes, 44 original Git inputs, all 88 phase snapshots, 66 original member extractions, 66 reconstructed generated inputs, exact compiler arguments and dependency identity, all named checks and strict exits. Its SHA256 is `e4742183256a11c8be7cae26ba4db4ad4d29b090aeebda7dc775abc6a11ae680`. `QualifyReaderJumpEvidence.py` performs only this retained-evidence verification; it never compiles or executes Swift. The first invocation could not create a temporary report directory as the repository owner in the root-owned evidence directory. The unchanged verifier succeeded as the actual evidence-directory owner while still performing Git reads as the repository owner. Both receipts remain; no permissions or native execution changed.

## Limits

This proof establishes current-source publication within the declared original Reader receiver. It does not establish atomic DB/archive/backend sampling, cache-source isolation, general latest-request cancellation, enabled iOS adapter transitions, mounted slider/window behavior, full application acceptance or performance equivalence. Original queries and cache effects can occur before their result is rejected. An observable assignment that has already begun is not rolled back; the predicate prevents subsequent effects. Existing broad native/App/SDK/release gates remain separate.
