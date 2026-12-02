# Prepared original Hanlin source: reserved-owner handoff

## Ownership and exact input

This is a proposed, additive, 164-line body for the **original Composition owner**. The patch has **not** been applied to the reserved source. The request was received through OTZ continuation `1221082216929607`, comment `1221082218056715`, after parent coordination on `1221080522033008`.

Target: `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift`.

The exact original input was read at `850af2de6ad1eac7a4f0471ec8b5e0aca3040b7b`, matching the owner's specified frozen `3a579ebb` source preimage: 359,153 bytes, SHA-256 `5576763938caad132cf6d94152c5ec6e24e56ade1d7c5cf0bb2d1cb390b041e2`. `HANDOFF.json` contains exact patch and proposed output hashes. Apply only after verifying that preimage, or have the sole owner explicitly reconcile an observed successor. Do not blindly apply to a moving original file.

The diff adds the nested identity, preparation and factory immediately before the original `makeHanlinHostSession` entry point. It changes no original issuer, permission check, Core, navigation, consent, store, transport or dismissal implementation. It reuses the already imported `ChavrusaUIRoutingHost.NativeComponentSourceObservation`; there is no new latch implementation, lock, dependency or compile entry.

## Exact caller ABI

```swift
MaktabahNativeRoutingComposition.HanlinSourcePreparation

composition.prepareHanlinSource(
    manager: iOSNavigationManager,
    allowing: HanlinHostSession? = nil
) throws -> HanlinSourcePreparation

preparation.validate(allowing: HanlinHostSession? = nil) throws
preparation.retire() // nonisolated, synchronous; safe from a non-MainActor callback
preparation.hasSameOriginalSource(as: anotherPreparation) -> Bool
```

A preparation grants nothing and issues no SDK identity. `allowing` must equal the whole currently registered original Session. Supplying nil requires no current original Hanlin registration. The underlying native readiness check still rejects a visible foreign chat, another presentation or unavailable original source. After a successful original issuer call, the same preparation can validate with the exact newly issued actual Session; this does not restore a retired preparation.

`hasSameOriginalSource` is an opaque comparison of the **initial** identities. It deliberately does not call `validate`, read live values, reset a latch or confer authority. The external owner can compare a retired anchor against a fresh preparation after foreground recovery, but must independently validate the new preparation and obtain a fresh original Session. Both preparations must come from the same Composition instance, native scene ID, actual manager, native Session instance, native lease, Hanlin scene UUID, original public binding and complete original private `HanlinSourceObservation`.

The private observation remains authoritative and unchanged: backend snapshot (including original generation/RPC/resources), original mapping source and epoch, workspace projection, reader content, actual current-work reader request token/loaded source, selection range and locale. No `sourceRevision` parser, title match, expected-document guess or copied private projector is introduced.

## Monotonic lifetime and callback order

The original `NativeComponentSourceObservation` uses a thread-safe one-way latch and invalidates synchronously in original Observation `willSet`. No `Task` is enqueued to retire source state. The immutable array of original Sendable latches is explicitly `nonisolated`, and `retire()` is explicitly `nonisolated`; it only invokes their existing synchronous `invalidate()` methods. Validation and opaque identity comparison remain MainActor operations. The native source latch is armed over the original mounted/foreground fields, manager mode/tab/book getters and actual Reader content/version/selection getters before calling the backend or workspace ports. The existing native mode publication is registered before reads. The backend callback is called only after the native latch is armed. `BackendCoordinator` uses Combine `@Published`, so Swift Observation alone does not subscribe to its mutations; the body does not pretend that it does. The original generation/resource snapshot is captured and compared through the unchanged private projector. The original mapping event is then observed through the same existing latch type.

The body calls the original private `hanlinSource` before and after obtaining the mapping owner and again through the returned preparation's validation. It checks exact original manager/native/binding/lease/scene associations before and after each private projector call. It checks retained latches around those callbacks, compares the full original result, and invalidates every latch on error or explicit retirement. The existing mapping epoch and Reader request token remain the original non-recycling generation witnesses. The preparation retains native owner identities weakly; it does not extend the original scene or manager lifetime.

The source latch deliberately does not observe the chat presentation ID, the Inspector visibility flag or the replaceable scene projection closure. Their intentional dismissal is the original exclusive handoff being awaited. Tracking the whole readiness/projector call as a broad Observation read would invalidate a valid source merely because its own chat finishes closing. Readiness and the full private projection are still evaluated on every validation, including the no-active-registration interval. This is not permission to skip actual outer-Sheet dismissal, child detachment, original SDK drain or original native worker/receipt completion.

The original backend generation/resource comparison is not a new terminal publication subscription. `Locale.current.identifier` is an original point-in-time comparison; the patch adds no locale publisher. The exact one-way native/mapping/reader behavior, expected own-chat transition, callback reentrancy, and all source facets require the original owner's focused tests. This source proposal does not claim those tests have run. In particular, the proposal does not invent a new original-setter publication for a source facet that the owner's actual model does not publish; such a gap must be repaired in that owner before acceptance rather than inferred from successful value comparison.

## Callers, reviews and unchanged gates

The consumers are the existing original `OtzariaHanlinChatOwner` and `OtzariaHanlinExternalAuthority`, not another chat or client:

| Input | Purpose | Evidence status |
| --- | --- | --- |
| `86c1700a4e3a53f1fce8d718ede06850333fbb20` | Original renderer in the actual Inspector Sheet, parent/presenter/window fence, real outer-dismissal and child-detach join | Independent source review accepted; new app Native acceptance not claimed |
| `baf7d480f92b2d1e16a82e68c98176e011d78426` | Original exclusive external/local factory, fresh original dedicated Sessions, same original adapter/dispatcher | Independent source review accepted with this explicit missing Composition dependency |
| `0467d713c9a618c689b982bc10e3cedce25a0da3` | Same prepared shared registry before original first catalog, original Core worker join | Source correction below required and applied |
| `5244066d4729cb97c74bbe25cd7d730f25dae0bf` | Common continuation identity also binds actual tab, Book backend/work/path and same Zayit instance | Independent bounded source re-review accepted |
| `de97ddd7992963f198794f69232eed420c3f3969` | One actual Hanlin root graph and original app helper membership | Source composition only; all original SDK pins retained |

The original corpus Core/adapter inputs `1b4378d4fb6c4acb34cf63e61d39d2ec0c11de06` and `b31a352cd12eef546c96a9254135c225f9dd466d` supply actual worker completion joins and exact Session retirement. Their native source-control follow-on `d15c49a7e612d13431debaa2f4409ed141153f8d` is a separate owner input. This preparation does not substitute for those joins or native ACKs.

The external activation already captures its single `authorizedUntil` value before reconnect drain, verifies that same value and its expiration before publication, and passes it to the original `HanlinExternalAccess`. Only the explicit original OAuth/Connect callback can renew that value; automatic reconnect cannot. The proposed source preparation neither introduces nor extends a connection deadline. Fixed Connect/lease expiration, cancellation during drain, and rejection of expired activation remain required caller checks. A valid source comparison cannot grant an extension.

The parent's independent first-external UUID trace produced the separate owned caller correction `ab26588310954eda306d43fe8ec86626f5af4e58`, included in the aggregate: exact original ScopedConversationStore conditional creation/readback and remembered actual namespace. That original app JSON correction has source review; native durability and canonical shared SQLite renderer/history acceptance remain open. This preparation itself creates no conversation record.

The retained `Vendor/HanlinSDK` pin `9bcdecfc829d446a773a78b249e894e204b1bcaa` is unchanged and does not satisfy the complete new root graph/facade drain API. The coherent original SDK root and actual validated OAuth deployment are PRO-03/original owner dependencies. Missing deployment stays unavailable. No final merge, signing, archive or release is authorized by this handoff artifact itself.

## Verification performed and required

Performed: exact original SHA-256 verification; source reads of the original private projector, scene lifecycle, mapping producer, public binding, original one-way observation implementation, and actual Reader request token; `git apply --check` against a scratch copy of the exact preimage; parent/source-owner review requests. The only writable destination in the feature repository is this documentation packet.

**Swift compilation: NOT_RUN. Focused Native tests for this new preparation: NOT_RUN. Real device handoff: NOT_RUN.** Earlier package test cohorts, including the parent's independently observed bridge-host tests, are not evidence for this one-file native seam.

The sole owner's focused gate should cover at least:

1. Exact manager/native Session/lease/public-binding replacement rejects, including same scene string.
2. Foreground true→false→true and mapping A→B→A while suspended never revive an existing preparation.
3. Actual Reader selection, version and content reload ABA reject using original setters/tokens.
4. Reentrant source/backend callbacks that retire or replace the original scene fail before publication.
5. A supplied foreign, stale or reconstructed SDK Session is rejected even if its context resembles the current one.
6. Valid own-chat dismissal, actual outer+child ACK and successful original worker drain preserve the same underlying source for the genuine new issuer; a source change during that interval rejects.
7. A retired anchor can compare equal to a fresh same-source preparation without becoming valid itself; a different source never compares equal.
8. Fixed external activation expiry and cancellation cannot be renewed through preparation or reconnect.

Only the original Composition owner applies and validates the reserved successor. Parent coordinates exact aggregate intake; only PRO-03 merges and distributes.

## Final bounded source reviews

The independent Corpus reviewer accepted the exact corrected `fef6cf8e` body for original-owner intake, including nonisolated original-latch retirement and the explicit Combine/locale limits. The parent independently read the exact patch, original-owner ABI and owned original-store correction, requested the isolation correction, and accepted the corrected source for this handoff. Neither review is a Swift compile or Native execution receipt. `HANDOFF.json` retains the exact scopes.
