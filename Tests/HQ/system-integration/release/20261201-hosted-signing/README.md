# Explicit hosted TestFlight route — source controls only

Base: 42ff934aa2ce461d89c273963d4ee05ff784cf81.

The manual signing workflow previously selected only the historical or isolated self-hosted Mac. The explicit hosted input now selects the existing xcode-27 hosted pool. The standard default and both previous label expressions remain exact. All 85 signing steps, five owner-verification steps, 210-minute limit, triggers, signing secret names and production acceptance gates remain exact.

Private evidence retention gains only the corresponding explicit hosted identity branch. It requires exact xcode-27 labels, RUNNER_ENVIRONMENT=github-hosted, the authenticated GitHub Actions runner group, and all existing macOS/ARM64/source/run/attempt/job/name/current-state checks. Standard and system-integration predicates are unchanged. Retained metadata identifies the real hosted producer; no runner identity is simulated. Publisher, Parts, input/IPA hashes, private exclusions, full readback and pre/post job checks are unchanged.

The exact existing hosted SDK observation demonstrates the label/group allocation, not signing success. GitHub documents the environment variable and ARM64 hosted label:
- https://docs.github.com/en/actions/reference/workflows-and-actions/variables
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners

## Validation

On the existing Google Cloud Linux source-control host, the actual-file/Git retention suite passed all 12 unchanged original methods plus one hosted identity method with 13 refusal subcases. Service metadata and unsigned payloads are explicit fixtures. The two existing owner-gate wiring methods also passed. YAML inversion and exact source inversion prove the bounded change. The enum/schema consumer search found no separate strict downstream consumer in Scripts, Tests, tools or workflows.

This is source/configuration evidence only. No workflow dispatch, Apple signing, native/UI acceptance, upload, TestFlight processing, runner registration or canonical branch change occurred. All original SDK, source, owner, real UI/native, signature and delivery gates still apply to a future exact candidate.
