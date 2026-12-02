# Independent review: original Hanlin source preparation

## Decision and exact scope

**ACCEPTED_SOURCE_FOR_OWNED_FUTURE_INTAKE. No blocking source finding was identified in the exact 164-line proposal.** This is an independent read-only source review by OTZ-PRO-03-Release. The writer remains the original Hanlin integration agent. No product edit, apply-check, control/test execution, compiler, native action, SDK fetch/pin change, publication, source preparation or nonce was performed by this reviewer.

The actual frozen candidate was read from:

`/mnt/development/projects/worktrees/Maktabah-otz-pro03-hanlin-menu-next-20261202/build/artifacts/hanlin-source-preparation-20261202/candidate-01-original/MaktabahNativeRoutingComposition.swift`

It is **368,419 bytes**, SHA256 `c5a21167d0193e8e992e3a34575621bb50956ced0aa413d57f7ce80d826f1dae`. The future base remains `17bc3945a4e74194f33818d680d1b2f485684fbc`. Current execution carrier `2dc567bf57e4824f8b63e6cccf942330c1719548` was not advanced or modified.

## Exact source and custody

The original owner story is **1221082611809992**, posted **2026-12-02T05:53:14.769Z** in task1221082216929607. It was recovered from Mini's retained API task snapshot, SHA256 `cc2fe1e456eff9a54ac7360ea60ffe25a50ee6a1056b7f2165d693405399d8be`; the exact story is retained in this packet.

Published original packet commit: `f41fa3da162d2d315f4935678980937bc6675c75`; corresponding original Google commit: `3ae5808c5c35d17ba279dce76f9dc8dcff7ae74e`. The reviewer read the three committed packet files through the existing Git object store, with lazy fetching disabled. No branch or checkout was changed.

| Bound artifact | Bytes | SHA256 |
|---|---:|---|
| Exact accepted Composition preimage | 359153 | `5576763938caad132cf6d94152c5ec6e24e56ade1d7c5cf0bb2d1cb390b041e2` |
| `HANLIN_SOURCE_PREPARATION.patch` | 10086 | `7a7ede1ada181764f2d4f868dc09a1e997b49e8f4ef98a8aebdff29ed387085e` |
| Actual frozen Composition postimage | 368419 | `c5a21167d0193e8e992e3a34575621bb50956ced0aa413d57f7ce80d826f1dae` |
| Frozen `SOURCE.json` | 1178 | `af9fc9a27fde083c2675c900a89464c805e3c17791b76f0cdc73df1e6775bbae` |
| Frozen `SOURCE.diff` | 10388 | `4106aa6b15e2a9ec7ed9d960a88c823484b13c7d87158295f117d1098b36895e` |
| Original `HANDOFF.json` | 2132 | `478b3427ab87c724c383c3803a6a6f734e1144d58264ea2f4f2494bda006cfee` |
| Original `README.md` | 11981 | `3f8b369b4d6e7e2b52c8fd2ddb80df4995d557e796daba8dee052bed0578c91d` |

Independent byte comparison proved that the candidate consists of the original prefix, exactly **9,266 bytes /164 added lines**, and the original suffix. Both existing regions are byte-identical to the preimage; **zero original lines were removed**. The insertion is at byte offset39,000. Added-body SHA256 is `377e14b76458408040c5f37a17bda5cf9b998bae688596c1ab4b3974abdf451d`. This was a read-only identity comparison, not an application test or compilation.

The original packet's two source-review records were read in full: PRO-02 Corpus for corrected inputfef6cf8e, and PRO-02 root for exact patch7a7ede1a. They report source acceptance only. No raw native execution receipt was supplied by those records, and none is inferred.

## 1. Opaque preparation and unchanged authority

The new nested `HanlinSourcePreparation` has a fileprivate initializer and immutable identity. It retains source observations and a validation closure; it has no SDK constructor, permission store, Core grant, consent issuer, conversation write, OAuth callback or navigation effect. The patch does not change the original `makeHanlinHostSession`, `issueHanlinHostSession`, `HanlinReadConsent`, `hanlinSource`, `hanlinRegistration`, close/invalidation functions or their callers.

The identity contains the actual Composition instance, native scene ID, manager identity, native Session object identity, original native lease, Hanlin scene UUID, actual public-binding object identity and the complete original private observation. It is not reconstructed from a title, route, document string or parsed `sourceRevision`.

`hasSameOriginalSource(as:)` performs only immutable identity equality. It does not read current state, validate either operand, reset a latch or renew anything. A retired anchor may compare equal to a newly prepared same source, while the old preparation remains permanently retired. The current caller must still validate the new preparation and obtain/use the original actual Session and all original grants. This distinction is explicit in the source and handoff.

## 2. Full private projection and actual registration

The original fileprivate `HanlinSourceObservation` is unchanged and remains Equatable over all eight fields: backend snapshot, mapping-source object identity, mapping epoch, complete workspace projection, reader content, complete current-work read source, selected range and locale.

`readCurrent` calls the same private `hanlinSource` implementation. It checks the actual registration before and after that callback: exactly one matching manager registration, same scene entry, manager object, native Session object, native lease, Hanlin scene UUID and public binding. It compares `current.hanlin?.session` with the entire supplied `HanlinHostSession` value. This preserves the original Session's value-identity model; it does not claim a new reference identity or additional unforgeable token.

`allowing:nil` requires no current Hanlin registration. A supplied Session must equal the currently registered original value. After the original issuer genuinely creates a new Session, the same still-current preparation can validate with that actual new Session. Its source identity intentionally represents the native source across that handoff, rather than including the old SDK Session ID.

The original readiness path still checks mounted/foreground state, actual study-chat context readiness, authoritative workspace source, ownership by the current public binding, live-native-setter mapping coverage, mapping owner/scene, available event/epoch and backend/projection agreement. The patch adds repeated checks around original callbacks; it does not bypass those predicates.

## 3. Monotonic retirement and callbacks outside locks

The preparation stores the immutable array of existing Sendable `NativeComponentSourceObservation` objects in an explicitly nonisolated property. Its explicitly nonisolated `retire()` only calls each original `invalidate()` synchronously; deinit calls the same operation. No task or actor hop delays invalidation.

The original observation implementation was read at exact17bc: 3,125B, SHA256 `24ff00ddfc80351456bda7270ecb7a5bb48e2029fa9991721e3aa1d8d3a35e3f`. It contains `Mutex(false)`; invalidation only writes true, validation only reads that Boolean. There is no reset/rearm path. Original publication registration happens before getters, and the Observation onChange closure synchronously invalidates at willSet.

The new preparation does not call `claimIfCurrent` or run a getter/callback while holding an observation mutex. `validate()` checks latches, releases their locks, invokes `readCurrent`, then checks latches again and compares the full result. The request-token getter takes its own existing NSLock only while returning a stored immutable token; it performs no callback under that lock. Validation remains a source check, not an atomic authorization/side-effect transaction.

Factory failures invalidate all created observations through the defer. Validation failures call `retire()` before propagating the error. Repeated retirement and deinit remain idempotent. The factory performs final validation before transferring ownership of the observations to the returned preparation.

## 4. Weak lifetimes

The retained `readCurrent` closure weakly captures Composition, manager, native Session and public binding. Any missing original owner fails stale. The identity's ObjectIdentifiers and value snapshots do not keep those owners alive.

The native observation's reader closure is nonescaping and executes during initialization; the existing observation class does not retain that reader closure. Original publication records hold observations weakly, and Observation's onChange closure also captures the latch weakly. The mapping read closure likewise executes during initialization. Thus the new preparation does not acquire a hidden strong lifetime for the original manager, native Session, reader or workspace owner through these readers.

## 5. ABA coverage and its precise limits

The actual native Session is MainActor/Observable, and mounted/foreground are tracked properties. The actual iOS manager and ReaderViewModel are Observable. The factory tracks native lifetime, original mode/tab/book state and actual Reader content/destination/render/state/version/selection reads. Its early `activeReaderViewModel` lookup is an existing pure active-tab lookup, not a callback or an async operation.

The original explicit mode publication is registered before reads. It invalidates even on an equal mode write. The native latch is armed before the backend callback and before workspace/projector callbacks, so reentrant native A→B→A changes cannot be hidden merely by equal final values.

The actual mapping source is MainActor/Observable. It publishes changing/unavailable phases, uses a fixed source UUID plus monotonically advancing revision, fails closed on exhaustion and cannot revive after retirement. The factory arms a latch on that original source's event, compares the full first/second observation, verifies exact mapping-source identity and epoch, and requires available phase. Subsequent mapping A→B→A is fenced by both the original event latch and epoch. The registration is also rechecked around the private projector.

Three distinctions remain important:

- **Request token:** `ReaderContentLoadCoordinator.currentRequestToken()` is an existing NSLock-protected snapshot, not an Observation publisher. The patch does not turn it into one. The original `HanlinCurrentWorkReadSource`, when present, includes the exact token UUID+generation, Reader owner, requested destination and loaded destination; full private observation equality retains that check. The real original Reader setters supply the separately observed state/version/content/selection changes. This review does not claim that arbitrary token-only transitions while both private read-source values remain nil create a new terminal publication.
- **Backend:** the original backend uses Combine. The authoritative original backend generation/RPC/resource snapshot is compared, but the new observation does not claim a Combine subscription or a newly terminal backend publisher.
- **Locale:** the original locale identifier remains a point-in-time value in the full observation. No locale ABA publication or lifetime is added.

These limits are disclosed by the original packet and preserved by this review. Focused real-source controls must not relabel those snapshot reads as new synchronous publication guarantees.

## 6. Own dismissal, real joins and cancellation

The native latch intentionally excludes the own study-chat presentation ID, Inspector visibility flag and replaceable projection closure from broad Observation capture. Their legitimate owner dismissal is the transition being spanned. Every validation still executes original readiness and full source projection; exclusion is not permission to skip the outer UIKit dismissal, actual child-detachment ACK or original worker drain.

The preparation contains no await and checks task cancellation before capture, around private source callbacks and on validation. It introduces no deadline and cannot renew external Connect authorization. The actual external/local owner transition, original SDK/native worker completion, exact Session retirement and fixed external deadline remain caller obligations.

The patch does not close the original9bc SDK drain/public-facade dependency or validate a genuine OAuth deployment. The separately recovered five Inspector cases and79 P2 component methods do not validate this new preparation seam or its UIKit joins.

## Remaining acceptance gates

Full Swift/App compilation and focused native tests for this exact one-file seam remain **NOT_RUN by this reviewer**. The original writer's independently running new controls are a separate handoff and are not inferred here. This source decision must remain attached to exactc5a21167 bytes; any changed body needs a bounded delta review.

Before native acceptance, retain the owner's required cases: actual registration/manager/binding replacement; foreground/mapping/Reader ABA through real setters; reentrant backend/workspace callbacks; foreign/stale supplied Session; valid own dismissal and actual worker joins; retired-anchor equality without revival; cancellation and fixed external expiry. Existing unrelated passing controls may be reused only where their source/dependencies remain unchanged.

No extra implementation, publisher, SDK producer or integration manager was introduced. Root retains the current2dc execution freeze and sole shared integration/release ownership.
