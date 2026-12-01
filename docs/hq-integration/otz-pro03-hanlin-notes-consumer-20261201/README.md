# Original Hanlin note continuation — downstream consumer

## Delivered behavior

A completed live assistant response now exposes a native **Prepare note draft** action beside each eligible displayed Markdown part. The proposal is exactly that part's original UTF-8 text. OpenUI payloads, empty or oversized prose, incomplete/failed runs and restored histories do not acquire this admission. The control becomes available only after the original SDK producer reports completion and the consumer drains the stream to EOF.

The native user action checkpoints the existing unsent composer text and capability attachments without sending either. It captures the actual reader selection using the original SceneSession producer, revokes/closes the original Hanlin host session, and waits for the matching real sheet `onDismiss`. It then makes one new local `.inApp` `notes.prepareDraft` request through the existing ActionCore entry point. No note or write action is advertised to the SDK/model.

The existing note editor receives an unsaved draft with the real selected text/locator and the chosen assistant prose as `proposedText`. Only the original editor's ordinary user-operated Save can persist an Annotation. There is no new note owner, editor, database, persistence format, permission store or SDK implementation.

## Exact dependency and ownership

Consumer anchor: `60a4abac0ffe27cba45ad45ab139e6869f2afa76`, branch `otz/pro03-hanlin-20261201`.

The separate original producer is the one-file commit `3fe336115a244ce8a3e7ade1510f94a35de6f248`; its published handoff is `9c8448add1c5aedda55ad0f637c4f0a2a4244f40`, with controls intake `6ffb0d8b1c2cf9b906a0f85e415144b94f178d5d`. The consumer does not import the cumulative `cf155`/R6 carrier. The integrator must intake the original product delta separately before an Apple app compile.

Original SceneSession preimage SHA-256: `0adf547c6e082913b1e009761bf506fa19c02b3e341c0792dd093060dab40dba`.

Original producer V4 SHA-256: `fa51b143521b95c9dd8ce31b5ef9c794fe65700d0d0d071e3497ab3618a954ac`.

Original Hanlin SDK remains pinned to `9bcdecfc829d446a773a78b249e894e204b1bcaa`; no SDK, dependency lock, project, producer, editor, receiver, storage or Core source is changed in this tranche.

| Owned product file | New behavior | SHA-256 |
| --- | --- | --- |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift` | Completed-message admission; exact displayed-part proposal; checkpoint and synchronous native continuation | `3c7e639ff21e1ddf3f628bcdfaea1ac10b68d79677b7fc66f26a2b3cd9d78cae` |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift` | Native, explicitly user-triggered part action | `531a38d8c8651b940b1c02710d1e4e0300c3dd3128ac27933aa6db13de433e66` |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift` | One pending continuation; exact dismiss/cancel/retire lifecycle | `0867d373e39e43815e4b0ac8e5f745202500d1d967d204c4e419bca2b281c1fe` |
| `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift` | Original capture transport and callback placement in the existing note invocation/sink | `592481d6c389769ee18728a33d8b7394a1692677ccca270b1223a405f038dcb7` |

The original saved-source Live XCTest and all earlier source-navigation and continuation production code are preserved. Root owns the two localization additions in `LOCALIZATION.json`; this worker does not edit shared catalogs.

## Lifetime and authority boundaries

1. Capture the original tuple once while the exact live chat and original native registration remain current. The producer supplies the locator and exact rendered selection; the user-chosen prose supplies only the proposed note text.
2. Retain the original scene identity, manager identity and all eight fields of `HanlinSourceObservation`, together with the existing five-second native deadline. The continuation consumes its availability before cancellation/state checks and cannot be replayed after any refusal.
3. Close SDK authority during the chat close request. The matching actual dismissal finishes the original SceneSession chat presentation. A foreign/stale dismissal, cancellation or retired owner does not consume the pending note.
4. Recheck the captured full source before and after the original mount await. A fresh local `.inApp` context keeps the original navigation/discovery scopes. Its Core request uses only the remaining original deadline; dismissal cannot refresh it.
5. At the existing `prepareNoteDraft(_:context:invocation:)` sink, retain all original request/context/snapshot/source guards. Invoke the producer's one-shot `handOff` immediately before `retainNoteDraft`, with no intervening await. A pre-Core handoff is insufficient and is not used.
6. Pass the original producer's `validateSelection` as the retained binding's `sourceFence`. It remains active through the original visible-editor acknowledgement and the existing final Core/native completion check. Full pre-editor preparation equality is not reapplied after the authorized unsaved-editor setter; that setter is expected to advance the original editor publication.

Ordinary and reader-tool callers retain nil Hanlin callbacks. The existing original receiver, final acknowledgement checks, note storage and Save/Cancel behavior are unchanged. If the editor became visible before a final source refusal, that is a partial unsaved effect, not a claimed no-effect success.

## Actual new source controls

The focused driver and fixture are under `Tests/HQ/hanlin-host/notes-consumer/`. The driver reuses the exact retained V4 original producer unit (`a33e3d35bbf9f1db2f78f1008aab6810b188b2757a8bad6e1d6d6df638b9d8a4`) and verifies all 19 original production inputs against the current consumer source plus the immutable producer donor. The previous 39 producer assertions are removed from the generated execution unit and are **not rerun**.

Exact consumer declarations execute: capture continuation, private/public prepare entry, synchronous sink, original source-observation type and context/deadline/host lifecycle helpers, ChatOwner validation/queue/dismiss/cancel/retire, and ChatSession part selection/predicate/request methods. Original producer, note binding, editor owner, source observations and workspace setter execute from their verified source bodies.

Core policy/permission admission, route/directory/native visibility, selected observable host inputs and SDK parser/rendered-part shapes are explicit fixture boundaries. These source controls do not qualify the full SDK engine, actual provider, UIKit/SwiftUI presentation or storage. The original complete producer fixture boundaries are also retained and documented in the original handoff.

| Attempt | Actual result | Retained RESULT SHA-256 |
| --- | --- | --- |
| Consumer 01 | Compiler exit 1; zero warnings; zero assertions executed. Four fixture access levels and two fixture native-shape omissions prevented compilation. | `a6e60f0e6278ab39588cd0f8d5bd14a3685fe24591c0d54c05c562526f290466` |
| Consumer 02 | Compiler exit 0, 11.418 seconds, zero warnings; **22/22 new controls passed**. Source inputs unchanged. Finished 2026-12-01 22:07:50 UTC. | `e2b23c0b108cd7eade97f89485416bab091ca093c0ed60d4e3414e530441d4a0` |
| Full downstream syntax | One Linux `swiftc -frontend -parse -swift-version 6` command over the four full changed product files; exit 0, zero warnings/errors, 0.101 seconds. | `d1e5abeb74aaa5a3ca187de251a2bd3e4d6fe0ba639002694326e6307d4e0003` |

Attempt 02 changes only the fixture's four access declarations and the two explicitly recorded native boundary declarations (failable destination-ID initializer and visibility dictionary). No product code or assertion was changed to obtain its pass. All earlier failure output and generated units remain retained.

The 22 controls cover the legitimate original unsaved-editor path, all eight captured observation fields, missing/mismatched/dismissed/replayed chat, real original chat ABA, source changes across the mount and Core awaits, thrown original handoff, post-apply selection revocation, ordinary nil-callback behavior, cancellation before and during admission, original deadline exhaustion, exact owner dismissal, user cancellation and retirement, exact Unicode prose, preserved unsent draft/attachments, incomplete/failed/restored/OpenUI refusal, checkpoint failure and synchronous checkpoint reentry. Seven additional source-bound checks confirm the sink placement, original acknowledgement path, completion admission and no model/save route.

The fixture source in Consumer 02 has SHA-256 `2a248dfdefb8f9860c8b5f05700480847ddc1c81408a9c2f8a32fa46b011ea0f`; its driver has SHA-256 `8c991397c859e90386613a291e926d3c1f6568c6d947a993996a861fe116afac`. The complete new generated unit has SHA-256 `3f059521606fecaa1a203fae4abd6e2ca8a190ac8a195ed9bf7f81f2a597011e`; new tests log `33db0f30dbf793736b5323bcf70c9088df9d86756ce41c1695c010467e24add7`.

## Evidence and next acceptance

Full original inputs, controls, generated Swift, executable, compile/test logs and both attempts remain at:

`/mnt/development/projects/worktrees/Maktabah-otz-pro03-hanlin-20261201/build/artifacts/otz-pro03-hanlin-notes-consumer-20261201/`.

Compact exact raw receipts/logs are included beside this report, with a manifest. The first compiler log is losslessly gzip-encoded because its authentic diagnostic gutter contains trailing spaces; decompressing it restores all 5,154 original bytes and SHA-256 a2eed70267f7a3c34e1ae9befda13fe0c616daae67baf1e57b2518874c74c6ef. The ordinary whitespace gate is unchanged. The replay driver intentionally binds the reviewed `60a` source anchor plus this exact four-file consumer delta, and the separately selected immutable producer. A later integration must compare actual declarations/dependencies before reusing these receipts; no pass is implied for an unrelated combined tree.

Open gates: combined app Apple type checking/build, original actual-provider response followed by the new user action and genuine native editor visibility, real Save/Cancel/storage behavior, accessibility/RTL/device acceptance and the coordinated release gates. The existing native provider test has not been executed by this tranche. No simulator, provider dispatch, signing, archive, upload or TestFlight claim is made.
