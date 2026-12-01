# OTZ-PRO-03 — receipt-bound Hanlin source controls

## Candidate and scope

Parent: `4fc0085b1b70e30f192f1e96013cdc83d019630b`, branch `otz/pro03-hanlin-20261201`.
Original Hanlin SDK remains pinned to `9bcdecfc829d446a773a78b249e894e204b1bcaa`.
Canonical implementation and all execution occurred in the assigned Google worktree. No SDK, package lock, project, editor, shared localization, main/dev branch, or release write is included.

Five existing files are changed. The composition change is restricted to `hanlinSourceDestination`; its existing owner closure/signature stays unchanged. The other changes are the host adapter, ChatSession, ChatView, and focused host tests.

## Resulting behavior

A successful original `reader.getSection` receipt now produces an Open source control, alongside the existing original resolver result. The source locator comes only from the original `sectionLocator` or `locator` field. The decoder verifies current session/context, exact original provider/tool, receipt/request identity, ActionCore API/action/status, no-effect state, backend, backend generation and output bounds. A reader result also requires the still-current explicit reader context for exactly its one work. A search-only or withdrawn reader context is insufficient. TOC, navigation-structure, navigation-item, edition and arbitrary prose results do not synthesize destinations.

The original AgentSession persists its result identity and metadata receipt before the downstream host receives them. The app retains a transient mapping only after the matching streamed tool result is observed. It waits for both the original successful producer completion and consumer EOF, then calls the SDK's public `admitHostResultInteraction`. Failed, cancelled, restored-history and foreign-message results cannot activate controls. Existing persisted source labels/destinations remain unchanged; they never reconstruct execution authority.

A click rechecks the original native session/source owner, requires the original SDK's admitted interaction, then reprojects the same original receipt through `hanlinSourceDestination`. The existing owner queues `host.open` and performs the original Core/navigation transition after actual sheet dismissal. The callback returns queued only. It does not manufacture a native presented receipt.

The original OpenUI renderer is retained. A raw original ActionExpression can request `{type: "open_source", params: {resultID: "<actual Core requestId>"}}`. The host accepts only that exact live source in the current message. The original `open_url` action is accepted only when its string exactly matches a source already bound to that same live message; the receipt still supplies the actual destination. Arbitrary tool, note, write and conversational-continuation actions remain denied in this tranche.

The previous global routing of arbitrary `maktabah:` URLs from model prose is removed. A native URL in a transcript row can invoke only an already admitted source of that same row. Public HTTP(S) handling remains the original external-link behavior.

## Original SDK source witnesses

All files below were read at the unchanged full SDK pin.

| Original source | Git blob | Use |
| --- | --- | --- |
| `Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentSession.swift` | `09048fd681e386e0a8dfaed647c54ec83eaf3761` | Original durable host-result admission, interaction admission and revocation |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/OpenUIBlock.swift` | `29b34df7b182c65b288131bf00794964c2ca5994` | Actual original message/part-bound callback |
| `Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit/OpenUIInlineParts.swift` | `18edd56c16ce9ff95fa9174b0ddec3a7f6bb2ab4` | Actual original complete-part framing |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/Resources/OpenUI/bridge.js` | `3a5db27834ef98894ad2d06c80cf7bd3402cb5ad` | Both original React and SwiftUI no-steps ActionExpression paths emit type/params plus original message/form fields |
| `Packages/HanlinPresentationSDK/Sources/HanlinRichUI/NativeOpenUINode.swift` | `91970b7ad5cef07f6cc87ba63f754e92809ca645` | Original native control invokes the same original runtime |

These are source/API witnesses, not renderer runtime or native acceptance receipts. No renderer, parser, store, permission broker or SDK adapter was copied downstream.

## Executed verification

The unchanged original host harness materialized 75 immutable/source inputs: original SDK Contracts and the complete original HostDispatcher, actual ActionCore, actual adapter, and focused tests. Backend/source/native-authority fixtures are explicit boundary doubles.

Ten new `testSourceReceipt*` tests passed. The final record independently captures process exit 0, all ten complete per-test passed lines, the XCTest 10/0 summary, input hashes and log hash. Compiler warnings in the completed compile were zero. Controls cover the original reader and metadata resolver paths; unsupported work-only results; foreign provider/session/source generation/work; altered API/request/action/backend/generation/status/effects/error; withdrawn consent/search-only authority; uncertain or failed outcomes; malformed, multiple and oversized payloads.

Attempt 1 reached the existing harness's 240-second compilation limit without executing a test. Attempt 2 resumed the unchanged generated package/cache, finished compilation and logged ten passing tests, but its collector's overescaped regex incorrectly reported zero passed tests. That raw report is retained. The final check used `swift test --skip-build` on the same package/binary, recorded the real exit separately and matched complete test lines plus the XCTest summary. It took about two seconds and did not rebuild. All three raw logs/reports are preserved.

A syntax-only parse of the changed ChatSession and ChatView with `swiftc -frontend -parse -target arm64-apple-ios27.0` exited 0. This is not Apple typecheck or runtime acceptance.

The prior 75/75 consent/Core suite remains in the parent commit's evidence folder. The existing test bodies and relevant executor/discovery implementation were unchanged by this additive receipt decoder, so that suite was not rerun.

## Remaining gates and original dependencies

Root must run the coordinated native Apple compilation, actual source button/OpenUI activation, cancellation/revocation/history/RTL/window checks and real-provider Live acceptance on the integrated candidate. This worker did not run a Mac suite, simulator, physical device, provider, signing or upload operation.

Canonical structured A2UI remains an upstream public-facade dependency. At 9bc, the original full `HanlinA2UIAgentPresentationAdapter` and complete-batch validator are internal under `HANLIN_A2UI_POC` in the original app downstream tree. The public renderer/store exist, but copying the original adapter into Maktabah would duplicate SDK infrastructure. Root is coordinating an original public facade. The existing explicit unsupported structured/file behavior is not relabeled as accepted.

General conversational follow-ups and `notes.prepareDraft` still require their original public interaction/native continuation owners and explicit user input. This tranche does not introduce a draft engine or broad write authority.
