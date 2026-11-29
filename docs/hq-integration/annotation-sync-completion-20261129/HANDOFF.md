# Annotation synchronization and conflict review handoff

## Result and limits

The coherent source has **127 passing scoped Apple component cases**, including 16 exact-method cases reused from their unchanged complete compiler inputs, plus **two separate SQLite processes** proving durable pending-work retention. The final follow-up is [run 46271799237](https://github.com/davidpovarsky/Maktabah/actions/runs/46271799237), exact verification commit `f3bdcde904cc3cc7c1364598e97ca5cfcd296c71`. The original application and live CloudKit/Anytype providers have not executed in this packet. TestFlight is a separate root-owned release gate.

`TEST_RESULTS.json` records exact runs, artifact and result hashes, toolchain, every scope, boundaries and remaining gates. The original partial failure and both actual raw artifacts are retained. `SOURCE_OWNERSHIP.json` and `PROTECTED_HOOKS.patch.gz` identify every original-source hook and its exact diff.

## Product behavior

- Full immutable rich envelopes travel with the original Annotation record through the two additive CloudKit fields. Original row identity, tags and plain record fields are captured with the body; unknown envelope data is retained.
- Import uses the original SQLite transaction and exact captured account/profile connection. Local projection bytes receive a distinct mutation ID, while exact remote bytes and origin remain immutable in the existing inbox. Changed rich heads, plain-body mismatches and remote deletion require explicit review instead of timestamp replacement.
- The original CloudKit pending row remains authoritative. Both ACK paths retain the exact pending/source and SQLite write witnesses and add successful remote ancestry in the same original transaction. Fetched CKRecords retain their actual system fields and use `ifServerRecordUnchanged`; changed remote records do not inherit authority from a self-declared plain hash.
- A native conflict screen carries an immutable displayed review token. Its original stable record ID is checked together with its local row ID in the same transaction before selecting conflicts. Keep-local and supported rich/deletion acceptance compare the actual current source, head, queue, account and connection. Unknown/plain formats remain preserved when safe acceptance is unavailable.
- Accepted deletion uses the original row/tag deletion and, for an existing rich head, the original ledger tombstone. Prior full bodies and the complete plain receipt remain; active Anytype links are detached without deleting native copies. Pending or uncertain native work, including retired links, blocks destructive acceptance.
- A coordinator retained by the application process retains only a genuine original SDK `onReady` session. It serializes eligible closed-note work on original foreground/store/network/backoff events, preserves uncertainty, and joins admitted durable outcomes before closing the real SDK owner. A fresh process waits visibly for real account reacquisition; IDs do not reconstruct authority.

## Original C–F scope and remaining acceptance

| Stage | Actual source paths | Evidence retained | Original-app/provider acceptance still open |
|---|---|---|---|
| C: classification, promotion and backfill | Existing `Annotations/Backfill/AnnotationNativeBackfillCatalog.swift`, `AnnotationBackfillPlanner.swift`, original Production/Lifecycle UI | Historical 13 Apple backfill controls on their unchanged qualified source, including 100/1000/5000; preserve original receipt and scope | Full native taxonomy/navigation, deterministic migration on the actual corpus, UI latency and peak RSS; the historical 5000 boundary timing is not native UI or peak-memory acceptance |
| D: rich import and persistent outbound replay | `AnnotationCloudEnvelope{,Store,CloudKit}.swift`; original Repository/Store/CloudKit seams; `AnnotationOriginalEditorReplay{,Inventory,UI}.swift` | 39 core cases plus 2 process-reopen cases, 48 ownership cases, 10 CK object cases, 14 transport cases, 16 exact replay cases | Live CloudKit account/schema, offline/network/relaunch behavior and genuine Anytype account/Space operations on the final app |
| E: bidirectional/conflict safety | Existing original Read/CAS/Receive/Lifecycle; new `AnnotationCloudConflictReviewUI.swift` and captured adapter in ProductionUI | Current head, pending, source and account refusal, immutable history/echo proofs, explicit rich/deletion resolution, conditional-save transport; generic SwiftUI actual typecheck | Actual two devices/accounts/Spaces/ACLs, simultaneous edits, deletion/unlink and remote provider outcomes in the final app |
| F: release and iPad acceptance | Original native host/UI test controllers and root release workflows | This packet contributes exact source/compiler/component evidence only | Original iPad RTL/mixed text, caret/selection/undo/keyboard, multiwindow/background/relaunch, full corpus/performance and VoiceOver speech; final signed archive, validation and TestFlight remain root-owned |

## Integration boundaries and rollback

All custom transport decisions, receipts, conflict resolution and replay behavior live in `Source/ChavrusaText/Annotations`. Original Core/Features/UI files expose only captured-connection, original transaction, save-policy, event or lifecycle hooks. Existing CloudKit upload callers keep the original `changedKeys` default. Other record types keep the original sync path. Seven new downstream source files use exact existing shared/iOS target sets; no SDK pin or unrelated build setting is changed by this packet.

The root-owned CloudKit schema/verifier commit `e39fdfdeb59d0ef2d911af8a32909f46ddebceb1` adds exactly `otzariaEnvelope ASSET` and `otzariaEnvelopeMetadata STRING`; it is not rewritten here. The final catalog preserves every original 123-entry byte and adds 54 entries. Its 177-key JSON is identical to the catalog compiled by Apple; the final ordering is separately recorded as a source-only equivalence, pending the final original-app build.

Rollback is a scoped revert of the coherent app commit before distribution. Existing immutable SQLite history, CloudKit raw receipts and pending rows are not deleted as cleanup. A production schema rollback must preserve the additive fields and is not implied by a code revert. The original queue/account lifetimes and failed-stop retry requirements remain enforced.
