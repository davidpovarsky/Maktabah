# Isolated final-completion runner route

## Scope and reused implementation

This change closes the observed scheduling collision between TestFlight and already queued Search Gates work. The original TestFlight selector includes `otzaria-final-20261124` and `xcode-27`; multiple independent jobs use the same tuple or the generic `xcode-27` selector. Adding another label to that worker would not remove its eligibility for the old queues.

The implementation reuses the routing and private-retention identity pattern from published commit `4748aa8e9b54fe721d9b98772d5457a7e0a9546c` (`ci: isolate system integration release runner routing`). Only the explicit route and dedicated label names differ: `final-completion` selects `[self-hosted, macOS, ARM64, otzaria-release-completion-20261130]`. It does not share the independent R1 owner's `otzaria-system-integration-20261130` label. No product changes from the R1 branch are adopted.

Both existing workflows accept the optional choice `runner_route=final-completion`; omitted or `standard` retains each original selector. In Sefaria validation it affects `runtime27` and its two sequential Release consumers. The existing runtime mode conditions are unchanged. In TestFlight it affects only `build-sign-and-upload`, after the existing authentic owner-approval job. All source, toolchain, SDK, native, Release, signing and delivery predicates remain in place. The R27 concurrency suffix changes only for the explicit dedicated route.

The two private raw retainers bind the selected route to the exact authenticated job/run/attempt/source and current runner name. Their standard predicates remain unchanged. The original success handoff and final Release gate are unchanged. Job `labels` describes the requested selector, so it does not prove that a registered worker lacks extra labels; registration requires the separate exact readback below.

## Registration contract — root owns execution

No runner is registered or started by this source work. Use the existing owner Mac and installed runner binary, a fresh isolated Otzaria work directory, a run/attempt/job-specific name, and one-job `--ephemeral` lifetime. For the existing runner configuration command, the custom label argument is exactly `--labels otzaria-release-completion-20261130`. The normal three default labels are `self-hosted`, `macOS`, and `ARM64`.

Before starting its listener, read back the actual registration and require the exact case-insensitive four-label set above. Never append `xcode-27`, `otzaria-final-20261124`, `otzaria-final-20261126-acceptance`, the independent R1 label, or another generic/custom label. Do not replace another registration or start an unscoped service. A fresh job and queue observation must bind the intended published candidate, run, attempt, workflow and selected dedicated route before creating the short-lived token. Sequential Release jobs need sequential one-job workers; a single ephemeral registration does not execute all three stages.

The committed baseline has 75 job selectors. The dedicated set matches none of the unrelated alternatives, including the original MiniApps selector and the separate R1 route. The old shared set matches 45 jobs, while adding `xcode-27` to the dedicated set would match 31. The one free-form source selector, `ZAYIT_PRODUCTION_RUNNER`, was observed absent through the authenticated repository-variable API at `2026-11-30T02:19:58.420892+00:00`; its current fallback is `ubuntu-latest`. This is a bounded observation, not a guarantee about later queue/variable changes. Repeat only that necessary live registration admission when the final workflow is actually ready.

GitHub documents cumulative label matching and default labels at <https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/use-in-a-workflow>. Its ephemeral runner contract is documented at <https://docs.github.com/en/actions/reference/runners/self-hosted-runners>. Those label facts were checked against the official documentation; no runner API mutation was performed.

## Actual source controls and preserved first controller failure

The source baseline is `fe110713d0822994eb594a6e75b08a0e5349a059`. Strict duplicate-key YAML parsing proved that removing only the declared route choice, selected runner expressions and dedicated-only concurrency suffix produces the exact prior parsed workflow values. Source-bound selector enumeration reproduced the original collision and the generic-label negative, while the dedicated labels had zero unrelated matches.

The first controller requested two R27 methods, but the unchanged existing launcher ignores method-name arguments and executed its complete 11-case suite. All 11 passed. The wrapper then failed its mistaken expected-count assertion. `controls-1/RESULT.json`, its log, and `verify-routing.py` are retained unchanged as that failed controller, without relabeling its status.

The completion controller authenticated every unchanged input and the actual successful 11-case R27 log, reused those results, and ran only the still-unexecuted TestFlight suite: 12/12 passed. There were 23 actual test cases overall and 15 explicit new dedicated-route refusal variants. Temporary Git/filesystem fixtures were real; GitHub metadata and transport were explicit test doubles. `controls-2/RESULT.json` records the final source-only result and the prior failure. No native, SDK, Release, signing, registered-runner or TestFlight acceptance is granted.

Final source bindings, genuine qualified SDK inputs, exact NOTICE, authentic protected-delta approval, actual native/Release acceptance, current capacity and service authentication remain separate delivery prerequisites.
