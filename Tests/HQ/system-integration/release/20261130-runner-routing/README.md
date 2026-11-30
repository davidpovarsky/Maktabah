# Dedicated system-integration release runner

## Problem and exact scope

On 2026-11-30 the Maktabah repository had no registered runner and two earlier Search Gates jobs were queued for `[self-hosted, macOS, ARM64, otzaria-final-20261124, xcode-27]`. Registering a generic worker would take those unrelated jobs. The native R27 workflow also used the generic `xcode-27` label. The dedicated route keeps one independent owner worker available without consuming or cancelling another producer's queued work.

Both release workflows now have an optional `runner_route` choice. The default `standard` preserves every previous runner label and predicate. The explicit `system-integration` choice selects exactly `[self-hosted, macOS, ARM64, otzaria-system-integration-20261130]`. It deliberately includes neither old project labels nor `xcode-27`; the existing Xcode/runtime selection still verifies the actual toolchain. Only the three R27 release jobs and the TestFlight signing job support this route. Other native diagnostic modes are unchanged.

The R27 concurrency key gains a suffix only for the explicit dedicated route. Its original default key and all acceptance steps, conditions, dependencies, credentials boundaries, source checks, SDK admission, native matrix, signing and delivery predicates remain unchanged. No SDK artifact or source admission has been fabricated.

## Evidence retention identity

The original R27 retention predicate expects a GitHub-hosted runner group named `GitHub Actions`; a repository self-hosted owner worker uses a different group. Its old predicate is preserved for `standard`. The dedicated route requires the exact four labels, authenticated job/run/attempt/source, positive runner ID and equality between the authenticated job's runner name and the current `RUNNER_NAME`. TestFlight retains the same existing owner-worker checks, with the explicit dedicated label set only when selected by the dispatch event. Unknown routes, cross-route metadata, extra generic labels, wrong worker names, attempts and source SHAs fail closed.

The reviewed private transport SHA-256 remains `5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f`. These changes affect routing and evidence transport identity; they grant no native, signing, SDK or release acceptance.

## Validation

- Real Mac Ruby/Psych parsed both complete before/after YAML workflows. After removing only the explicit routing choice, runner expression and dedicated-only concurrency suffix, every other parsed value was identical. Each default expression evaluated to the exact previous `runs-on` value.
- The existing R27 retention suite passed all 11 tests, including the new dedicated-route positive and 8 negative cases.
- The existing TestFlight retention suite passed all 12 tests, including the new dedicated-route positive and 7 negative cases.
- Tests used actual temporary files and Git repositories with explicit synthetic authenticated-service metadata and unsigned diagnostic payloads. They are not an actual native job or signing run.
- Source was transferred by pinned SSH as a SHA-256-checked archive, then normalized to canonical Git LF text; the unchanged private transport pin was verified before the controls ran. The attached JSON and full logs record the exact limited scope.

No runner registration, workflow dispatch, archive, profile, IPA or TestFlight upload is claimed by this source validation. A fresh exact candidate source, qualified SDK handoff, owner approval, real native acceptance and signed archive are still required.
