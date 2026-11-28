# Inspector completion source repair

This is a separate, uncompiled three-file repair proposal over the frozen Inspector-only packet. The original 28-file packet, recovered e718 owner, its 52/0 source-control result, and the existing Kit 28/0 plus 27/1 counterfactual remain unchanged. No compiler, control case, Apple SDK, native UI, Git mutation, Mac operation, or source intake was executed while preparing this packet.

## Source defect

The original service performs a final catalog read after receiving an acknowledgement. The original Composition catalog validates the completed Inspector owner, copies its records, then calls the external backend getter before returning those records. That last callback can retire the same completed owner while returning the same backend snapshot. Record/snapshot equality alone then lets the service return success. This is a source-path finding; it is not a native failure reproduction.

## Three-file repair

1. NativeInspectorSelectionIntentService.swift now requires a completion-bearing Execution from its typed Reveal callback. Execution retains the complete immutable Request and the actual acknowledgement. It consumes a one-use phase before the required original-source validator, rejects request/ACK mismatch, and poisons a recursive attempt even if its error is caught. Service invokes it after its final catalog callback and retires it on every exit. Existing post-ACK failures continue to carry the exact returned acknowledgement in Failure.
2. Composition captures the original Session, manager identity, authority lease and existing absolute end before its first await. The new factory closes over those exact objects and the same retained Inspector owner. Its completion validation checks the actual completed source after the last backend getter, then finishes with identity and deadline checks. It does not recatalog, refresh provenance, issue permission, repeat an operation or create a new deadline.
3. Session adds a named completed-after-release helper. It validates the same completed owner before and after the original journey witness and repeats exact owner/scene membership afterward. The existing pre-release helper is byte-exact. The complete e718 owner is unchanged: successful finish retains completed, and releaseSource removes retained while preserving that completed proof.

The changes are in downstream Host code and downstream app integration seams. No original Reader view, adapter, Inspector host, Kit source, registry, public codec, Core policy, PBX, catalog, annotation owner or ordinary UI setter is changed by this repair. Root retains all real shared-file and Git intake authority.

## Exact current proposal pins

- Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeInspectorSelectionIntentService.swift: 13040 bytes, SHA-256 60859cb0ea1c603f37152480b63724193e208d2a053d2ad89f5430d74cb982c3
- Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift: 294348 bytes, SHA-256 e66db7b4b79d00b248787fe69f391f9ae673c61e927e50115d059c01182f41f6
- Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift: 216910 bytes, SHA-256 871bf07150b5e6039734e59b9d27f632aa5213e572999a32f02e0b3b1fba517a

All seven exact hunks have complete before/after source files, ordered byte offsets, intermediate hashes, full forward/inverse verification, and unified diffs in EXACT_EDITS.json and diffs/. The base is the sealed Inspector11 candidate over immutable Root152 / Source182dd, not a claim that these candidate files are live at a later Root HEAD.

## Authored executable controls

The 46,468-byte candidate capsule is SHA-256 d6f903a1ae2ff0eab6bd0af26b44d1c570ec7eec6c1e3f35a9092e762e793308. It contains the complete unchanged candidate service and actual identifier helper, plus nine byte-exact extracted production method bodies:

- Original Composition catalog, the new completion factory, and the new completion validator.
- New Session completed-after-release helper.
- Existing e718 finish, releaseSource, validateCompletedSurface, retire, and clearCompletedProof.

The source capsule uses the real Core/UI receipt, route and backend value types, and the existing Host authority to produce real typed leases. Its app manager/session/owner collaborators and actual rendering/window/journey evidence are explicit boundaries. The canonical effect/renderer is supplied as one boundary return; these controls do not execute Core authorization, UIKit, the complete e718 owner, or a system Intent. The complete e718 owner remains covered only by its separately qualified historical 52-case scope.

Nineteen cases are authored, all NOT_RUN. They cover healthy finish/release retention; retirement from the final catalog, final backend and final journey callbacks; window/source loss; changed scene/manager/lease/backend/deadline; request and ACK mismatch; replay and caught reentry; thrown/cancelled post-ACK completion; unchanged non-ACK return; and cleared/replaced completed proof.

Four counterfactual capsules remove exactly one check each. The same unchanged cases C02, C03, C04 and C14 are expected to refuse the omission by failing their assertion. These expected outcomes have not been executed. Complete variant bytes are preserved in controls/OMISSION_CAPSULES.json.gz; OMISSION_EDITS.json contains exact single omissions, offsets, hashes and inverses.

## Execution recipe and resource boundary

CONTROL_PLAN.json preserves the actual successful Inspector52 compiler recipe and source/product join. A prospective invocation keeps Swift 6, strict concurrency, parse-as-library and the exact Host41-before-UI13-before-Core31 include/link/rpath order. The new completion capsule imports no Kit type, so the unused KitCore linkage is omitted. Healthy modules and existing 52/28/19 suites must not be rebuilt or rerun.

The future attempt path was observed absent during source preparation:
`/home/ubuntu/otzaria-wave3-inspector-completion-controls-attempt-1-20261128`.

No compiler launcher was executed or admitted by this packet. Root must use a separately reviewed instance of the existing bounded controller, rejoin the existing module/source hashes and current inputs, and admit the actual attempt under the original Data 2 GiB plus margin, Root 1,593,835,520-byte floor plus startup reserve, 80 MiB attempt / 300 MiB lane, 24 MiB compile reserve, 180-second compile / 45-second run / 15-second ldd / 600-second total limits. All failures and prior caches/evidence remain preserved. The source proposal itself is capped at 2 MiB.

## Review and evidence limits

The preceding independent source review found no other demonstrated blocker in the complete e718 owner, marker ownership, original hooks, actual target witness or four adapted Annotation contexts. It independently joined the three original hook deltas and all 26 shared hunks back to their actual immutable preimages. A transport error and an initial read-only verifier's character-versus-byte offset mistake are retained; the corrected byte-offset check succeeded without changing any source.

These controls are proposed source validation. The service's Apple Host45 variant, complete app integration, actual phone Peek/full-panel layout and selected-row witness, system delivery, accessibility, native regression and Release/device acceptance remain separate work.
