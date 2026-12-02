# Original host harness: shared Torah qualification

## Exact scope and ownership

This extends the existing `tools/hq-hanlin-host-contracts.py` runner with `--shared-torah`. The new mode selects the three added methods in the original `Tests/HQ/hanlin-host/OtzariaHanlinHostAdapterTests.swift`. It uses the original full root HanlinSDK package, the existing ActionCore package, and the actual two app host source files. It does not construct an alternate SDK target from a copied dispatcher.

Parent is the sole Native runner. This handoff contains source and a runner, **not an executed test receipt**. No Swift command, dependency resolution, compilation or test was performed by its author. The archived original host-48 qualification and its frozen runner/source hashes remain separate evidence; do not rerun or relabel that cohort as these three new tests.

## Immutable composition

| Input | Required identity | How the runner consumes it |
| --- | --- | --- |
| HanlinSDK | `f74bf45fc848674b0c647d832364959ed4bff66f` | Full original root checkout and unchanged root `Package.swift`; original products from one package identity |
| TorahInspectorKit | `968893c1eb902b7a78e227cb6df9aa26980f96f2` | The same canonical URL and exact revision already declared by f74; one resolved package identity |
| Original ActionCore | Parent aggregate `c4a59558f761b3afa6e2c212656eafc0c3be100f`, tree `65c2ba136a1d3ee9f436b028231762f7601287ec` at `Source/Otzaria/Actions` | Direct path dependency on the unchanged original package, including its original resources |
| Host and installation | `b31a352cd12eef546c96a9254135c225f9dd466d` plus source-control projection `d15c49a7e612d13431debaa2f4409ed141153f8d` | Symlinks to the actual `OtzariaHanlinHostAdapter.swift` and `OtzariaHanlinTorahInstallation.swift` |
| Host tests | Same d15 source incorporated by the parent aggregate | Symlink to the complete original test file; run only the three named new methods |

The parent aggregate includes the original OTZ850 focused-window correction in ActionCore: a valid focused suffix may contain fewer segments than its requested maximum. The harness never edits, copies or replaces that Core implementation. Apply this runner-only follow-up to the parent aggregate before qualification; running it from the author's older base would qualify a different Core input.

The full f74 product closure is sufficient for these pure host methods. `HanlinTorahTools` uses `HanlinAgentCore`, `HanlinHostContracts`, `HanlinPlatformContracts`, and `TorahInspectorCore`. The real AgentCore in turn uses `HanlinChatCore`, the original Swift AI SDK products, JSON and the exact JSON Schema target. ChatCore brings its existing provider and OpenTelemetry dependencies. Those are resolved and compiled through the original root manifest. The actual APIs used here, including `HanlinHostInvocation`, `HanlinHostDispatcher.dispatchEvent`, `openWithContextTransition` and the portable schema validator, exist in f74.

No HanlinApplication, app Assistant facade, UIKit chat owner, external bridge or scene Composition is a target of this harness. Their app qualification still needs the coherent PRO-03 root and original owner inputs.

## Single focused invocation

From the parent-owned exact Maktabah aggregate, with a real clean full f74 Hanlin checkout:

```sh
python3 tools/hq-hanlin-host-contracts.py \
  --shared-torah \
  --hanlin-repo /absolute/path/to/full/Hanlin \
  --hanlin-sha f74bf45fc848674b0c647d832364959ed4bff66f \
  --artifacts-dir /absolute/path/to/host3-evidence \
  --scratch-path /absolute/path/to/host3-swiftpm \
  --timeout-seconds 1200
```

The runner sets the actual SwiftPM filter to:

```text
OtzariaHanlinHostAdapterTests/testSharedTorah
```

It also requires that the matching original declarations are exactly:

1. `testSharedTorahUsesOriginalDispatcherCoreAndSingleReader`
2. `testSharedTorahDoesNotInferBookConsentOrAcceptForeignReference`
3. `testSharedTorahRetirementJoinsOriginalLateReaderAndKeepsAdapterHistory`

The first two cover the real original dispatcher/Core admission, exact work and source fences, read/cite output and native source-control projection. The third joins an intentionally late original reader callback, rejects retired admission, and retains the adapter's existing history. They use explicit original backend/authority/receipt fixtures. They do not attest an installed corpus, model call, actual UIKit effect, original navigation ACK or signed device.

The shared mode refuses a broader prefix. It parses the actual XCTest pass lines and fails if the observed method set differs from those three declarations, even if Swift exits zero.

## Cache, input and resource boundaries

The generated package lives under `artifacts/package-shared-torah`; its default scratch directory is `artifacts/swiftpm-shared-torah`. It does not share the old synthetic `build/hh` directory. Parent may supply an already admitted dedicated full-root scratch directory through `--scratch-path`. SwiftPM's ordinary immutable checkout/download caches remain reusable. Do not remove existing caches, change original pins, rewrite the root manifest or replace original binary targets to make resolution succeed.

The runner checks the actual SDK checkout HEAD, tracked cleanliness and exact root manifest before and after the command. It also compares the physical SDK source/resource inventory against the tracked immutable input paths, rejecting extra ignored or untracked files that SwiftPM could discover. Normal build caches outside those source/resource paths do not participate. It records hashes for the compiled original SDK source/resource closure, the original Core manifest and sources/resources, the actual host/test symlinks, and the generated harness manifest. It checks those bytes, link targets and complete automatically discovered SDK/Core source inventories after completion, so a newly added file cannot escape the gate. Core source directory symlinks require explicit original provenance and are refused by this bounded runner. The resulting actual `Package.resolved` is saved, including all resolved third-party pins; the single TorahInspectorKit revision must equal 968 above. The parent's exact-source staging report remains the authority for the Maktabah aggregate revision.

A full root manifest can require additional original manifest/resource or binary artifact paths during SwiftPM graph validation even when their product is not built. Use the real correctly materialized original checkout. Missing original paths or unavailable dependency downloads are setup failures, not justification to introduce a trimmed SDK graph.

The default 1,200-second deadline covers resolution and compilation as well as the selected tests. This is an execution bound, **not a measured duration**. A cold full graph may be materially slower than the archived 240-second contracts-only runner. The command uses one build job. On POSIX, a deadline terminates its own process group and reports exit 124. No timing or cache performance claim is made before the parent's first Native run.

Artifacts are `inputs.json`, `input-inventories.json`, `swift-test.log`, `Package.resolved` when resolution produced one, and `result.json`. Success requires exit zero, the exact three actual pass lines, unchanged watched inputs and inventories, a clean unchanged SDK checkout, and the exact Kit pin. Source preparation alone is recorded as **NOT_RUN**.
