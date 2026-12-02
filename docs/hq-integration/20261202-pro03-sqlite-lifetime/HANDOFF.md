# Original SQLite lifetime correction — source handoff

## Decision and ownership

The actual original-source deterministic child failed with SIGILL. The one-file corrected source then passed four focused Linux controls once. This is source and portable runtime evidence; the Quality Lab defect stays open for its independent post-fix check.

- Base/HEAD at freeze: **f14bc210f2dd72b86f9714e74f8f3f9913cd1027**.
- Branch: **otz/pro03-sqlite-lifetime-fix-20261202**.
- Worktree: /mnt/development/projects/worktrees/Maktabah-otz-pro03-sqlite-lifetime-fix-20261202.
- Sole writer: OTZ-PRO-03 Hanlin worker, allocated by root after QA's handoff.
- Root owns integration and commit authorization; the existing SDK worker owns publication. Unified Documents retains final shared merge/publication.
- Defect: https://app.asana.com/0/0/1221097401313307 . Quality Lab retains the original stress reproducer and independent retest. No QA stress phase was rerun here.

## Exact correction

Only Source/Otzaria/Core/OtzariaSQLiteConnection.swift changes in production. Its downstream Otzaria lineage is 31832e7d52e94b34bb82241611726f88ff474363, last changed by 2288cb392294e78979cb891ca07a768da46015f3 for Swift 6 Sendable conformance.

| File | Role | Frozen SHA256 |
|---|---|---|
| Source/Otzaria/Core/OtzariaSQLiteConnection.swift | Production correction | 2f15ef14ba6ce1b71176b241db097bf47ec5c713069568a0fc0e5e72377e0978 |
| Tests/HQ/sqlite/OtzariaSQLiteLifetimeAcceptance.swift | Focused actual-source controls | 5cd0b82718c2d79cdbb8fc22b612e964a663a337e20a6cf19501dffa61e152b4 |
| Tests/HQ/sqlite/run_otzaria_lifetime.py | Finite compiler/child/receipt driver | 2549a40d9d367276ad3282251e377880fb14071fd6ed57be6074066058ed45e3 |

The production preimage is 2,291 B / cd813cd219f84f3a6cabbb926cb9217197ef5c20b1bda28a36aa2df486395823, Git blob81f5707dd0d93676cad97220b3a582b528cf8892. Its published f14 body, QA manifest and actual baseline compiler input match.

Only deinit changes: close the remaining original handle directly, instead of calling close(), which synchronizes to the connection's serial queue. The final strong reference can be released by that same queue. The existing read closure promotes weak self before using the handle; an active reader therefore prevents destruction, and a queued weak reader cannot resurrect a deinitializing connection. Destruction has exclusive access to the remaining handle.

The explicit close(), read, initialization, read-only flags, error behavior and two companion SQLite files remain byte-identical. Explicit close still serializes, clears the handle and is idempotent. No new engine, queue, thread pool, synchronization key or public API was introduced. This does not add a general reentrant close() API inside a read callback.

## Actual controls

The existing root OtzariaSharedCorpus product/test target was inspected. No Kit/Zstd graph or existing package suite was built. The new controls follow Tests/HQ/sqlite's existing standalone style and test-only Mirror access to an actual synchronization object.

Actual compiler: /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc, Swift6.4.3, x86_64-unknown-linux-gnu. Commands compile the three full original SQLite files and the focused test with -swift-version6, -O, -g and the system SQLite3 header/library. No original method was reconstructed or replaced.

| Attempt/case | Actual outcome | Boundary |
|---|---|---|
| Original same-queue final release | **SIGILL(-4)**, no timeout | One deterministic final release on the original private queue reproduces __DISPATCH_WAIT_FOR_QUEUE__ |
| Corrected same-queue final release | PASS | Weak owner is gone; actual unique SQLite file descriptor is closed |
| Corrected off-queue final release | PASS | Direct cleanup closes the actual handle off the queue |
| Corrected held original read | PASS | External owner release cannot destroy active work; original Hebrew row completes; joined owner/handle are released |
| Corrected explicit close | PASS | Held read precedes close completion; double close is safe; later read returns original databaseClosed |

The Linux /proc/self/fd oracle checks each unique real fixture. It does not dereference freed handles or substitute sqlite3_close. Four corrected cases ran once; the same-queue case also ran once against the original source as the retained RED.

Baseline compile exited0 in26.013708s with empty diagnostics. Its child exited-4 in0.946237s. RESULT:5,816B/5d9af820735427cef396c965d05b04cd71a857b86f3fcfef4b22a23f0a0fab09. Raw crash stderr:2,902B/82c9f9166cb53cba74a23c6c326a6b9f9fb7b6fb8882449d8da7b39b3309932c.

Corrected compile exited0 in15.318403s with empty diagnostics. All four children exited0 without timeouts or stderr. RESULT:9,022B/022228d8986d34da5bfcf5df3fddd0915b50dd44a275581e53f08273314ee0a2. Every compiler/control input is hashed before and after; only the connection source differs between attempts.

## Execution and evidence

Executed once each with the original owned driver:

- python3 Tests/HQ/sqlite/run_otzaria_lifetime.py --mode baseline --output /mnt/development/projects/worktrees/Maktabah-otz-pro03-sqlite-lifetime-fix-20261202/build/sqlite-lifetime-fix-20261202/attempt01-original-own-queue
- python3 Tests/HQ/sqlite/run_otzaria_lifetime.py --mode candidate --output /mnt/development/projects/worktrees/Maktabah-otz-pro03-sqlite-lifetime-fix-20261202/build/sqlite-lifetime-fix-20261202/attempt02-direct-deinit

Output directories refuse overwrite. Baseline requires the exact failing source hash and runs only its one case. Candidate requires changed source and runs four named cases. Compiler timeout is90s; child timeout15s. Real command, PID, exit/signal and raw logs are retained; baseline reproduction is never relabeled a successful runtime result.

QA's directory was initially unreadable as ubuntu and normal Sentinel. Exact lstat showed UID1001/mode2700. Under root's later read grant, pwd confirmed d_povarsky=1001; the original summaries and three crash stderr/receipt pairs were read through that account, without permission changes. The QA/ copies are byte-exact. Summary f06eb6ac99bcbe9bb16525d628a871206e358152a84edf9ab203d20031d5950f and reproduction605248be63da4cc53fff36b03a7703e2be9934774d2b5e13c27fa60f39840704 retain the real3/3 failures and prior passing workload phases. This worker did not execute that binary/campaign.

Worktree creation succeeded at f14 but inherited skip-worktree entries; the first physical source read returned FileNotFoundError. SETUP/ preserves that failure and the actual clean-state recovery. Only the three original SQLite files were materialized using Git's worktree-only restore with ignore-skip-worktree-bits. No configuration, permission or peer source was changed.

## Remaining acceptance

The independent Mini reviewer has reported no source/control blocker; its sealed receipt is a separate review artifact. Root commit authorization and Quality Lab's exact committed-source post-fix stress check remain pending at this handoff. Apple/App/native, full corpus, SDK/provider, signing and TestFlight are separate gates. The be600-based Debug importer is a different lineage and receives no acceptance credit from this f14 correction.
