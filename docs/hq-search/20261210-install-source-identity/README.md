# Source ownership through Zayit package publication

Independent review of the canonical SHA fix identified two additional original boundaries: external compatibility did not require the supplied database URL to be the selected external source, and standalone installation could resolve a package, await staging, then promote it after the selected database or lexical file changed.

The external path now requires the current external bookmark and exact selected URL before hashing. Standalone installation captures the selected source and original database/lexical file observations before resolution. It checks them after the network resolver returns and again under the existing publication lock immediately before invoking the original publisher. Cancellation and active profile are checked with the same request. A rejected candidate removes only this installation's staging directory; the existing installed package remains the publisher's responsibility. No original publisher, engine, database, shared SDK, or user record is rewritten.

## Actual focused execution

The first SHA-only candidate 5643f0bd93390b89beb3ea3aee50498c46265428 is the baseline. External identity controls are 14 PASS / 3 FAIL on that baseline, then 17 PASS / 0 FAIL. Original asynchronous installation and promotion controls are 4 PASS / 11 FAIL, then 15 PASS / 0 FAIL. The 15 installation controls compile the original methods inside a Swift actor, including their actual await and lock-callback boundaries. All four compilations used Swift 6 strict concurrency with no compiler diagnostics.

The tests use actual temporary files and replacements, with explicit source/profile, network resolver, staging, lock and publication ports. They verify whether the real original orchestration reaches publication and readiness; they do not execute a network transfer, actual Tantivy index, the original atomic publisher, app installation, rendered UI, CryptoKit, or a physical device. Those gates remain separate. The raw failed results are retained.

Each new raw packet retains the runner and fixture, exact original source projections, actual compiler command, compiler path/hash/version observed before compilation, binary, runtime command, results and logs. `EVIDENCE.json` binds all members. The earlier 14-case packet retains its original bytes and receives only a separate provenance supplement.

## Executor and caller frequency

`ZayitSearchArtifactService` is the existing non-MainActor actor. Its synchronous streaming digest helper executes from that service; no MainActor work or detached replacement engine is introduced. `ZayitSearchSessionController.restoreIfNeeded` returns for the same ready configuration stamp before invoking package status. Visible `ZayitSearchViewModel.runSearch` and `loadNextPage` go through the configured repository/scoped page operation without invoking package compatibility. Core provider preparation may request status, but requires `managedInternal` and therefore uses the unchanged managed manifest path.

Opening Search Data or explicit discovery can invoke compatibility more than once for an external database. Those calls can require another full streaming hash; no size/mtime-only hash cache is added. Native multi-GB external-source latency remains open. An imported folder that bypasses this package service remains a separate admission boundary and is not certified here.
