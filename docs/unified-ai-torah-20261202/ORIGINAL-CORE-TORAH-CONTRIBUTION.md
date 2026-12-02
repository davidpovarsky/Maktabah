# Original Core source contribution and worker completion

Base: `ff3e4110215fe2d4e5634616fff806ffa512436f`.
Worktree: `Maktabah-pro02-domain-tools-20261202`; branch
`pro02/maktabah-domain-tools-20261202`. PRO-03 owns final integration/release.

## Ownership and exact change

| Source | Ownership | Change |
|---|---|---|
| Source/Otzaria/Actions/.../Engine/ActionExecutor.swift | Original downstream ActionCore | Native contribution admission in the existing reader.getSection branch; replay-route identity; completion waiters on the same per-request ledger. |
| Source/Otzaria/Actions/.../Engine/ActionSourceTextContribution.swift | New downstream adapter contract | Native-only typed callback, exact executor/request/context binding, bounded actual source references and domain JSON. |
| Source/Otzaria/Actions/.../Engine/ReadSectionActionTests.swift | Original downstream Core tests | Four additional tests reuse the original SectionState and MockPorts. |

No upstream UI, original thirteen native routing files, source installer, query
engine, dispatcher, permission store, journal or transport is copied or replaced.
The accessible registered Maktabah worktrees were read for these exact owned
paths before editing; no dirty ActionExecutor/HostAdapter path was overwritten.

## Admission

`executeSourceTextContribution(_:context:read:)` accepts only the original
headless `reader.getSection` action. It enters the same Core executor, policy,
work grant, readiness, quota, deadline and retained request ledger. The native
callback runs only after those checks and receives the exact immutable request,
execution context and original port invocation. Nested requests cannot inherit
the alternate reader. A native contribution's replay identity cannot be reused
through an ordinary wire call or replaced with another native callback.

The callback returns actual resolved source references plus the domain result
JSON. Core verifies work and revision identity, segment count and the complete
result size before returning it. Domain JSON is output data; it creates no
authority. Ordinary reader requests retain their existing source-text response.

This seam lets the original Hanlin host delegate read/cite to the SAME shared
TorahProviderRegistry while preserving current-work consent. It does not widen
search scope. The original scoped search alias remains authoritative until the
actual shared query provider supports the same before-query work restriction.

## Actual worker completion

Original `ActionDeadline` deliberately returns cancellation/deadline promptly
while a noncooperative port may still finish later. Handoff therefore cannot use
only completion of the outer `execute` task. `waitForOriginalWorker(_:context:)`
joins the SAME worker through its existing `onWorkerFinished` callback and
original per-request ledger. The caller first closes admission and joins its
original execute call. No polling, extra worker or cancellation-as-drain claim
is introduced; normal action deadlines remain unchanged.

## Qualification

Four new `ReadSectionActionTests.testNative...` methods cover original work/quota
admission, nested-request and replay isolation, wrong-source/oversize refusal,
and real worker completion after cancellation has already returned. They do not
claim real corpus bytes, native editor mutation, UI, account or device evidence.
The parent is the sole Native runner. No tests were executed by this author.
