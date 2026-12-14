# Aviv / Meetings V5 development checkpoint — 2026-12-14

## Identity and recovery

Aviv is an actual internal worker under Orly in conversation `conv-0357ceb249564939ba7fc5b2b7befe8b`, agent `agent-0c90e1757a5042dab92d4d02c09f913a`, run `chat-3f77ee506bf84752b4bff7c469aec650`. Prior conversations and identities are recovery sources only.

- Isolated worktree: `/mnt/development/projects/meetings-aviv-v5-0357ceb2`.
- Existing product branch: `feature/itorah-meetings-study-20261213`.
- Retained worker branch: `feature/meetings-v5-aviv-20261214`.
- Existing PR: [Maktabah#137](https://github.com/davidpovarsky/Maktabah/pull/137).
- PR base: `fix/otz-communication-lifecycle-b1d56428`, unchanged.
- Original local worktree `itorah-meetings-f3696f61` remains at `d0d10e0540553f015df0c5fbdfebebec979d992e`.
- No force push, protected-base merge, public deployment, real messaging, new billing, Apple permission change or signing release occurred.

The first three product fixes are already integrated at `18a741d049ad8ea9ad6e1e0d9fc9de659c19fdaa`. This checkpoint's commit also contains the subsequent source-opening fix. Final remote/PR head verification is recorded in the existing PR/Asana handoff, outside this commit to avoid a circular self-hash.

## Four product changes and exact acceptance scope

| Change | Source | Actual validation | Evidence |
| --- | --- | --- | --- |
| Shared-note drafts and lifecycle | `d3a3534e4161670863ab698b2d488243952fcd9c` | Same component harness: 5 FAIL / 2 PASS → 7 PASS. Original direct Note ACK/tombstone contracts independently checked. | [Notes review](../ui/notes-lifecycle-v5/REVIEW.md), [API contract](../ui/notes-lifecycle-v5/API-CONTRACT.md) |
| Original canonical session cleanup | `74b5eb679642e4495cb064bde3aaf001b7480784` | Same actual MeetingsApp component harness: 4 FAIL / 3 PASS → 7 PASS. Original pinned LiveKit disconnect and canonical leave implementations checked. Fresh production build1911131 and frozen capture passed. | [Cleanup review](../ui/session-lifecycle-v5/REVIEW.md), [build1911131](../build/final1911131/README.md) |
| File-sharing retry after changed rights | `18a741d049ad8ea9ad6e1e0d9fc9de659c19fdaa` | Same actual ShareDialog/React Aria/request/uploadFile harness: 3 FAIL / 1 PASS → 4 PASS. Full Web TypeScript check9.271s, no diagnostics. | [Rights retry review](../ui/share-rights-retry-v5/REVIEW.md) |
| Latest source-opening choice wins | This commit; MeetingsApp SHA-256 `b9f7381bfb5b0250369086484746c6df1c8684cb77dee63e416c8273a06217bb` | Same actual StudyRoom callback/tab harness: 3 FAIL / 2 PASS → 5 PASS. Full Web TypeScript check12.53s, no diagnostics. | [Navigation review](../ui/study-navigation-v5/REVIEW.md) |

These are separate measured cohorts, not a claim that all component tests were rerun on the final head. Test-controlled RTC/prejoin/unrelated views or HTTP boundaries are explicit in each review.

SourceReader retains SHA-256 `3c3f1069587c887ed74c6d50d6c972e1f3bae148959b22752d2d4f40814968a8`; ShareDialog retains `71328656a58ab2499a3379df7e3d6779210752d1f67282ef2d35a394d3035931`. The fourth change touches only StudyRoom source-opening and its cleanup generation inside MeetingsApp; the session release implementation is unchanged.

## Recovery and new-source Firefox acceptance

Full original histories for Web `4aed19114e37e4de39509e6df619affa425cff04`, native core `b4e88b876e400cd77da295cce345376fc5b15ad0` and Firefox `2da36e45651c9a2bf49c2ecb44bdbfa4f604ee10` were merged into the development branch. Native core package tree `3b0e5b5e18c2e55f44bb312871a2a0f76f669e74` remains byte-identical to that V4 cohort; this preserves its evidence scope without claiming new native execution.

The original Firefox7/7 on build410485 remains retained. New build **1881239** on source `d3a3534e`, integrated in evidence head `5de2b3c16a228abb67c7c8fa7d9462944137311b`, passed the unchanged original seven Firefox gates. The wrapper retained the original authority database and quota, the original driver, backend and packager. It did not reset the original authority or create an alternate issuer. Owned processes closed, and the original canonical end returned success.

Build1881239:146.741seconds; build ID `Rmui-eoWrysAqOc1KCZhh`; strict candidate2139files/26symlinks; manifest `e95b6816dbf917fa68d271150a29b7abfd0ddb14fd74396e4f02cc2f1b3405cc`. Firefox run:56.11seconds,7/7, zero page errors. Its exact source/binding and scope are in [the integration review](REVIEW.md).

Build1911131 belongs to cleanup source74b5eb6:181.52seconds, exit0, build ID `3YYHewe4TirIupfOLZLam`,39 source/20 dependency records unchanged, original frozen capture passed. The final two small UI changes add their focused browser regressions and fresh full Web type checks; no later production build or full Firefox run is claimed.

The initial build timeout1867349, unqualified wrapper worker-path attempt1876637, original failures and all baseline receipts remain preserved. No old evidence was relabelled or deleted.

## Seven original task rows and remaining acceptance

All original tasks and master were reread with children/comments. The master has exactly the seven existing A–G children; each A–G has no further child in the retrieved task data. Historical handoff logs are evidence, not duplicate development tasks. All seven remain OPEN.

| Original task | Work available in current development source | Remaining dependency or acceptance |
| --- | --- | --- |
| [MEET-A](https://app.asana.com/0/0/1221442247624761/f) | Original LiveKit room/service implementation; canonical session cleanup fixed. | Original authenticated live issuer/membership integration; public/TURN/native media acceptance; durable revocation of already issued RTC credentials. No substitute issuer was made. |
| [MEET-B](https://app.asana.com/0/0/1221442247657454/f) | Original upstream retained pristine; tested V4 reader/chat/UI deltas integrated. | Host/device responsiveness, screen-reader/keyboard and full original application acceptance beyond the scoped browser fixtures. |
| [MEET-C](https://app.asana.com/0/0/1221442159062056/f) | Original StudyAnchor/core, PDF/image readiness, notes, sharing-rights retry and source-opening fixes. | Real canonical corpus editions/rights/mappings, richer commentary/source-translation/page presentation and original Native↔Web source acceptance. |
| [MEET-D](https://app.asana.com/0/0/1221442080223323/f) | Original canonical chat/history and Web note API retained. Verified original Hanlin host composition seam and original rich-document writer/receipt APIs. | Authenticated business owner/provider/document reference, live original consent/witness→capture/operation/journal/outcome/revoke, qualified original native cohort. SharedWrites remains closed. |
| [MEET-E](https://app.asana.com/0/0/1221442247627692/f) | Original CommunicationKit core V4 tree retained. Reader adapter `fda28f12` and descriptor are already in original PR143/30fb10d1 route. | Original consumer application/native runtime qualification and device acceptance with exact producer/consumer pins. PR143 was not blindly transplanted into a different product base. |
| [MEET-F](https://app.asana.com/0/0/1221441994005179/f) | New-source unchanged Firefox7/7; four focused product regressions and exact source-bound build/type-check receipts. | Real Native↔Web, physical devices, network/TURN, accessibility, battery/performance/load acceptance. No synthetic fixture is represented as those gates. |
| [MEET-G](https://app.asana.com/0/0/1221441994007748/f) | Safe normal development integration into existing PR137; provenance and retained artifacts; no loose tested product patch without that handoff route. | Public deployment/licensing/owner/native/release gates. Jules review setup fails because the referenced action is unavailable; this is retained as CI failure, not a code-review pass. |

Root mapped requested QL-08/16/27 to Settings/Social/Services; no separate Meetings child justified a duplicate Quality Lab task.

## MEET-D source verification

Original callsite answer: Asana1221452965158594 / Maktabah PR142 `ce43429796227c55f89872beaf90964b3406afca`. Existing original writer/journal APIs in anytype-swift74af1199 and notebook-hebrew9cb2532c are not a missing generic API.

Latest Matan seam: Asana1221491202784340, independently inspected against original GitHub sources:

| Original source | Pin / verification |
| --- | --- |
| HanlinAppAgentSessionOwner | blob `d4a8d798cc63d2a83460e5523170be2bd90c5f2e`; SHA-256 `e200f0a104425ea7c88a520c3632ae66589bc8553b30ca1c156518cdc18df914` |
| NativeTool | blob `a8c0ccc27c1c47ad54fb5571b785fb349283af48`; SHA-256 `54b6e625df61e8b137669dc6d585a446faca03b4d3f3da64eb51e2a7997f9847` |
| HanlinApplicationConfiguration | Hanlin commit `847d3a512a1e797a6a47976279e258dfcfd2046b`, path `AI_HLY/Downstream/SDK/HanlinApplicationConfiguration.swift`, blob `08f9bceab82beb68e489eee4382f399c54727b0d`, SHA-256 `29bcc1a6042d6a1e03d6b70dbb7a82f1758528d78af6d4f07b447c82c96a7d5b` |

The actual app owner binds the original displayed source, calls `hostServices(identity, originalServices)`, rechecks source/generation, and retains the original store. Configuration supplies app/account/workspace/space namespace; NativeTool's originalHostInvocation is ephemeral correlation, not authority. This verifies the existing connection route without manufacturing business document ownership. The original shared writer remains closed until its real target/consent/qualification are supplied.

## Reporting and operation closure

PR137 handoffs cover each integrated wave; relevant Asana A/C/D/F/G and the shared COMM mailbox contain the actual source/test receipts, including readbacks. Original personal BIND is1221488391620123. Root handles email and overall release coordination.

All owned builds and browser fixtures are finite; no artificial waiter, scheduler, polling agent or promise of work after the active conversation was added. Runtime artifacts remain in the isolated worktree. Final branch, task/message and owned-process readback is performed at handoff; only actually accepted gates are labelled passed.
