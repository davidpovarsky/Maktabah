# Original Hanlin note draft selection handoff

## Delivered change

Product commit: `3fe336115a244ce8a3e7ade1510f94a35de6f248`.
Original dependency base: `cf1557d2e4a6a5509a0b5ad17c324709058ea6b2`.
Test donor: `56be935a385706b4d30db9504e05b4ca6a52734a`; exact intake: `6ffb0d8b1c2cf9b906a0f85e415144b94f178d5d`.

The product delta changes only `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift`. Its preimage SHA-256 is `0adf547c6e082913b1e009761bf506fa19c02b3e341c0792dd093060dab40dba`; delivered V4 is `fa51b143521b95c9dd8ce31b5ef9c794fe65700d0d0d071e3497ab3618a954ac`.

The existing scene now exposes:

```swift
func captureHanlinNoteDraftSelection(sessionID: UUID) throws -> (
    request: ActionNoteDraftRequest,
    handOff: @MainActor () throws -> Void,
    validateSelection: @MainActor () throws -> Void
)
```

The request contains the original renderer's actual locator, validated exact selection, and no proposed text. The private note editor owner does not escape. The method retains the existing source-selection fence, original root/window/workspace/search/annotation preparation history, original editor identity and revision, and a monotonic original chat-begin revision. A rejected, reentrant or cancelled handoff is retired permanently.

The existing history helper now registers passive publications from the ORIGINAL window and workspace owners before callback-bearing reads. It preserves all former full predicates, observes sidebar presentation readiness, and ends after the last presentation callback with passive latches and stored identity/revision/event checks. Original weak window ownership remains weak. This closes six demonstrated history regressions.

## Consumer placement is part of the contract

OTZ-PRO-03 owns ChatSession, ChatOwner and composition.

1. Capture once from the actual original scene and chat session before dismissal and asynchronous action admission.
2. Retain the returned request and callbacks in the existing single-use Hanlin continuation. Keep the consumer's original source, request/context/snapshot, cancellation and deadline checks.
3. Call `handOff()` in the ORIGINAL synchronous `prepareNoteDraft(_:context:invocation:)` sink, immediately before `retainNoteDraft`, with no intervening await. A call only before `core.execute` leaves an admission gap.
4. Carry `validateSelection` through the original binding and final visible-editor acknowledgement. The legitimate original unsaved-editor setter is allowed to advance its editor publication; preparation equality is not reapplied after that authorized setter.

There is no automatic Save, grant to a model-selected source, new storage/editor, existing-note CAS operation or rich-body conversion.

## Actual evidence

| Run | Result | Meaning |
| --- | --- | --- |
| V1 | 23/24 | Original chat A→nil→B→nil regression retained |
| V2 | 24/24 | Same original controls pass after monotonic chat-begin publication |
| V3 | 33/39 | Six real original history/callback regressions retained |
| V4 | 39/39 | Same assertions pass; mutations still fire and reject |
| Whole file frontend parse | Exit 0, zero warnings | Syntax only, not Apple type checking |

All four original-source fixture compilations exited 0 with zero warnings. The actual original finish → handoff → retain → original editor owner → original workspace setter positive path remains accepted. Raw result receipts are copied byte-for-byte in this directory. Full inputs, generated units, executables and logs remain under the exact evidence paths in `Tests/HQ/hanlin-note-producer-20261201/REPORT.md`.

`SOURCE-REUSE.json` compares the 19 production input blobs and the two test/control blobs in the integrated Git tree against the actual V4 receipt. No unchanged test suite was rerun. The independent review is separate from the test owner's execution and pins the actual original window/workspace/mapping implementations.

## Integration and open gates

Consume the exact product/test/docs deltas. Do not merge the cumulative R6 dependency base wholesale into an earlier release stage. The original SceneSession preimage was independently verified identical on OTZ-PRO-03's published 6c3 source; its frozen 259/2ded product tree preserves that file. Recheck the receiver's actual current preimage and shared dependencies at intake.

The old source-admission manifests bound to cf155 are not acceptance of this new combined tree. The integrator must bind its actual combined source and use the unchanged original verifier and native acceptance route. The active Mac Action build remains on frozen cf155 and was not changed.

This evidence is portable source behavior plus a Linux frontend parse. UIKit, Binding, scene/reader inputs, workspace mapping, visibility and annotation factory boundaries remain explicit test doubles. Apple imports, app/extension presentation, real Hanlin provider, physical hosts, persistence, signing and TestFlight remain open.

Existing saved-note background editing and compact rich editing remain the separate Unified Documents original-contract dependency. OTZ-PRO-03 is intermediate integrator; Unified Documents PRO-03 remains sole final three-app publisher.
