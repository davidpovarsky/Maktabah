# Notebook original draft and first Save — 2026-12-03

## Implemented source

Source commit: `b88cf0efc27ef544cb5ab26f4aa81a2858f79b61`.
Parent intake commit: `1782219aea382f82835410f7a8f7959c59aeb8d9`.
Notebook source pin: `7162a75e0c8d5783959aac69b7e049fea2c61165`.

The native QuickNote choice row can pass its mounted, byte-exact unsaved text,
style, tags, and original source annotation to the existing Notebook factory.
The factory reserves identity through the original AnnotationFirstSaveSession,
installs a genuine NotebookEditorDraft with NotebookEditorSession.beginDraft,
then transfers the presentation. Opening performs no annotation insert.

Only the user's explicit Save calls the original first-Save transaction. The
consumer retains the same prepared AnnotationFirstSaveOperation through unknown
acknowledgement and refuses different request bytes or redispatch after proven
commit. Successful creation is read back through the existing original saved
annotation adapter before the SDK receives a current document. Later edits use
that same saved adapter and its canonical revision/CAS behavior.

A post-COMMIT readback or ownership failure is never converted to a
NotebookEditorStorageError that would mean no write occurred. Historical commit
proof never substitutes for a current head. The UI retains an unresolved
creation and disables normal closing while it is unresolved.

This adds no database, schema, sync engine, checkpoint format, or alternate
editor. The saved rich draft switch guard and unavailable Anytype scoped
borrower are unchanged. Existing original FirstSaveSession comments were
updated to describe the now-connected consumer; its persistence behavior was
not changed.

## New verification

Run02: **10 / 10 portable consumer cases PASS**, execution exit 0.
Compiler: Google Swift 6.4.3, x86_64-unknown-linux-gnu.
Compile plus execution elapsed: 6.057 seconds. Compile diagnostics: empty.
All recorded source inputs were unchanged between extraction and result.

The runner extracts the new production first-Save adapter, production source
projection, original body-format value, and exact quick-draft struct. It
compiles these with the whole original NotebookEditorStorage,
NotebookEditorDraft, and NoteSyntax value source files. The Notebook checkout
commit `8448fddc7cd0ad37c0f37b54ecaf197460b248f8` has tree
`5431998c1ad020232accb2876abb85f509e99679`, byte-identical to published
`7162a75e0c8d5783959aac69b7e049fea2c61165`.

Host owner/storage/database/UI boundary types are **explicit doubles**. The
original AnnotationFirstSaveSession conformance is excluded from this narrow
fixture. This does not compile the whole Notebook SDK, SwiftUI host, original
SQLite persistence, or UIKit editor. There is no substitute binary presented as
an original SDK.

The cases are:

1. Opening retains a reserved draft without storage I/O.
2. Explicit first Save adopts the original supplied snapshot and routes later edits.
3. Unknown acknowledgement retains the exact original operation and UTF-8 request.
4. Foreign reservation and unsupported input are refused before dispatch.
5. A committed retired owner neither redispatches nor receives content.
6. Post-COMMIT projection failure is not reported as a no-write refusal.
7. Malformed receipt keeps the original creation unresolved.
8. Historical or retained commit proof prevents redispatch.
9. Cached creation acknowledgement cannot replace a newer current head.
10. Quick draft capture preserves exact text, style, tags, and source context.

Run01 failed to compile because the new fixture omitted the original
AnnotationLocalEditorBodyFormat value. Zero cases ran. Run02 adds that actual
original value source; the failed run and its diagnostics are preserved. The
same module cache was reused. No successful native SDK or previous Notes case
was rerun.

A separate parse-only invocation on four changed Swift files exited 0 using
`-target arm64-apple-ios26.0`. This is syntax evidence only; native conditional
branches were not type-checked and no ABI claim follows.

## Evidence binding

`SOURCE-BINDING.json` binds all Run02 inputs to the committed source bytes and
records the exact extracted-section hashes. The latter matter when another
owner changes the separate Share presentation in the same production UI file.
Do not reuse a whole-file identity after a coordinated merge without checking
these explicit section identities and recording the combined source commit.

Raw immutable runs:
`/mnt/development/projects/evidence/otz-final04-notebook-first-save-20261203/`.

The important input manifests, results and logs are copied here under
`run01/`, `run02/`, and `syntax01/`. Generated executables and module caches
remain outside Git. This is an evidence copy, not an archive/readback claim.

Run02 cases log SHA-256:
`fc10ccdb596dbd1a2217fb38ffef48c825fc1efdd47be9dd73c9281f815f0ee3`.

## Gates still open

- Coherent whole consumer graph with exact current Anytype, Notebook and
  TorahInspectorKit original source/module/ABI identities.
- Native host compilation and actual original Notebook UI first Save, later
  edits, cancellation, source navigation, and view ownership on the intended
  Apple target.
- Actual original SQLite first-Save transaction, durable journal/ACK, profile
  retirement, cloud/offline, and two-process acceptance. These new tests do not
  run the real store and must not be counted toward those gates.
- Durable cross-process recovery of this new unsaved Notebook consumer. The
  original SDK pending-creation recovery values exist; this consumer does not
  invent a persistence format or claim a complete restored host operation.
- General nonterminal opaque rich draft switch/export/restore remains
  unavailable pending the original SDK producer's genuine contract.
- Three installed application acceptance, signed App Groups, and shared corpus
  access remain pending. Component tests cannot satisfy these.

The prior 23 original draft SDK cases, 14 earlier consumer cases and 5 Notes
source-ID cases retain their own exact evidence scope; this work does not
relabel them as acceptance for the new whole host. See the separate Notebook
intake record for the original 402 receipt and exact 7162 file continuity.

## Reproduce only to resolve a changed input or failed gate

```sh
python3 Tests/NotebookFirstSave/run.py \
  --source-root /absolute/Maktabah/worktree \
  --notebook-root /absolute/original/Notebook/checkout \
  --notebook-ref 7162a75e0c8d5783959aac69b7e049fea2c61165 \
  --swiftc /absolute/Swift6/compiler/swiftc \
  --output /absolute/new/unique/evidence/run
```

This command intentionally refuses an existing output directory.
