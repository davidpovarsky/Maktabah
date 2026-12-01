# Original Hanlin conversation continuations — 2026-12-01

## Change

The existing original OpenUI renderer may now return the fixed user action:

```json
{"type":"continue_conversation","params":{"message":"The exact follow-up question shown to the user"}}
```

The existing chat session handles that action through the **same original HanlinAgentSession** and its public `continueInteraction` API. The new host implementation of `HanlinHostInteractionSource` is a stateless, bounded projection of that one message field. It performs no business mutation, network call, tool execution, persistence, grant issuance, provider selection or model construction.

No SDK source, dependency pin, lockfile, project file, note engine or conversation store changed. The original SDK remains `9bcdecfc829d446a773a78b249e894e204b1bcaa`.

## Admission and lifecycle

Only actual completed original OpenUI parts receive a transient mapping to a host-generated UUID interaction origin. The mapping is created after:

1. Real events from the existing original Session have matched the current session and one run.
2. The original producer has reported completed through onRunCompletion.
3. The consumer has drained the stream to EOF without an error/cancellation.
4. The native owner/current context have been revalidated.
5. Original public `admitInlinePresentation` accepts that exact live run.

Activation rechecks the original current message/part identity, the complete original part, the strict event/action schema, the transient mapping, current owner/context, and original `admitInteraction`. The subsequent `continueInteraction` retains the original SDK's own request replay, context, source preparation and startStream checks.

Historical OpenUI does not regain interaction authority on restore or reconnect. Failure/cancellation revokes new-row controls and the origin that triggered a failed continuation. Owner revocation removes all transient conversation controls before asynchronous SDK invalidation. Native source navigation and saved-catalog restoration retain their previous separate behavior.

## One shared turn path

Composer sends and user-selected continuations now enter one existing stream/checkpoint lifecycle:

- A normal composer send keeps its existing behavior: consume its draft and explicit capability attachments, append one user message, and call original stream.
- A continuation preserves the user's unsent draft text and capability attachments. It attaches none of those unsent choices to the action turn.
- App history records the selected question once. The SDK receives only prior model history for a continuation, because its original continueInteraction appends the projected user message itself.
- Both paths keep the same engine, host, model, original store, maximum eight steps, current-work read scope, capability/approval path, streaming UI and failure handling.

The only production file changed is `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift`. The existing original ChatView/OpenUI callback is reused without another renderer or action engine.

## Verification

GCP Swift 6.4.3, x86_64, strict concurrency, one job:

- **7/7 executable tests passed**, process exit 0, compiler/test warnings 0.
- They execute the actual new stateless interaction source through the original protocol; strict action/schema checks; Hebrew/UTF-8 limits; exact production shared turn preparation; preservation of the unsent draft/capabilities; unchanged composer attachment behavior; and existing busy/revoked-owner/message-limit gates.
- **18 static source checks** separately verify the original public SDK API and downstream wiring: single Session construction/continuation call, original context/replay checks, producer completion plus consumer EOF ordering, original inline admission, live message/part validation, empty unsent attachments, and revocation paths.
- The canonical apply operation parsed the full changed Session targeting iOS successfully, with no syntax diagnostics. The observed receipt is retained; that unchanged syntax check was not rerun.

Raw test log SHA256: `574df43f4d01c8be890d8eb0d073a529906ae9938d20ffc8633ac8cefb44fda1`.

Production Session SHA256: `da27ce01fff32b09f43eb0aab752c86cff3f994cd3a270978e3b543e7b2d0db3`.

Original AgentSession Git blob: `09048fd681e386e0a8dfaed647c54ec83eaf3761`.
Original interaction contract Git blob: `572635d8aaa858c8e72a0cb9c30086c9da957ec8`.

### Exact boundary

The harness compiles full immutable original platform/host contracts and exact original chat message data declarations. The downstream stateless source, turn availability property and pre-checkpoint preparation body are extracted verbatim from production into an explicit test state holder. The two original model message declarations are data-only excerpts in a clearly named test module, not substitute SDK implementations.

The original Session API snippets and ordering checks are **static evidence only**. These results do not claim execution of HanlinAgentSession, its model/provider engine, a full app typecheck, SwiftUI/native UI, production data, or a physical device. The harness does not introduce a replacement Session or provider. One test execution produced the retained result; there was no collector repair rerun or repeat of the unchanged reader75/source10/saved-source11 suites.

Read-only SDK Git access emitted nonfatal optional info/grafts permission warnings. Original object reads succeeded and their content hashes are recorded. No permissions or shared checkout configuration were altered.

## Original graph availability

The bounded read-only inventory found no materialized AgentSDK .build, Hanlin root .build, UD root .build, or swift-ai-sdk mirror at the known GCP paths. The original PortableProof/run.ps1 explicitly excludes AgentSession/provider execution and references an older numeric-boundary SDK checkout; it cannot be used to claim this full integration passed. No duplicate graph was installed or fabricated.

The actual original Session/native/provider gate remains with root's coordinated Apple candidate. See `LIVE-ACCEPTANCE.md`.

## Notes and A2UI remain separate

This action is conversational input only. notes.prepareDraft, tool/write actions, navigation actions and extra authority fields are rejected by this projection. The existing explicit native note editor continuation needs a separately reserved source/selection capture and post-dismissal owner path. No note or persistence implementation was added.

The original upstream A2UI facade/codec handoff is also separate. This commit stays on original 9bc until root receives and admits a coherent versioned source graph.
