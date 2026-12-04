# Preserve the original macOS annotation RTF selection

The native annotation outline explicitly enables multiple selection. Its save
action previously called the original export helper without a node array.
That helper chose one clicked/selected row, so an export silently omitted the
other selected annotations or books. It also resolved the selection only after
the asynchronous save dialog completed; a changed selection could export a
different note, and deselection could silently produce no file.

## Product scope

Only the body of saveRTFToFile in
Source/Features/Annotations/macOS/AnVC+Share.swift changes (+15/−2).
The immutable base is bf89cdb31924da02a2ccf4d1425bb77eb5252eee.
The preimage is upstream-owned blob d4f627265b36e47506ffbfc58d654e16a5ff3ff4,
also byte-identical to maintained upstream
bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0.

The action now uses its existing selectedOrEffectiveNodes helper. It omits a
selected node only when an actual ancestor in the original NSOutlineView is
also selected. Reference identity is used, so selecting two distinct tag groups
does not collapse their separate headers or appearances of an annotation.
The original dataSource.exportToRTF(nodes:) prepares immutable Data before the
dialog opens, and the existing completion writes those bytes.

The weak-owner, response and destination guards remain. A retired owner,
cancellation or missing destination produces no file. The original write and
error-alert branches remain. The selection helper, all JSON/import methods,
AnnotationMenu, original RTF exporter, models, formatting, storage and native
resources are unchanged. There is no additional exporter, data model or store.

This is a narrowly scoped original-code correction. Its inverse is the prior
save-action body; the whole original source file is reproduced exactly. No
migration or data rollback is involved. Review this small action delta during
future upstream synchronization.

## Actual paired execution

Both phases ran once on the same Mac1, with Xcode 27.0 / 27A266a,
Apple Swift 6.4 (swiftlang-6.4.0.34.1), macOS 27.0 and SDK 27.0.
The deployment target was arm64-apple-macosx15.0 and the compiler used one job
under nice 10 with an independent per-phase module cache.

| Phase | Compiler | Runtime / strict wrapper | Actual checks | Duration |
| --- | --- | --- | --- | --- |
| baseline01, 09:13:50–09:13:59 UTC | 0 | 1 / 1 | 110 pass, 29 fail | 8.190 seconds |
| candidate01, 09:16:32–09:16:41 UTC | 0 | 0 / 0 | 139 pass, 0 fail | 8.556 seconds |

The baseline's actual native two-row selection retained only the final note in
the decoded RTF. Two selected books retained only the final book. The original
save callback also failed to export after deselection and exported the newly
selected note when the selection changed while the controlled dialog was pending.

The identical 139 checks cover fourteen focused scenarios: multiple notes,
multiple books, a selected parent and child, select-all, distinct tag groups,
noncontiguous outline order, later deselection, later replacement selection,
one note, cancellation, missing URL, retired owner, no selection, and the original
file-write failure branch. The native application has no foreground window
before or after the fixture. No OS dialog is mounted.

Symbol generation and runtime diagnostics are empty. Both compiles retain the
same test-only weak-variable style warning for the weak observation of owner
deallocation; both exit zero. The raw warnings are preserved (884/885 bytes,
with the different phase path accounting for the length difference). No
production warning was introduced, and the harness was not changed to silence
the warning between phases.

## Qualification

Sixteen immutable input paths are retained per phase. Only the allocated Share
source differs; the other fifteen hashes match. All twelve original source or
resource inputs in the baseline match the exact base Git objects. Every
candidate input matches the committed worktree bytes. Both runs execute the
same 139 unique named checks. Only saveRTFToFile changes among six extracted
original members.

The compiler binary SHA256 is
84b410d8143298f90ab0b721d488dab90e2fdbf23577ae6186162832a1155cb7.
Toolchain, OS, SDK, target, compiler invocation and job count match between
phases. Both admission and terminal process receipts are retained; no own
compiler or runtime remains. Original idle endurance/listener jobs were
preserved. These executions did not reserve or duplicate an App build pipeline.

Compiled in full:

- AnnotationRTFExporter.swift, Annotation.swift and AnnotationNode.swift.
- Annotation+LibraryResolution.swift and LibraryBackendModels.swift.
- Date+Formatting.swift and PlatformColor+Hex.swift.
- Actual generated symbols from the unchanged original Annotation.xcstrings.

The runner extracts these members byte-for-byte into declared class shells:

- Share: selectedOrEffectiveNodes and saveRTFToFile.
- Protected original AnnotationMenu: exportToRTF(nodes:).
- Original outline data source: child count, expandability and child lookup.

The actual AppKit NSOutlineView performs native selection and parent lookup.
The full original exporter creates RTF with AppKit, and AppKit decodes the
result. Real Foundation writes occur only in the caller-owned temporary output
directory. The class shell provides in-memory root nodes; it does not replace
the original extracted outline mapping or any selection/export algorithm.

ComponentBoundaries.swift controls only the unmounted save dialog's completion
and destination, plus the alert/logging ports needed by the original action.
MetadataBoundaries.swift supplies the same explicit read-only library/registry
metadata seam used by the earlier original exporter proof. Unrelated repository
ports terminate if called. The original resolver body runs; no database or
persistent registry is opened.

The result therefore establishes the original save-action component's selection,
snapshot and callback behavior. It is not acceptance of the complete mounted
AnnotationsVC, a real NSSavePanel journey, physical device, full App, OS sharing,
three-editor lifecycle, database, import, SDK or release pipeline. The existing
32-case title/Unicode proof is retained with its original source attribution and
was not rerun. Unavailable AnnotationImportSafety and its underlying database
operation were not attempted.

## Evidence and ownership

PAIR-COMPARISON.json binds the source, all actual inputs, generated members,
compiler and raw rows. PRODUCTION-DELTA.json binds the exact whole-file inverse.
The receipts directory retains the complete paired inputs, manifest, results,
raw diagnostics, generated source, actual RTF outputs and admission/terminal
records. The runner rejects missing/invalid rows, duplicate names, inconsistent
counts and nonzero compilation/runtime exits.

DIFF-CHECK.json records the clean product whitespace check and formatting
diagnostics from the complete staged proof. Native generated-symbol comment
spaces, compiler-driver trailing spaces and the blank EOF line in the executed
metadata fixture remain verbatim. They were not normalized after execution.

Fresh ownership was checked at 08:55:26 UTC across 180 actual repositories and
common worktrees: 170 clean scoped paths plus ten retained known object/index/
absence states. All 24 physical Share copies matched the original blob; no
repository cwd process was observed. Both peer lanes explicitly cleared this
file. Root refreshed G4/R5/Heartbeat and read the full source at 09:06 before
allocation. Occupied original editor/Menu files remained excluded.

Asana claim: 1221161196090081 under UD-G4 1221057624104943.
Branch: otz/completion-annotation-rtf-selection-20261204.
Conversation: conv-29cba681280745669204bb615df8dbb9.

GCP evidence:
 /mnt/development/projects/evidence/otz-completion-annotation-rtf-selection-29cba681
Native namespace:
 /Users/m1/validation/otz-completion-annotation-rtf-selection-29cba681

## Reproduce this component

On macOS, use the actual Xcode toolchain and an unused caller-owned output path:

~~~sh
python3 Tests/AnnotationRTFSelection/run.py \
  --source-root /absolute/path/to/checkout \
  --out /absolute/path/to/new/rtf-selection-proof \
  --label candidate
~~~

For the baseline, use the same test files against the immutable base source.
The output path must not already exist. No package resolution, shared cache,
production data, foreground window or OS dialog is used. Broader native and
project acceptance gates remain with their original owners.
