# PRO-03 original Notebook editor consumer

## Exact producer input

The consumer imports the real NotebookKit module/product from notebook-hebrew.
It uses NotebookEditorView, NotebookEditorSession and NotebookEditorStorage.
It does not copy a renderer, implement an SDK lookalike or introduce storage.

Initial implementation pin: e7ac497c3a89d38ea57347814bca2dc7a781ba20.
Producer documentation/receipt: 7bd605524cc6de136dd632980bbb904056c3cd49,
Documentation/Notebook-Editor-SDK.md and
Documentation/Notebook-Editor-SDK-Validation-20261201.json.

The package is Packages/NotebookKit, product NotebookKit (dynamic), with sibling
Packages/NotesSyncKit. Both target iOS/macOS 27; the consumer is currently linked
only into Otzaria's original iOS target. The NotebookKit tree at the later
integration 2b5364c3536a56543e8b5625d9c47cc6943bc222 is identical:
2a25d6bbd4351e7f54b2b477b01b7926827b0f8b. NotesSyncKit differs:

| Revision | NotesSyncKit tree |
| --- | --- |
| Accepted SDK e7ac497 | 76778a5250c82f15027a2c11c8f9edee385c0330 |
| Integration 2b5364c | 1a4ea87772dc71fa5c3ddf953776746b41e95d9d |

The e7 pin therefore retains the accepted dependency input. This is not an
assertion that the later NotesSyncKit change failed or should be discarded.
The accepted producer receipt covers 13 reused native component checks and one
targeted e7 check, with zero source-readback mismatches. None is rerun here.

For the integration candidate, root subsequently selected
718d21f2127c0b2e561f807f2ffed81f202e3ca8 after its producer receipt review. The
downstream Unicode audit independently read e7 through
650763777e9f96c8dd939fa97cb512a485e4eca8. Original session/source/opaque-identity
fixes do not change synthesized Equatable on NotebookEditorDocument or
NotebookEditorChanges, so this provider compares every string in operation,
baseline and acknowledgement boundaries using exact UTF-8. Optional fields
retain nil versus empty; opaque state stays byte-exact Data. Package pin and
dependency changes remain root's separate integration work.

Committed package lockfile: Packages/NotebookKit/Package.resolved.

| Dependency | Version | Revision |
| --- | --- | --- |
| beautiful-mermaid-swift | 1.0.4 | 6a23a29e91af8f5b3e9fc09945332ca193bd69ec |
| elk-swift | 1.0.2 | 32f8042e3509a4819f00ff9cd46e829ec2b26da0 |
| SwiftMath | 1.7.3 | fa8244ed032f4a1ade4cb0571bf87d2f1a9fd2d7 |

Root owns the Vendor/NotebookEditorSDK gitlink, local SwiftPM subdirectory
reference, dependency pins, dynamic embedding and original resource script.
Config/notebookkit-resources.sh retains original resource bundles, privacy
manifest and generated App Intents metadata before framework embedding/signing.
The producer's accepted Mac component tests do not prove this iOS integration.

## Host adapter and body authority

New implementation files are under
Source/ChavrusaText/Annotations/UnifiedEditors/Notebook:

- NotebookAnnotationProjection.swift validates the original envelope and exposes
  one exact source projection with the existing annotation UUID.
- NotebookAnnotationStorage.swift adapts load/save to the original captured
  AnnotationLocalEditorSession and AnnotationOriginalEditorSourceObservation.
- NotebookAnnotationEditorUI.swift supplies the original Notebook view/session,
  the normal host Save/Close/discard controls and next-opening preference action.

The registry registers NotebookAnnotationViewFactory only when the real package
and original iOS host source owner are importable. A preference alone cannot
register a factory or make unsupported content editable.

An existing saved plain note opens as an original Notebook Markdown source.
Opening or selecting the editor performs no write. An explicit edit and Save
uses the existing RichBody slot, whose format is the original NoteSyntax raw
value markdown or asciidoc, formatVersion 1, with exact UTF-8 source bytes.
These are ordinary Markdown/AsciiDoc bytes, not a new document schema. The
original envelope identifier grammar rejects slash, so it remains unchanged;
document-type preference mapping uses the standard text/markdown and
text/asciidoc MIME types. Existing Notebook source is now classified accordingly.

An existing Anytype archive, unknown rich body, unsupported envelope/version,
malformed UTF-8 or oversized source is refused. No secondary preview can
replace that body. The native quick editor remains read-only for all rich
content. Anytype-specific paths keep their original nativeBody validation;
Notebook content cannot enable an Anytype overwrite or automatic linked sync.

Opaque original envelope bytes are handed to NotebookKit without decoding or
rewriting by the editor. Only supported source changes are accepted. Title
editing, creation and attachment ingestion are not authorized by this adapter.
The existing host CAS updates source bytes and its bounded 8 KiB preview while
retaining original identity, source witness, unknown envelope fields, tags,
relationships, history, pending uploads, CloudKit handling and outbox authority.
The complete source remains in RichBody; preview truncation respects UTF-8.

## Save and lifecycle semantics

Notebook's operationID becomes the original host mutationID. A prepared intent
is retained unchanged after an unknown outcome, including its original snapshot
and expected revision. A competing operation cannot replace it. The original
ledger owns durable replay; this adapter's small pending/acknowledged cache is
only the live SDK call state.

An initial CAS refusal can be reported as a definitive conflict. On a retry
after an unknown outcome, a stale source/revision remains unresolved: the
original replayLocked may have found a historical receipt whose head was later
superseded. That result is never reinterpreted as proof that no commit happened.
No new mutation ID or newer baseline is substituted for the unresolved request.
The fresh-stale refusal assumes the genuine SDK allocated a fresh operation ID.
An unresolved operation must never be transplanted into a new storage instance;
the captured provider/session remains alive until reconciliation or an accepted
checkpoint/recovery contract supplies equivalent authority and receipt state.

Returned receipts are checked against mutation ID, namespace, annotation UUID,
revision and payload digest. A completedWithoutOwnership receipt is still a
commit, while the original host explicitly suppresses document delivery. The
consumer retains that receipt separately and keeps the SDK operation/draft
pending, returns no synthetic document and never resubmits the proven commit.
Cached acknowledged content also requires current captured ownership before
delivery. A receipt cannot refresh the current head or authorize another account.

Typing while a save awaits the original host remains supported by NotebookKit.
A returned revision updates the acknowledged baseline without replacing newer
native text. The host stays open and reports any newer unsaved draft. Close
requires no busy or unresolved write; explicit discard uses the original SDK's
cancelEditing. Host removal retires the captured source and local owner without
mislabeling an admitted write as a rollback.
Interactive dismissal is disabled while a draft, busy call or unresolved SDK
operation remains. A commit with suppressed delivery therefore cannot be hidden
by a gesture or treated as ordinary successful content acknowledgement.

The newer producer session API resolveCommittedSave(operationID:currentDocument:
draftPolicy:) was inspected read-only at 662e32f1558381c695cf993606681b2bc74f7c3b.
It requires an authoritative current snapshot and an explicit reconciliation
choice; a historical receipt alone is insufficient. The consumer does not
silently consume that later resolution API, and cannot use it to bypass a retired
source owner. A safe same-account recovery/draft handoff remains a required
follow-up contract and UI gate for that rare outcome.

The next-opening preference menu calls the original owner check and only writes
the presentation preference. It does not switch, save or dispose of the current
Notebook session. Live switching through AnnotationEditorDraftSwitch remains
pending the complete shared draft/export contract.

## New acceptance — NOT_RUN

Maktabah-iOSNativeTests/NotebookAnnotationConsumerTests.swift adds eleven consumer
checks using genuine NotebookKit contract types and narrow injected original
host-operation fixtures. They cover original identity/opaque witness, exact
Markdown/AsciiDoc bytes and unknown fields, unsupported native formats, UTF-8
preview/body limits, exact pending-operation retry, retired owners, superseded
heads after uncertain outcomes, foreign/title refusal and suppressed-delivery
commits without resubmission. The fixtures record calls; they are not a database or proof of
durable SQLite behavior. No producer EditorSDKTests are repeated.
The two additional downstream Unicode cases prove that a canonically equivalent
but byte-different baseline, pending retry, cached retry or acknowledgement cannot
substitute for the original operation. A malformed acknowledgement retains the
original intent until a byte-exact result arrives.

The actual application test is:

    ProductionAnnotationEditorAcceptanceTests/testOrdinaryNotebookEditorSavesExactSourceAndReopensSameAnnotation

It uses the original .realUI reader, saves a real annotation through the quick
editor, selects actual Notebook, types into its original native text view, saves
through the consumer, reads SQLite without writing, verifies the same UUID and
next revision with exact source bytes, terminates/reopens the app, checks the
automatic per-note choice, and discards a private draft without changing the
saved body. It retains screenshots/UI trees. The original viewport/database
observer requirements still apply. The Anytype tests retain their default
archive format/header assertions; the new observer call explicitly requests a
Markdown body.

The preference UI acceptance now selects the actually linked Notebook factory
in Settings and persists that choice across relaunch. Its unsaved-note test is
renamed testSavedIdentityRequirementPreservesUnsavedOriginalText: a linked SDK
still cannot bypass the existing first-save UUID requirement.

All these new consumer checks remain NOT_RUN until root's assigned Mac runner
executes the frozen source. Real UI, physical iPad/iPhone, dark mode, accessibility,
large-source performance and three-app cross-store acceptance remain separate.

## Remaining contracts

This is an original editor over original local CAS. It is not a Unified
Documents storage acknowledgement. The PRO-02 shared-storage API is not consumed
by this local adapter. The coordinated original Notebook shared-storage adapter remains the
integration route for the shared provider; this local consumer does not duplicate
it. Shared enrollment/migration, unsaved-note durable creation, cross-editor
opaque projections, sidebar/window presentation, attachments/materialized base
permissions, the original Hanlin runtime and exact external/source navigation
callbacks require the coordinated counterpart contracts and native acceptance.
No original Anytype/Notebook source format is silently converted to bridge a gap.
