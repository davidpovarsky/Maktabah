# Menu / Spotlight Sefaria semantic-source dependency

**Conclusion:** the current pinned Menu and Spotlight callers do **not** route their generic `native.library` or `native.reader` requests to the three protected `native.sefariaEmbedded.library`, `native.sefariaEmbedded.topics` or `native.sefariaEmbedded.learningSchedules` targets. The receiver's `public_semantic_source_latch_required` limitation is therefore not an additional dependency of those current generic calls.

This is a bounded source-contract review, not native execution, receiver candidate06 re-review, all-client coverage or three-engine acceptance.

## Exact source chain

1. Current Menu Actions SHA `ff3457ee5332988d6ef6a08bd27bd5cd99438fdce9756ea4af6f5e93b22ff59d` emits `native.reader` for books/saved locations. The original command enum `bafc40e701942420f545d2c66c9ed0b2e6e8dbd166420d9823ba6aad7d460247` maps library/search/history/annotations/settings/TOC to their corresponding generic native destinations. `root(_:source:)` preserves its destination argument.
2. Current Spotlight SHA `7a09708b9670bcd2898b3cda9be277a47cef815a3cb82d7501bbb4f2058a79fb` emits `native.reader` with content for works, and `native.library` for the category root, followed by its existing typed Library query service.
3. At immutable receiver commit `7d8aad9a6d9ff72088ed0a7c37a262d458096ff0`, `UIDestinationRegistry.validatePublicNavigationV2` retains `intent.destination`; `bindPublicV2` constructs the command with `normalized.destination`. Its existing original checks remain intact. The supplied backend does not rename the destination.
4. `MaktabahNativePublicBindingAdapter.shape` maps `native.library/currentTab/no-content` to `.library` and `native.reader/currentTab-or-newTab/content` to `.reader`. The three semantic destinations have separate `.sheet` shapes.
5. `MaktabahNativeSefariaSurfaceBinding.semanticTarget(for:)` compares the full destination string against each fixed target's `destinationID`. Generic library/reader IDs cannot satisfy that comparison. The current typed-effect refusal uses this exact predicate.

The current two caller files remained byte-identical at the final read, **2026-12-02 04:20:09 UTC**. Their isolated worktree HEADs are original `7da04c7494e440e66c3dfe7292be4e3403b781ca` and `0cf84851f062f0d689a718665907fa5419ee7f5a`; the current caller bytes are uncommitted source candidates. This packet does not certify later caller changes or independently re-review the separately projected c9/cee patches.

## Typed producer feasibility — future separate dependency

The original `NativeComponentSourceObservation` is a concrete Sendable, one-way observation. Its original publication registers before source reads and invalidates synchronously from the actual owner setter. `SefariaEmbeddedSemanticTicket.consume` locks the existing runtime, root observation, original/backend observation and ticket in a fixed order, with no MainActor/UI/user callback.

The current Menu owner has ordinary `lifetime`/identity fields; its `retire()` cancels tasks and changes the UUID. Spotlight likewise has ordinary `current`/request fields and retires them in `cancel()`. These classes are not Observation-tracked owners. Merely running their predicates inside an observation closure would not make those mutations observable. Menu focus resolution and the retained Window observation also use MainActor/UIKit validation and cannot be executed under semantic claim locks.

A future explicit semantic caller therefore needs a narrow original-owner delivery: a fixed, caller-owned observation tied to its actual retirement publications, captured before the first binding/Core await and carried alongside the exact invocation. The existing runtime/root/backend source proofs must remain; an empty observation or shadow Boolean cannot replace them. The receiver must accept and consume that typed witness through its original ticket path. No unused API, publisher, authority or product implementation was added in this review.

## Evidence and limits

`SOURCE-EXCERPTS.json` retains the exact relevant original/current source passages and full file hashes. `RECEIPT.json` records the source inventory and stable caller observation. The old source files are read from their exact Git objects; the current sparse Menu context is read from its explicit HEAD, where its SHA `e3ca7cf6875aac830e87280bc06e5c6b6700fa4e05fcde5cbba83069d1c64cf9` matches original7da.

No product, branch, index, shared engine or original owner file was edited. No compiler, test, Mac call or Asana post occurred. The generic route conclusion does not enable the protected semantic targets, qualify unrelated callers or imply native/UI acceptance.
