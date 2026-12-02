# Original Hanlin Live continuation mode — source handoff

## Outcome and ownership

This tranche adds an explicit execution mode to the existing original Live runner for the already authored two-turn OpenUI XCTest. It corrects exactly one diagnostic-stage literal in that new test. The application, SDK pins, shared manifests, project, default Live test and saved-conversation helper remain unchanged.

Base: `4e7262920401d3cc8766b116f854404f45bf0f63`.

Topic: `otz/pro03-hanlin-live-continuation-20261202`.

Canonical worktree: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-hanlin-live-continuation-20261202`.

OTZ-PRO-03 Hanlin owns this three-file source tranche and its evidence. The root integrator owns intake, final source preparation, the matching Apple UI bundle and any actual provider/native run. The earlier A2UI `34c3612a786edd7a61ad4005b6ea1fc0fa67547e` branch is not a dependency and was not changed. First-app Hanlin `9bc` and Anytype `38d` remain the declared source/binary route.

| File | Ownership and change |
| --- | --- |
| `Scripts/CI/runtime27-hanlin-live.py` | Existing downstream original acceptance driver. Adds only explicit case selection, original-fixture-bound continuation witness validation and case-specific reporting. |
| `Scripts/CI/test_hanlin_live_continuation.py` | New downstream focused policy/source controls. Synthetic record and OS resolver fixtures are explicitly identified; they are not UI, provider or native evidence. |
| `Maktabah-iOSUITests/HanlinConsumerAcceptanceTests.swift` | Existing downstream native acceptance test. One literal in the new continuation method: `configureCompleted` to the actual original producer event `configurationCompleted`. |

The existing runner's provenance includes `271a9a2cb2819f9abaeab89b32a794fc25815843`; the new XCTest was originally authored in `faa7ba71a830fb9bae5de15dea8c1fb7c02b5e78`. This is a scoped acceptance extension, not an upstream SDK sync or a replacement runtime.

## Execution contract

The unchanged default selector is:

```text
HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderUsesCanonicalCoreAndRevokesReadConsent
```

The new explicit selector is:

```text
HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities
```

The future native owner uses the same original launcher and credential input contract with this exact command:

```sh
python3 Scripts/CI/runtime27-hanlin-live.py --api-key-stdin --final-product-source --continuation-case
```

`--continuation-case` without `--final-product-source` is rejected before dispatch. Duplicate, unknown or arbitrary selector flags are rejected. `EXPECTED_CHECKOUT_SHA` must identify the actual immutable integrated checkout. Local Mac execution still requires an explicit original `OTZARIA_LOCAL_RUN_ID` UUID; a genuine GitHub run keeps its original run/attempt identity. The credential arrives on the original bounded standard-input route and is never added to an argument or a child environment. No native command was run for this handoff.

The new mode selects exactly one case on the original 11-inch iPad matrix. It does not select the default test as a second case, import a Release continuation, change the timeout, provide a model-response fixture, or retry a provider to obtain a pass. The original no-overwrite attempt directories and owned cleanup remain authoritative.

The original fixture and paragraph oracles supply the public `book:<id>` and paragraph start line. The driver constructs the expected question from those independent values and the current nonce, never from a returned model answer or UI text. It accepts only the new case's `otzaria-hanlin-live-continuation-<nonce>.json`, with an owned regular file, private permissions, exact schema and original credential scan.

The witness must bind the selector, model, nonce, original SwiftUI container, exact follow-up button/question, valid conversation/session identities, two distinct original run identities, one activation and two completed runs. It must preserve the unsent draft and original capability reference/attachment/revision, absence of sent capability attachments and workspace. `providerWireBodyInspected` must remain `false`: this test inspects the original SDK transcript/metadata and native UI, not the provider transport body.

The original finite diagnostic must be present without overflow. Its original input/configuration/session opening occur once; both runs must open, finish and settle, with two successful completion callbacks bound to their original session and no stream failure or session invalidation. These checks supplement the actual XCTest's saved-conversation, metadata, exact-once question and real native-control assertions.

A successful future native report is distinctly named `LIVE_ORIGINAL_HOST_CONTINUATION_NATIVE_PASS`, representing **one conversation and two original runs**. Native116 and Release114 acceptance remain false in this focused report.

## Source and build integrity

`SOURCE-PROOF.json` records exact pre/post method hashes, the eight changed runner declarations, three new helpers and 24 byte-identical original guard declarations. In particular, `bind_original_build`, `application_source_admission`, `source_context`, actual App Group/fixture resolution, SDK verification, redaction, evidence admission, private-input cleanup, execution ownership and artifact restoration are unchanged.

The original retained-build allowance is still exactly these two CI paths:

```text
Scripts/CI/runtime27-hanlin-live.py
Scripts/CI/test_hanlin_live_diagnostic.py
```

The new control file and the changed Swift test are **not** added to that allowance. An old UI bundle therefore cannot be relabelled as this corrected test. Root must prepare the exact final source manifest and compile/export a matching original UI bundle before this case can receive native credit. This tranche changes neither the source manifest nor a build receipt.

The old Live method remains SHA-256 `879cbc1cd500c0c3fd35c88a90a8fa80492c78ce47640dad10ce504570638af3`; the shared saved-conversation helper remains `5ad884631fa5b475cd6752c71d2029711432b1adb6c2a3bf7b1dda27689169f8`. The corrected new method is `c5a5829dd2f0e6d089c83ae50bf6c0cad3cce7a21ccde5a469db259c84b13fb3`.

## Actual verification and retained failures

| Attempt | Actual outcome | Scope and receipt SHA-256 |
| --- | --- | --- |
| 01 | 1 source-contract test FAIL | The unmodified native test requested `configureCompleted`, which the actual original enum cannot emit. `745c2e77ce6f32aafdb3be4dd14719d160330e15d9835eb3139db0556df809c3`. |
| 02 | 18 PASS, 1 ERROR | New production Python guard/source controls. The source literal is corrected and its contract passes. The declaration control could not find `swiftc` on ubuntu's default PATH. `35f3c5aec9a8e9ade8134a780c5609ac2f5771560aec8d9c8647c71fc4e9ce5a`. |
| 03 | 1 PASS | Only the affected new-selector declaration control, using the already installed Swift 6.4.3 x86_64 frontend via an explicit PATH. Actual original `-dump-parse` declaration and runtime-group validators; no Apple typecheck or native execution. `b582d247ecfddd7e709f0b320526883b23d47b93474a1236c365ff2b82d5bf14`. |

The effective result is **19 distinct new controls passed**, using 18 unchanged passes from attempt 02 plus the one corrected declaration-control execution in attempt 03. No single all-green 19-test rerun is claimed. The source proof demonstrates that only that declaration test changed between attempts 02 and 03. The previous source and all raw failed outputs remain retained. A transient Sentinel reconnect obscured the attempt-03 response; its already completed result was read back without rerunning it.

The controls exercise the actual new production admission/selection/capture methods. They include mode isolation, final-source requirement, old-case rejection, independently expected question/locator, UUID and run cardinality, exact capability reference and UTF-8 identity, strict boolean preservation, completion/session/cancellation/failure/overflow rejection, schema/duplicate/size bounds, file permissions, parent redirection and credential scanning. Synthetic filesystem tests replace only OS container/database resolution; no rendered response, model output or live-provider success is fabricated.

Original suites such as `test_hanlin_live_diagnostic.py` were not replayed. The unchanged default Live provider case was not run. The original 17 SDK native checks remain with their original owner. `git diff --check` passed.

Full canonical evidence is under:

```text
build/artifacts/hanlin-live-continuation-20261202/
```

The raw per-attempt results/logs and exact source proof are also retained beside this handoff. They are source-policy evidence only.

## Open acceptance

Apple compilation of the corrected matching UI bundle, original App/SDK admission, native execution of this explicit case and the two real provider turns are **NOT_RUN** for this tranche. No signing, simulator, device, provider or release operation was dispatched. Native outcomes and source reuse must remain bound to their actual immutable inputs.

Independent source review is requested against frozen patch `d0d2b4400cbdc9f309a4e0f3fc05548883613c4628f39f8458adcbdd80d68f61` and is pending at this source handoff. Root retains source review/intake and native admission; no independent review or native pass is inferred from the controls above.
