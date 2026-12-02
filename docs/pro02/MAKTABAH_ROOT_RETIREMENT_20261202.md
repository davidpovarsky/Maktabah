# Original routing-root retirement

## Scope and source

This isolated successor starts at public Maktabah `bbe843cb024a63a52e17bc23b2107bd9c373bcf3`, tree `769e25749a417f1939ed03a952382dd316982bfa`. It addresses the independently reported routing-root replacement gap in Asana story `1221083313757970`. No authority leak was observed or claimed.

The original root called `ChatOwner.retire()` and released that owner before its original bridge/external drains completed. Instance-local checked configuration replacement could therefore be bypassed by creating a new root owner.

| Path | Ownership and bounded change |
| --- | --- |
| `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingHost.swift` | Downstream original native integration seam, introduced in fork commit `d337c60896c6ef24af277697e6012ae1595c0335`. Retains the replacement boundary for the exact original observed UIKit window; performs original mount/ChatOwner construction only after checked retirement. No editor or workspace is recreated. |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatOwner.swift` | Downstream original chat owner, introduced in fork commit `e75f88b9b03e3ec3835f618e2f43539f6f0b3f67`. Returns one retained throwing retirement task, while preserving immediate original revocation. The existing `configureExternalDeployment` body is byte-for-byte unchanged. |
| `Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeRoutingRootRetirement.swift` | New downstream lifecycle bookkeeping in the existing original package. Holds original completion tasks and weak exact-window keys; no SDK, dispatcher, permission, store or engine implementation. |
| `Source/ChavrusaText/UIRoutingHost/Tests/ChavrusaUIRoutingHostTests/NativeRoutingRootRetirementTests.swift` | Three new focused tests of that same production owner. Completion carriers are fixtures, not chat/engine substitutes or device proof. |

The actual maintained upstream HEAD observed through `git ls-remote` is `4203de5fd77beb119e5826e039be1a61325f7be0`; its merge base with this source is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. This is a downstream feature correction, not an upstream sync.

## Replacement contract

The exact `UIWindow` supplied by the existing `ReaderSceneIdentityReader` is the weak identity key. Another structural SwiftUI root in that same window retrieves the same predecessor barrier. Another window has an independent owner and is not blocked. The root retains the original `MaktabahNativeWindowObservation` before suspension and validates it after retirement and after original native callbacks. The current foreground witness is read after suspension; captured active state cannot reactivate a background window.

Replacement synchronously revokes the previous mounted owner. Its single throwing task joins the original P3 scene retirement, original external authority retirement, local SDK Session drain, retained presentation completion, original navigation and local handoff tasks. All started drains are joined even if an earlier one failed. A failed predecessor remains blocking through subsequent root replacements. Canceling a mount waiter does not cancel or erase the original predecessor.

Original native mounting, workspace forwarding, public binding and the original ChatOwner still supply all behavior. Generation checks deny stale factory completions and old disappearance callbacks. Construction is synchronous after the barrier; a candidate made stale by a synchronous callback is immediately retired and its task retained. The reserved Composition, original ChatSession, editor identity, host/dispatcher/store and SDK graph are unchanged.

## New focused source closure

Use the existing `Source/ChavrusaText/UIRoutingHost/Package.swift` and its unchanged original `../../Otzaria/UIRouting` and `../../Otzaria/Actions` dependencies. The new production/test files are automatically discovered by their existing targets. No extra app PBX membership or package is needed.

Filter: `NativeRoutingRootRetirementTests`.

- `testHeldOriginalDrainBlocksReplacementButNotAnotherWindow`
- `testFailedOriginalDrainStaysBlockingAcrossRepeatedRootReplacement`
- `testStaleCompletionAndDisappearanceCannotPublishOrRetireSuccessor`

The tests cover the actual production lifecycle primitive and weak window identity lookup, using controlled retained task completion. They do not instantiate a signed application, actual UIKit scene, model, corpus or external gateway.

## Validation and retained gates

Source diff/whitespace and exact preimage checks only. **Compilation and all three tests are NOT_RUN by this source owner.** The parent owns the single native gate; no earlier 89 methods or three publication controls are attributed to this new source.

`Vendor/HanlinSDK` remains `9bcdecfc829d446a773a78b249e894e204b1bcaa`; the separately required coherent PRO-03 SDK root is still pending. The original Composition file remains exactly 334,397 bytes, SHA256 `592481d6c389769ee18728a33d8b7394a1692677ccca270b1223a405f038dcb7`. The original owner must reconcile the existing source-preparation proposal against that current body. No old-preimage patch is applied here. Full original root/Sheet/scene behavior still needs its admitted app/native validation. Final integration and release remain PRO-03-owned.
