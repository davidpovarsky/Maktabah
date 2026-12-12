# Maya — original Notebook rich-draft consumer, future source delivery

**Status: source reviewed; consumer compilation and native execution NOT_RUN.**

This packet contains a real, reversible source patch for one existing Otzaria consumer file. It is deliberately delivered as a patch rather than activated product source because the frozen Otzaria Notebook pin does not provide the required original SDK APIs. The release candidate, its pins, signing inputs and native acceptance gates are unchanged.

## Exact source

- Otzaria base: `61ef2a4e1e7f235116618cf432e9756ec60ccea4`.
- Product path: `Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationEditorUI.swift`.
- Original blob: `56329fcbb71e11f6588b4ab25ce30b8388b63f3c`.
- Prepared postimage blob: `953399b97fb4489ce71f0fa658244a0ba835b10d`.
- Prepared postimage SHA-256: `3c997fdf65b4948ab3a27378d3957d8d3a0f9f2fe919012d30f73dc9dfa9507a`.
- Patch: `NOTEBOOK-DRAFT-CONSUMER.patch`, 8,796 bytes; SHA-256 `5b98e746483857288780d0d0175083892ff99c9b4d02d26b670525137a4e70b2`.

Maya is the sole writer. Yael performed independent source review. Notebook's active root and editor owners explicitly acknowledged no overlap for this isolated Otzaria consumer work. Eitan and the active Codex owner retain integration, compilation, signing and distribution ownership.

## Problem and resulting behavior

The current `NotebookAnnotationRestoredDraftSession` always refuses outgoing draft capture. A newer original Notebook SDK now offers a complete nonterminal checkpoint and versioned rich export. The patch connects that API without reconstructing Notebook's engine or converting rich content to a plain-text preview.

The source wrapper permits capture only from an active, saved local session with current original storage ownership and no unresolved save, creation or recovery. Its eligibility getter has no capture side effects. Input is frozen before the original checkpoint; the original SDK remains responsible for refusing marked text, drawing, active embedded renderers and other work that has not quiesced.

The wrapper retains the real checkpoint and export together with the source session. It returns the original bytes, format/version, checkpoint UUID and UTF-16 selection. `isCheckpointCurrent` consults the original SDK again, so the host's checks after awaited target work cannot treat serialized bytes as renewed source authority.

Failed or cancelled handoff cancels only the exact prepared checkpoint before restoring editing. Configuration writes are idempotent, because even an equal assignment changes the producer's checkpoint generation. A separate requested-state generation and serialized configuration application handle synchronous cancellation from native configuration callbacks, including cancellation before `prepareDraftCheckpoint` returns. A late operation cannot silently leave the source frozen or overwrite a newer editing request.

Terminal retirement first revokes the original SDK's editing authority, then retires the original owner/storage. An admitted save task is not cancelled; its actual receipt remains recoverable. The exact presentation is closed after model retirement. The existing registry and scene callbacks check instance identity, so they do not close a successor presentation. Cancelled source handoff does not close the source presentation.

Incoming local plain-draft restoration remains unchanged. This patch supplies an outgoing original Notebook export; it does not add an incoming rich importer, a new editor screen, shared write authority, implicit Save/Create/CAS or process-crash durability.

## Producer contract and dependency boundary

The reviewed original API inputs are from Notebook source `49242d1e686dcbbac8c66f11ff94db9f5a34ece6`, with exact blobs recorded in `SOURCE-REVIEW.json`:

- `NotebookEditorSession.swift` — `a254387984b1123b527ee089aa96dfb2a30ddc47`.
- `NotebookEditorDraftExport.swift` — `83dcf0e0da8614eefeee224e48fa1c336a56be09`.
- `NotebookEditorCheckpoint.swift` — `8ed9a59078e0ac5699e94ddd03d467026d5099d3`.

The published contract is Notebook `a648f8ecbeb5cdd9b28bbc73d38b0bc742e95e60`. The producer subsequently delivered complete source at `3cf412b029096683e97e4bf7f0fb6e935770941d`. Export and checkpoint files remain identical; Session has later reload repairs, so whole-package UIKit acceptance cannot be transferred by assumption.

The frozen Otzaria pin `7162a75e0c8d5783959aac69b7e049fea2c61165` lacks checkpoint/export/revoke APIs. **Do not apply this patch against that pin and claim the app builds.** Intake requires a coherent original Notebook source or platform-qualified module, resources and dependency set, followed by focused consumer compilation and the original release owner's acceptance gates. No pin was advanced in this delivery.

The original rich format is `com.notebook.editor-draft`, version 1. Serialized unsaved reservations cannot prove their original storage owner and are not admitted by this consumer route. The original same-storage typed route is a separate contract.

## What was verified

1. Independent source review covered export identity, pending receipt barriers, exact cancellation, stale validation, synchronous callback reentrancy and exact presentation retirement. The two issues found during review were corrected before this packet was produced.
2. The baseline Git blob was matched to the immutable remote source.
3. `git apply --check` passed against that exact baseline.
4. Applying the patch produced the exact postimage bytes; reversing it restored the exact baseline bytes.
5. All 43 workflow trigger headers in the base were inspected. Publishing this isolated branch does not match a push-triggered build. No workflow, pull request or build was dispatched.

These are source/patch checks, not compiler or behavior-test results. `SOURCE-REVIEW.json` explicitly records consumer compile, consumer behavior, native UI and TestFlight as **NOT_RUN**.

The original producer's UIKit rich3 acceptance remains valid only for its own source: 3 PASS, 0 FAIL, 0 SKIP, in the original foreground UIKit harness with its stated in-memory storage boundary. It was not rerun. It is not acceptance of this consumer, later UIKit reload changes, Pinkha, live shared storage or release integration.

## Confirmed remaining gates

The producer explicitly reported no currently qualified transferable UIKit binary/module/resources/dependency package for `49242/a648`. A read-only custody check on the original Mac1 confirmed that `/Users/m1/caches/managed/derived/40468b72adab42877bc28607`, its Products and original xctestrun no longer exist. The original source directory remains present, but this does not prove a usable binary closure. The later complete 425-input source delivery has a separate macOS 27 build/native receipt, not an iOS module receipt.

Pinkha's genuine `com.notebook.editor-draft/v1` importer and retained-target receipt are still pending according to the original Notebook owner. No successful rich transition to Pinkha is claimed. An unavailable or unsupported target must continue to refuse before publication while preserving the outgoing draft.

When the coherent original UIKit route is available, the new consumer needs focused coverage of exact opaque export and selection, failed/unsupported target rollback, cancellation before and during checkpoint preparation, cancellation during awaited target work, a late cancelled capture versus a later attempt, stale/revoked source rejection, pending save evidence, and exact registry retirement. Positive cross-provider publication additionally requires the original target importer/receipt; a fake target must not be presented as proof of that integration.

## Coordination and evidence

- [UD-G4 source task](https://app.asana.com/0/0/1221057624104943/f).
- [Original Notebook contract and custody handoff](https://app.asana.com/0/0/1221057628639131/f).
- [Maya mailbox](https://app.asana.com/0/0/1221440469452139/f).
- [Yael source review mailbox](https://app.asana.com/0/0/1221440361206152/f), original final review story `1221440585762516` and exact normalized-byte acceptance `1221440868820161`.
- [Omer producer evidence mailbox](https://app.asana.com/0/0/1221440522547267/f), custody story `1221440524009357`.
- [Original UIKit rich3 acceptance](https://github.com/davidpovarsky/notebook-hebrew/blob/b8b10bafcfd68a5f8003a26c9d2c1fad9fd8cb96/Documentation/Validation/UIKit-Rich3-20261211/Actual-20261211/ACCEPTANCE.json).
- [Latest complete producer source inventory](https://github.com/davidpovarsky/notebook-hebrew/blob/290713614bb0040a5a4a49e197c184b1497e3b2c/Tools/Validation/preservation10/manifest.json).

Three historical Group C deliveries are already present unchanged in the frozen candidate: PR127 MiniApps, PR128 Notebook receipt replay and PR129 quick-editor unlock. Their valid original component evidence was reused. Kit PR2 and Maktabah PR130 remain separate future integration work by the original release decision; see `FIVE-DELIVERIES.json`.

At this checkpoint the development-server reporting connection is unavailable. Asana source tasks and mailboxes hold the verified handoff. A timed-out native write is not treated as delivered, and no background poller or replacement reporting service was created.
