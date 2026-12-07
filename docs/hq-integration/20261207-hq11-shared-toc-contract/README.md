# HQ11 shared TOC contract repair

HQ11 failed at 2026-12-07 00:38:08 UTC compiling MaktabahAction: the shared BackendCoordinator could not see ReaderTOCStructureSelection declared only in the app session implementation. The preserved original log is on Mac2 at sdk15-published-consumer/build/hq-stage2/simulator-build-for-testing.log; original supervisor receipt remains under runtime-execution/hq-debug-app-e4c21e0a-11.

## Change

Move the existing 13-line declaration unchanged to LibraryBackendModels.swift next to the original navigation contract. No duplicate, ABI/serialization change, new module, backend method change, project graph edit, generated input edit or dependency preparation. The original Xcode verifier now checks its single source owner and exactly one shared model membership in every actual consumer target.

## Executed evidence

* iOS 27.2 Simulator arm64 Swift 6 strict concurrency: entire original shared model source plus a typed contract witness PASS.
* Native macOS original model compile and witness execution PASS: exact Codable keys and values, provider/work normalized identity and nil/foreign refusal.
* Original project verifier PASS. All seven coordinator consumer targets contain the same contract once.
* Four negative target mutations reject a missing shared model in Action, Share, SpotlightPreview, SystemIntents.
* Exact before/after reconstruction proves unchanged declaration bytes and otherwise identical two product files.

Native job job_861c6c9a6c69 completed exit0 at 12:51:04 UTC. The original managed capacity plan/lock/lease was used with a bounded 0.5GiB incremental estimate and unchanged4GiB OS margin. Two earlier managed CLI attempts ended before any compilation (job_ca231945b1d0 and job_c1d85b44fff6, exit64): mac-storage build is an xcodebuild-only wrapper, not a generic command runner. A first negative-fixture generation command had a regex quoting error before any mutation check; the corrected exact-line selector then executed all four negative cases.

This evidence does not establish full app compilation, extension runtime, UI, archive, signing or distribution. HQ11's original failure remains unchanged. The full-app continuation and its original10GiB+4GiB capacity gate remain open.
