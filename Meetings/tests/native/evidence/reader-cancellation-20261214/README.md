# Reader lookup cancellation — 2026-12-14

The native adapter already suppressed late reader navigation using its canonical
selection and follow-state guards. It did not separately cancel a reader lookup
when follow was disabled or the user selected a private anchor.

`StudyReaderResolution` is now the small internal production component used by
the adapter's existing `resolveForReader` path. It starts the original
`StudyContentAvailabilityResolver` in a task owned only by that reader operation.
Unfollow, a valid private-anchor change, stop and a replacement reader lookup
invalidate the operation and request cancellation of that exact task. Capability
lookups, Room state, media and the canonical refresh implementation are unchanged.

Completion still checks the operation generation and invokes the original
canonical/session/follow validation before the original callback. A cancelled
superseded child lookup ends quietly so a routine unfollow does not terminate
canonical polling; cancellation of the containing task still propagates.

## Executed component evidence

Tests instantiate this exact production component and the actual resolver.
A provider implementing the original `StudyContentEngineLookup` protocol records
each task's cancellation handler and `Task.isCancelled` after its controlled
continuation returns. No substitute Room or controller is involved.

Five tests verify:

1. Cancellation reaches only the owned lookup; a second lookup on the same
   resolver remains pending and completes normally.
2. A provider that ignores cancellation can return a valid local result later,
   but no reader callback is delivered.
3. Replacement cancels the prior lookup and only the current result is delivered.
4. Parent cancellation reaches the owned lookup and propagates to its caller.
5. A completed lookup still requires the current continuation-context validation.

A negative control removed only `work?.cancel()` from this component's
`cancel()`, while preserving generation invalidation. It executed 5 tests:
3 failed cases with 9 expected assertion/expectation failures, exit 1,
13.171 seconds. Delivery remained suppressed, but the provider never observed
cancellation. This shows the tests distinguish cancellation from result
invalidation; it is not a claim of executing the old full native adapter.

Restoring the cancellation call produced 5 passed tests, no skips, exit 0,
3.264 seconds. All provider continuations were drained by the tests. The exact
adapter source also passed syntax parsing; its LiveKit-dependent methods were
not executed or typechecked in this harness.

## Reproduction and limits

`result.json` records source hashes, commands, counts and log hashes.
`negative-control.patch` removes only the cancellation signal and can be applied
with `git apply --unidiff-zero` in an isolated checkout for the negative control.
Use the manifest from `../canonical-refresh-20261214/PortablePackage.swift`,
copy the listed exact files, and select `StudyReaderResolutionTests`.

Cancellation is cooperative. A provider that ignores it may continue until its
await returns; the generation and resolver cancellation checks prevent its late
result from reaching the reader. Already-started consumer UI actions still belong
to the original reader and require their own current witness/authorization.

This is verified production-component behavior, with source-reviewed and
syntax-checked wiring from `setFollowing(false)`, `setPrivateAnchor`, and
`stop`. Full native adapter execution and app/device/RTC/release acceptance
remain with the coordinated native integration route. There is no signing,
distribution, TestFlight, private-library scan or real message send in this work.
