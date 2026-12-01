# Original Hanlin Live continuation selector — source tranche

## Candidate and scope

Base: `a82d5ca366bf7f1c2b52ce0aaa44561ce894f3a5`.
Original Hanlin source pin remains `9bcdecfc829d446a773a78b249e894e204b1bcaa`.

This tranche adds one method to the existing original UI test class:

```
HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities
```

The original `testOriginalLiveProviderUsesCanonicalCoreAndRevokesReadConsent` and every existing helper remain byte-identical. The existing method SHA256 is `e893580e9b9801bdca0a7dffbad0d9eb6b4714a55cc7d023edbcb4a1979795b2`.

No product source, original SDK, dependency pin, project file, current Live runner, or release selection is changed. This selector belongs to a later source/image candidate, not the current frozen Debug candidate.

## Real application path

1. Launch the original real-UI Otzaria Reader on the one declared 11-inch iPad simulator. Independently supplied fixture work, title, and current line must match the original Reader.
2. Let the original one-use private input populate the real connection form. Verify only the public endpoint/model and that the input was consumed. The test never reads or types credentials.
3. Connect with current-book reading permission OFF. Both requested tools are original catalog metadata lookups; no book content grant is needed.
4. Send one native composer prompt to the actual provider. It must call `otzaria_catalog_resolve_reference` exactly once and return the requested nonce-bearing original SwiftUI OpenUI block.
5. Require the actual `hanlin-openui-swiftui-0` container and its native Button, normal first-stream completion, original saved transcript, and real SDK/Core receipt.
6. Type an unsent nonce-bearing draft. Through the real capability menu and original picker, attach one actual enabled Skill. No capability fixture or synthetic catalog is installed; a missing original Skill fails the prerequisite.
7. Retain the original saved draft and exact capability UUID, reference, source ID, configuration, and revision. Activate the original OpenUI follow-up button exactly once.
8. The original action must start one real second SDK turn, call the same catalog tool exactly once, and return the exact completion nonce. The test never presses Send again, retries a response, reopens the chat, or injects a model reply.
9. Validate four app messages, the exact follow-up user message once, two distinct completed original SDK run IDs, and identical actual host session/context in the two receipt identities. Retain the first SDK transcript prefix and model metadata unchanged.
10. Verify the unsent draft and exact capability snapshot remain in the composer/store and are absent from sent-message attachments. Require two successful original producer completions and two completed consumer streams from the existing finite diagnostic journal.

A normal tool-bearing SDK turn may contain more than one provider transport exchange. This selector claims exactly two original SDK turns and one follow-up activation, not exactly two HTTP requests.

## Original APIs and accessibility

The test uses the source-owned IDs already present in the app and original SDK:

- App: reader launch, connection fields, composer, Send/Stop, capability menu, capability picker, transcript and Close.
- Original OpenUI: `hanlin-openui-swiftui-<streamOrder>`; the SwiftUI Button is identified by its unique provider-returned nonce label within that container.
- Original capability picker: `hanlin-capability-attach-<reference.id>`.
- Original chips: `hanlin-capability-edit-<attachment UUID>-<reference.id>` and `hanlin-capability-remove-<attachment UUID>`.
- Original reference ID uses length-prefixed kind/source/capability components. The selected UI identifier is joined back to the actual saved reference, rather than inferred from a display title.

The OpenUI program uses the original positional grammar and the existing raw action branch:

```
{type: "continue_conversation", params: {message: "..."}}
```

This is the bounded action advertised by the downstream host at a82. At original 9bc, `@ToAssistant` puts its message in `humanFriendlyMessage` with different parameters. This selector does not claim support for that separate action shape.

## Verification performed here

- GCP Swift 6.4.3 syntax-only parse of the complete changed XCTest file: exit 0, stdout/stderr empty.
- Exact prior file-prefix and old Live method preservation.
- Scoped diff and unchanged product/runner inputs.
- No existing portable suite repeated.

No Apple XCTest typecheck, original app launch, simulator execution, actual provider request, native screenshot, physical-device test, or release qualification was performed in this authoring tranche. `result.json` and the empty raw syntax logs record that boundary explicitly.

## Observable proof and limits

The test's same-session proof comes from two actual `hostResultIdentity.call.session` values in the original SDK metadata, joined to the actual provider call IDs and canonical Core request/result IDs. It also checks the original producer journal's matching-session/success flags and one original connection construction.

The unsent assertions inspect the actual native composer and original app/SDK store. The existing Live route does not expose an independently captured provider request body. Accordingly the witness includes `providerWireBodyInspected: false`; it must not be reported as a network-level absence proof. A later requirement for wire-level proof needs an original producer-owned transport receipt, not a fabricated interceptor in this test.

This one selector targets original SwiftUI OpenUI on the declared iPad. React/Web OpenUI, iPhone, physical devices, RTL, accessibility audits, cancellation/replay scenarios, notes continuation, and structured A2UI are separate gates. Missing real provider output, unavailable genuine skills, stale source, incomplete streams, changed saved data, or absent original diagnostic evidence fail this selector without a skip or synthetic fallback.

## Runtime evidence, only after an admitted execution

The method emits three actual app screenshot attachments, at first completed OpenUI, pending draft/Skill, and second completed turn. It writes one non-overwriting mode-0600 JSON witness:

```
Documents/otzaria-hanlin-live-continuation-<nonce>.json
```

The witness is written only after all native/store/SDK assertions complete. It has no provider credential or full private input. The current fixed runner does not admit or collect it; see `RUN-ADMISSION.md`.
