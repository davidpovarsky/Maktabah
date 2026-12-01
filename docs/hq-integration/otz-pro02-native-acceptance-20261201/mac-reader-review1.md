# Independent original macOS Reader review — snapshot 1

## Result

Source review of the sealed six-file snapshot is complete. The snapshot has concrete pending/error, retained-action, cancellation and original caller gaps listed below; it is not an accepted native build or UI result. The reader owner is preparing a successor while preserving this snapshot. This review made no product edits and ran no build, native job, old test suite or corpus check.

Base: 9ab9261f5f145eec7f1c510fa74e9076f766ca3d. Retained source manifest SHA256 f31610442b8f91edc245708de8e71f9dda8ddb6acdb971a03e7d850d5116f1d8. Retained patch SHA256 863c0e14cebff47c8691d80862af4f72569c95243f93ea460af78d41b243b9ba. Each product file was reconstructed in memory from the base and retained patch, and its exact byte count/hash matched the manifest. Live in-progress successor files were not treated as the frozen snapshot.

| Original product path | Reviewed SHA256 |
| --- | --- |
| Source/Features/Search/macOS/OptionSearchVC.swift | 1980c02d174f4e2b6a6e3286d6c8b528eec9b1bd5d147f08f5bdf7a73dde6bc7 |
| Source/Features/Reader/macOS/IbarotTextVC.swift | 0c9b089d7549e398f4e66576db22e60bdb2756a4cb944b4fa6cfffa8b9494fcb |
| Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift | 18370ba16f7a0fda9615b3c17fd17e8ddc213bbfe6173d6722287151caabfa3c |
| Source/UI/macOS/TextView/IbarotTextView.swift | dc5144ce1c926b325867a114b30f540737d916dd398aef1217a41acde02164b8 |
| Source/Features/Reader/ViewModel/ReaderViewModel.swift | 3dc1669b3e1c3380ab01c4c302ada16924fa58e9b3472043157d08b2ab3288ca |
| Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift | 4cb36f00cbe971187a74177e9967d55a1e93c5f721e1a21702d3f4ca70cad371 |

All original caller/dependency pins, receipt hashes and exact scope are in mac-reader-review1.json.

## Findings requiring the successor

### R1-F1 — old native content remains actionable during the new pending/error identity

The new backend route changes the selected book/edition/destination before its asynchronous load finishes. The original Reader+Content catch updates contentText/state and invalidates the request, but does not emit the original onError callback or a replacement native payload. IbarotTextVC binds onError to the original alert; it has no equivalent error-state observer. Thus B may be selected while A's attributed text, selection and currentRenderResult remain visible.

This also reaches the real annotation sink: IbarotTextView.applyAnnotations maps the old native selection and calls onAddAnnotation; IbarotTextVC passes that source text to ReaderViewModel.addAnnotation, which derives book/content/locator from the newly current model. The pending/error transition must retire native old authority, and the exact caught Error must reach the original error surface while its request remains valid. The reader owner is repairing both original backend load entry/catch paths, with revalidation after callbacks.

### R1-F2 — within-book search popover loses the typed result

Original Source/Features/Search/macOS/OptionSearchPopover.swift creates its own OptionSearchVC and sets only onSelectedItem. The new exact-edition route in OptionSearchVC.didSelectItem requires itemDelegate to be IbarotTextVC. The popover therefore falls back to the numeric content id, and same-section edition B can highlight the existing A body.

The minimal original wiring is itemDelegate = reader and onSelectedItem = nil for an IbarotTextVC, retaining the original numeric closure for other delegates. This avoids duplicate delivery. Original onCleanUp owns popover dismissal; onSelectedItem does not close it. Root reserved this seventh path and the reader owner is implementing the wiring.

### R1-F3 — clearing the body does not retire retained annotation actions

Original IbarotTextView retains annotation objects in NoteMenuItemContext, IDs in delete menu items, and an Annotation inside presentAnnotationEditor. The editor's onSave/onDelete closures directly call AnnotationStore.shared. None carries the original native publication/edition/render/range owner. insertRemovedLinks also schedules a main.async restoration using only textStorage identity and range length, so old A link attributes can be restored onto a sufficiently long B body. clicked(onLink:at:) similarly schedules a later editor opening and must retain the originating owner.

The consumer repair must capture actual authority when the menu/draft/link action is created, and validate it at the delayed operation; sampling the later current publication would bless a different edition, including A→B→A with equal bytes. Original macOS editor Save/Delete callbacks are Void and unconditionally dismiss afterward. Returning early inside the reader callback would reject persistence but still discard the open draft. The exact R2 cc045dd18f56b5095fdaf9f492e0cfe8aafaa464 editor is byte-identical to the inherited original: 7,049 bytes, SHA256 874a983fa134b3956684d67625db3c77967a55a8ea9ac401fe9100d930d34635.

The separate mac-reader-annotation-editor-preflight-proposal.diff/.md contains only a reviewable opt-in validation proposal. No original editor or shared store was edited. Root is coordinating its owner. A refusal must preserve the unsaved draft/window.

### R1-F4 — cancellation before the completion handler leaves the owned provider task running

didSelectBackendResult.onCancel and cancelPendingBackendPresentation invalidate the invocation before the cancelled presentation task reaches its defer. MacReaderContentLoad.cancel chooses backendLoadTask only if that invocation remains current. If cancellation happens while waitForSearchLayoutSettle is suspended, completeMacBackendContent's task cancellation handler has not yet been entered, and the defer cannot find authority to cancel the actual provider task. Publication is still correctly fenced; network/processing cancellation is incomplete.

The reader owner plans to retain the direct section task before the outer wait, and capture/cancel only the currently owned task before invalidation at MainActor cancellation sites. A newer replacement B task must never be cancelled by old A cleanup. The current portable layout carrier is an empty method, so its 22 controls do not exercise this phase.

### R1-F5 — older queued native helpers still serve backend annotation and TOC callers

IbarotTextView.highlightAndScrollToAnns, highlightAndScrollToText, scrollToTOC and scrollTo preserve unqualified MainActor.run mutations. Checks before awaiting MainActor do not guard the eventual closure. An A operation can pass the first check, be cancelled by B, then mutate the B view. The source still has actual backend consumers in IbarotTextVC.openAnnotation and sidebar didSelectItem.

Backend uses need creation-time original publication ownership checked inside each queued mutation, while preserving legacy behavior. Desired pending B annotation/TOC navigation must wait for B's actual original render completion; silently dropping that action is a refusal guarantee, not proof of correct positive navigation. This finding was sent to the reader and root for the successor.

## Reviewed strengths and scope

The typed search/restore path retains the original invocation and issued token. MacReaderContentPublication binds reader identity, book object, backend generation, selected and loaded version, loaded content token, destination, section locator and exact source bytes. Equal content bytes or equal numeric IDs alone do not renew its authority.

The new native render receipt holds the actual Task returned by the original SerialTaskQueue. The new presentation path awaits that task and checks the retained original publication before selection, query highlights, find scrolling and saved scroll restoration. It accepts valid UTF16 location zero and uses subtraction-based bounds checks before accessing a stored selection or mapped focus range. Focus mapping uses the actual original renderer mapping. These source properties still require real AppKit runtime evidence.

The original synchronous legacy ReaderViewModel.restore body remains unchanged. Removing the duplicate connectBookWithBundleFallback definition from Reader+Content does not remove the existing original implementation in Reader+macOS.

## Portable evidence boundary

The retained candidate2-job.stdout reports compile exit 0, run exit 0 and 22/22 controls, with empty job stderr. The source/input receipt hashes are retained in the JSON alongside this report. Those controls cover original route/state methods, resolver handoff, request ownership, equal-text edition changes, cancellation inside the completion wait, failure refusal, two reader instances and synchronous legacy restoration.

NativeSinkBoundary.restoreBackendPresentation merely assigns publication text/query and returns true. CarrierHooks.waitForSearchLayoutSettle is empty. Therefore the controls are not a real NSTextView/ArabicTextRenderer/SerialTaskQueue apply, real focus/viewport, native action callback or native error presentation result. No retained controls were rerun for this review.

## Separate XCTest source validation

Root reported the actual reconstructed 37-file Apple XCTest SDK typecheck PASS: job 4602039b70b2, 81.664899875 seconds, exit 0, errors 0, 1,599 primary warning lines / 3,198 textual warning occurrences, RESULT SHA256 9dc5e7d310d8d416b8bdd3390dbcfb5e2fd8451a63da4ec08e702ab16df49685. Root owns the raw receipt and execution. This validates the authored XCTest source closure; it is not execution of the two new original-app UI selectors. Those remain AUTHORED_NATIVE_NOT_RUN, and target glyph viewport remains NOT_PROVEN.
