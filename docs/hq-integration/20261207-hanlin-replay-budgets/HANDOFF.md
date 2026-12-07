# Hanlin original replay and host text budgets

## Ready for integration

Product commit: `3f7d2aa69ca1dc35b32bf8de374ed1198f62e43e`.
Base: `41f268d7688b0691f71d275aae17c1725aeb901b` (the separate original structured-answer acceptance).
Branch: `otz/hanlin-replay-budgets-9227dcfc`.
SDK remains `50b69740252c519d46a46ec0e766b17cf25c8064`.
The product commit changes only `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift`.
Product file SHA-256: `c9cdc5a33ffe823b79e4b04fff0776e5fe79bb933b1cbc9f498525ce9a1a226c`.

Owner: real chat subagent `/root/core_search`, reporter `agent-b29c2b753ef0482c98d6d982a51a0b32`, run `chat-5a0d81d1cb9b451da1f37a328f99dfcb`, parent conversation `conv-9227dcfc3ed74da0baa2c7a3511287d1`.
Isolated Mac1 checkout: `/Users/m1/builds/otz-hanlin-replay-budgets-9227dcfc/source`.
Root retains integration and original SDK/release ownership.

## Concrete failures repaired

1. A valid saved history with 33 complete answers of 128 short text frames each contains 4,224 frames. The previous 64-run-only replay attempted all of them in a single original consumer and threw its resource-limit error at frame 4,097. The control saves this fixture through the actual original app store, confirms it fits the existing envelope limit, reproduces the original failure, then executes the repaired restore. Exactly the latest 32 complete answers render, all 33 run addresses remain, every saved row and original metadata remain, and the saved file is byte-identical before and after rendering.
2. The original native complete decoder and SDK text presentation accepted a 300,000-byte answer that the existing host history cannot retain. Previously the SDK could persist its canonical parts before the host rejected projection text, and reopening failed too. The host's complete-batch callback now runs the original SDK validator first and the existing host text capacity check second, before the original decoder returns any canonical parts to the engine. Existing overcapacity canonical answers remain preserved and visibly unavailable during bounded history replay.

The replay plan calls the original history/record/identity validation first and obtains entries through the original deduplicating `structuredEntries` API. It admits a contiguous newest suffix of complete available answers. It stops at the first capacity boundary; it never renders part of an answer, skips an overcapacity answer to choose an older one, or silently changes persisted metadata. Metadata explicitly absent from the canonical record consumes no renderer budget. All saved text and addresses remain available to the existing text/unavailable UI.

The plan references all six original `HanlinA2UIContentLimits`: 64 runs, 64 messages, 128 parts per message, 4,096 frames, 8,388,608 aggregate wire bytes and 1,048,576 text bytes per message. It obtains the smaller host text bound through the unchanged `OtzariaHanlinHistory.recoveredStructuredText(saved:canonical:)`; no alternate numeric host limit is added. The temporary concatenation is only byte accounting. Displayed text and exact prefix recovery still come from the original projection.

## Original producer order and cumulative text

The original `HanlinAISDKAgentEngine` accumulates structured-response text deltas rather than emitting them as text/structured parts. Its complete finish branch calls `HanlinNativeStructuredResponse.decodeComplete` once, after tool/approval continuation branches. The native decoder invokes the complete validator before returning its complete part array. Only then does the engine emit canonical parts; `HanlinAgentSession` persists each canonical part before delivering it to the host. Thus the new cumulative host guard protects canonical persistence for this original native producer path. No provider loop, SDK writer or transport is replaced.

The original projection concatenates markdown strings verbatim with `text += markdown`; it inserts no separators and performs no markup-to-plain-text conversion. Counting the UTF-8 bytes of all distinct admitted text deltas is therefore exactly the projection text budget, even if part-group ordering differs. The original sequence owner handles duplicate canonical frames and conflicting sequence identities. Tests include multiple segments, exact multibyte UTF-8 boundaries, deduplication and foreign message refusal.

Original source bodies, git blobs and SHA-256 bindings are in the tests' `OriginalReplaySourceBindings.json`, the base's `ORIGINAL-CONTRACTS.tgz` and `ORIGINAL-LIFETIME-CONTRACTS.json`, and `LIVE-BUDGET-ROUTE-SOURCES.json`. The actual package projection is under `Packages/HanlinPresentationSDK/Sources/HanlinA2UI/A2UI`; the similarly named app-side file only aliases that original package.

## Live lifetime behavior is intentionally bounded

This change does not reset or replace a live consumer. The earlier structured-answer product already handles aggregate frame/wire exhaustion before the 64-run limit:

- The original consumer throws. The host's structured-part receive catch latches `structuredAdmission.originalConsumerFailed()` and propagates the original error.
- The request catch removes transient completion/control availability and discards surfaces. It retains saved message text, structured run addresses and the original canonical transcript, then checkpoints the host history.
- `canBeginTurn` refuses further turns in that presentation. Once the request settles, the existing UI displays “Close and reopen this conversation to continue sending messages.”
- If the original producer is still active when observation terminates, the original SDK's cancellation termination path can invalidate and close that presentation. The SDK preserves already persisted output; unproduced parts are not represented as completed output.
- The original owner revokes and drains the actual Session, workers and ordered persistence before admitting a successor. Reopening uses a new authorized presentation and the bounded read-only replay plan. Restored content never regains live action authority.

If the producer had completed before buffered consumption failed, the close/reopen explanation remains in the current sheet. If original invalidation closes the sheet, reopening follows the same owner path. Neither route permits another request in a failed original consumer. This is a source-traced existing lifecycle, not a claim of new live provider or UI test execution.

## Executed validation: 17 unique accepted controls

There was no single all-17 green run.

| Attempt | Actual result | Scope |
| --- | --- | --- |
| native01 | Compiler failure; runtime not run | Fixture lacked original event/completion DTO declarations; original declarations were then supplied. Product unchanged. |
| native02 | 16 passed, 1 failed, exit 1, zero warnings | The only failing fixture tried to construct one text part exceeding the original per-part envelope bound, which failed before its intended cumulative test. |
| native03 | Corrected case only: 1 passed, exit 0, zero warnings | Three legal 524,288-byte parts test the original cumulative per-message bound. The other 16 tests were not rerun. |

`REUSE-PROOF.json` proves 78 of 79 compiled package inputs are identical between native02 and native03. The only changed input is the test file; replacing only the corrected test method makes the complete file byte-identical. All 16 accepted test methods and all helpers remain unchanged. The accepted union is exactly the 17 expected controls. Original failed attempts and fixture corrections are retained without alteration.

The tests execute the whole original public consumer, presentation adapter, text projection and official complete-batch text validator. They execute verbatim native decoder declarations, the full original app conversation store, exact original/repaired restore and projection methods, and the new host plan. Swift 6 strict concurrency and warnings-as-errors were enabled.

Renderer/Surface graph/action and live Session/provider execution are explicit unexecuted ports that trap if reached. No alternate renderer or fake successful authority is used. The aggregate wire test uses a valid typed record only; its larger payload is not claimed to fit the app's smaller saved-file envelope.

The previous 25 structured-answer controls on the unchanged base were not rerun. Full app linkage, SDK Release, simulator/device UI, scrolling, real provider streaming, live exhaustion/reopen interaction, accessibility and distribution remain owned acceptance gates. These 17 component controls do not close those gates.

## Evidence and reproduction

`ACCEPTANCE.json` records exact test names, outcomes, raw log/source bindings and source scope. The `native01`, `native02` and `native03` directories retain immutable result/input/command/process receipts; raw logs are losslessly gzipped to preserve diagnostic bytes. `CAPTURED-PACKAGES.tgz` retains the exact generated source packages for all three attempts, including the original failing fixture. No build cache or shared donor file was deleted.

Current reproducible driver: `Tests/HQ/hanlin-consumer/run-replay-budget-controls.py`. Run only when a concrete code/input change warrants new evidence, through the original host capacity/lease admission. Supply a new output directory and the exact checked-out `--expected-head`. Do not rerun hundreds of thousands of unrelated accepted controls.

Independent reviewer: `/root/reader_study`. The reviewer read the full product diff, verified ten actual original SDK blobs at 50b by SHA-256 and git blob, and separately verified the 16+1 reuse proof. Outcome: SOURCE_REVIEW_CLEAR. Review did not modify source or rerun tests; the actual collaboration review is attributed in this folder. Its durable original is Asana comment 1221236011626887 (2026-12-07 13:47:49 UTC) on [System Integration](https://app.asana.com/0/1219602719070493/1221006210489998). No independent local reviewer receipt exists; its staging was capacity-held.

The remote branch and exact acceptance commit are verified after publication. Root should integrate the base plus this product/evidence leaf through its existing single integration lane. This handoff does not itself authorize a competing SDK or TestFlight release path.

## Verified encrypted archive

The closed evidence packet was uploaded, read back and restored to a new local path using the original archive helper. Both commands exited 0 and their process groups closed. The 44-member, 669,977-byte packet has SHA-256 `901c8b5341dcb4e46a6c27b9373886e8cb332cdd68b9c4f8048f719f5314265e`.

Remote: `dev_archive_crypt:evidence/Maktabah-Otzaria/conv-9227dcfc3ed74da0baa2c7a3511287d1/core-search/hanlin-replay-budgets-3f7d2aa-controls.tar.gz`. Exact receipt: `ARCHIVE-RESULT.json`. The archive contains the original prepared docs before this receipt was available, all captured source packages and raw diagnostics, product source and original SDK contracts. The archive does not contain generated build products or caches; all of those remain local and no deletion occurred.

The original storage manager refused retirement of these young legacy SwiftPM caches under its existing age policy. That policy, the 4 GiB compiler/staging margin, pins and leases were not changed. Root explicitly authorized normal Git preservation of these already produced and verified files; no capacity-rejected compiler, preparer, native test or new transfer was retried for publication.
