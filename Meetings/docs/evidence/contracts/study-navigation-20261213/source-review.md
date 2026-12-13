# Study navigation — source review and focused test receipt

## Outcome and scope

The focused canonical-acknowledgement helper tests passed once: **12 tests passed, 0 failed, 0 skipped, 0 cancelled**. The test process exited with code 0 and empty stderr. Its own reported duration was 516.54574 ms; the process wrapper measured 0.764 seconds.

This directory preserves that existing run. No tests were rerun to create this receipt. The complete stdout string retained in the SentinelX tool result is saved unchanged as [stdout.log](stdout.log). Node emitted its human-readable test reporter output, **not TAP**; this evidence does not convert or reconstruct it. The original process metadata and before/after hashes are retained in [result.json](result.json).

The executed command, from the Meetings root, was:

```text
/usr/local/bin/node node_modules/tsx/dist/cli.mjs --test tests/contracts/study-navigation.test.ts
```

The process started at **2026-12-13T03:30:59.098405+00:00**, with child PID **404826**. The exact SentinelX script reference was **script_job_7be5ebfe03984b46af0baaf6a4eab443**, captured from the returned command path. The tool did not return a separate job ID field. Its interpreter process returned code 0, with duration 0.83 seconds and cleanup=true.

## Product source changes

[studyNavigation.ts](../../../../packages/communication-web/studyNavigation.ts) adds `recordLocalStudyAcknowledgement` around the unchanged core reducer. It validates and records the canonical event first. A rejected event retains the core rejection and unchanged state. An accepted event advances the shared anchor, sequence, and duplicate-event barriers. When a visible local anchor already exists, the helper preserves that anchor and the current follow choice, and reports `applied=false`. A fresh client without a visible anchor retains the original restore behavior.

[MeetingsApp.tsx](../../../../apps/meetings/components/MeetingsApp.tsx) now passes an explicit `navigationRevision` to the reader. Explicit source opening, return to follow, a newly shared source, and an accepted canonical navigation advance the revision. Local scrolling, pointer updates, selections, and acknowledgements that preserve an existing view do not. Both the canonical refresh path and the successful local-publish acknowledgement path use the helper.

The previous MeetingsApp SHA-256 was `529638eff62d550a7c3986f538ccc94f21c2945cc909c7e897cb260a48c2a00a`. No core contract, wire protocol, native SDK, upstream source, dependency, or service configuration was changed in this lane.

## Focused acceptance

The [12 helper tests](../../../../tests/contracts/study-navigation.test.ts) cover:

- A late acknowledgement preserves newer local scroll, pointer and selection, while shared state advances.
- An acknowledgement for the shared source preserves an explicitly chosen private source.
- A fresh restore still requests reader navigation.
- An existing follow choice remains intact.
- Successive acknowledgements advance replay barriers without replacing the private view.
- Duplicate events, stale sequences, equal sequences, another room, another presenter, an ungranted epoch, and an unknown wire field remain rejected without mutation.

These are helper-level TypeScript execution results. They do not establish a full application build, browser acceptance, native application acceptance, public-network acceptance, or physical-device acceptance.

## Exact tested source

| File, relative to Meetings | SHA-256 |
|---|---|
| apps/meetings/components/MeetingsApp.tsx | 075d50394275ba3db2388a9a915d7646da9668fe7d2d64988387243ab5b3b3ed |
| packages/communication-web/studyNavigation.ts | 9486bd93172ad7f0879eedd3e8c3b6177366ecaa1dd1ba8f8cd66ecb7e22b5f5 |
| tests/contracts/study-navigation.test.ts | 1e4ef7ad95dc8c66edfe3cf70d77d895766caf7d1bff852ad9a4330ccfbdf7d1 |
| packages/communication-core/index.ts — unchanged dependency | efaa7dc37e3bbe015fa4699f8ff218a4dcbccfb5115d5bde131d0e38709dccae |

The process receipt records matching hashes before and after the run for all four files.

## Independent source review of the reader

The root-owned [SourceReader.tsx](../../../../apps/meetings/components/SourceReader.tsx) was reviewed at SHA-256 `3f0e057078c4ca650426ea87c4cb490322734e422b4ecdde966363c7bd11b1f4`. This was a source review, not another test execution.

The reviewed reader uses the explicit navigation revision for incoming scroll writes. A local scroll change or a late acknowledgement therefore does not itself invoke the incoming scroll setter. A leading sample and one trailing sample read the current DOM position and current anchor. Source scope, explicit navigation, and unmount cancel pending trailing work. Cleanup clears remote-scroll suppression. Scroll fractions remain fractional and are clamped to the contract's valid range.

No blocking source finding remained for the scoped text-scroll correction. The parent reviewed and accepted the MeetingsApp/helper changes separately.

## Open acceptance boundaries

**PDF and image scroll restoration remains a separate open acceptance item.** Available payload bytes do not establish that an asynchronously rendered PDF canvas or image has reached its final display height. This source review and the helper tests do not prove restoration to the intended pixel position after those layouts complete.

The full animated-wheel, remote-follow, private-scroll, source-jump, and browser gates require the coordinated application build and browser acceptance owned by the parent. This evidence does not relabel any earlier browser failure or establish that those gates passed.
