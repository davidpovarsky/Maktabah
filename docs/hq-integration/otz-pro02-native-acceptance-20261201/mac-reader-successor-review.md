# Independent original macOS Reader successor review

## Outcome and frozen source

The seven-path source review is complete with no further finding in review3. The retained original macOS editor Save/Delete preflight remains open and must be coordinated with its original owner before the complete retained-action requirement can be accepted. Actual AppKit/native UI execution remains a separate pending gate. This report is not a release or UI acceptance.

Review3 manifest: d1416f5f2aa737e1c7acc00b776d4bd1a184c3b1c1bc5a672b79ae5187f4d954 (1,679 bytes). Review3 patch: b55c9d23327ddc080bf25143805eea4e1fa19a5c7d00cb6600df9ba2ec35cfcf (59,498 bytes). Base: 9ab9261f5f145eec7f1c510fa74e9076f766ca3d.

Review2 manifest: 5d77ca5ef7e00275276f481d921a4e9bc8a5d44faac1caf8cb9a10c7af804215. Review2 patch: 353cc9cb27eab4ad1970155ffa7b0258c19ffd323fe024f80ad56d2cfdf1baeb.

All seven review2 and review3 files were reconstructed in memory from their immutable base/patch and matched their byte/hash pins. Review3 changes only IbarotTextView from review2. No product source was edited by this reviewer.

| Review3 product path | Exact SHA256 |
| --- | --- |
| Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift | 5e4a0aec1761fe1370ff2b13140e002709c9eed724cb8ad398400d6eebbe6e55 |
| Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift | 18370ba16f7a0fda9615b3c17fd17e8ddc213bbfe6173d6722287151caabfa3c |
| Source/Features/Reader/ViewModel/ReaderViewModel.swift | 3dc1669b3e1c3380ab01c4c302ada16924fa58e9b3472043157d08b2ab3288ca |
| Source/Features/Reader/macOS/IbarotTextVC.swift | 47f74b3788f6c3230fb5104c87d902be357116b3a01c3d6b2b989be6f3301510 |
| Source/Features/Search/macOS/OptionSearchPopover.swift | 1cf25ba8fee6065ce2e35ec513fa6d53eb68034c45a61e7f3dd8677765021e09 |
| Source/Features/Search/macOS/OptionSearchVC.swift | 1980c02d174f4e2b6a6e3286d6c8b528eec9b1bd5d147f08f5bdf7a73dde6bc7 |
| Source/UI/macOS/TextView/IbarotTextView.swift | e06e3f0952ab6e8f0c48da0f6ed59627c667caca83205a7d07245e503964a128 |

The machine-readable source/evidence map is mac-reader-successor-review.json. The earlier frozen review and its original counterexamples remain in mac-reader-review1.md/.json.

## Resolution of original findings

| Finding | Source review outcome |
| --- | --- |
| Pending/error identity left old native text actionable | Both original backend load entries now emit a clear payload. Original controller binding immediately cancels the native queue and clears the native body. Both actual caught errors call the original onError, with request checks before and after the callback. |
| Within-book popover lost result edition | Existing itemDelegate carries the rich result exactly once; numeric onSelectedItem is nil for the Reader. Other delegate types retain their original numeric closure. Original onCleanUp still closes the popover. |
| Retained native actions and deferred link restoration | Actual publication plus per-render UUID qualify native menu/link/queued actions. Deferred restoration/clicks recheck that original owner. Existing-note and delete items retain their specific target. Each backend color palette carries its own exact original displayed/source range. Editor Save/Delete persistence is still open as described below. |
| Cancellation before layout completion failed to cancel provider task | The controller now captures the actual owned section task and cancels it before invalidating. MainActor cancellation takes the current original invocation's task, preventing old A cleanup from cancelling B. |
| Older queued helpers could mutate a replacement backend view | Their eventual MainActor closures now recheck cancellation and the captured original owner; backend annotation, TOC and numeric result consumers wait for the original publication and actual native render receipt. |

The synchronous legacy restoration body and original engine/provider/renderer/store contracts remain unchanged. There was no expansion into iOS annotation editing or shared persistence.

## Two final review2 findings, corrected in review3

**Add Note exact range.** Review2 retained only the publication owner for Add Note, then read the later selectedRange. It now retains the same AnnotationMenuSelection as the palette and validates both displayed and source ranges before opening a draft. The direct keyboard/current-selection path retains its original invocation behavior.

**Canonical TOC focus priority.** Review2 scrolled to the exact mapped focus, then could overwrite it with localized title matching or a jump to the top. The original SefariaNavigationParser.arrayMapNodes supports alternate/aliyah nodes whose display label is separate from the canonical segment/range reference, and BookTOCViewModel preserves that identity. Review3 executes the title-text fallback only when there is no valid mapped focusRange. The real original focus remains authoritative.

These are source-reviewed fixes, not claims of native runtime execution.

## Explicit open editor boundary

Source/Features/Annotations/macOS/OutlineView/AnnotationEditorVC.swift is still the original 7,049-byte file, SHA256 874a983fa134b3956684d67625db3c77967a55a8ea9ac401fe9100d930d34635, identical in exact R2 cc045dd18f56b5095fdaf9f492e0cfe8aafaa464. Its Void Save/Delete callbacks are followed by unconditional dismissal. The current original presentAnnotationEditor callbacks still write through AnnotationStore.shared and are deliberately unchanged pending owner coordination.

A stale-source guard inside those callbacks alone would silently close the unsaved editor. The proposed optional synchronous validatePersistence gate must run before persistence and dismissal; the Reader consumer must bind the publication/render/range when the draft was created and provide the original error surface on refusal. The exact reviewable proposal is committed in e4c00e7b9730b5ef8db27fbd9c04a7037464c9c3, patch SHA256 f9549216f122bcc51515632a8294b4440400ac188510802c561000f043f84c08. It is a proposal only, not a product edit.

Until that original contract and consumer are integrated and verified, retained editor Save/Delete refusal is not closed.

## Verification and limits

Retained candidate3 receipt reports compile 0 / run 0 / 15 passed / 0 failed. It is focused original route, payload, error and popover evidence with a held native sink.

Retained candidate4 receipt reports compile 0 / run 0 / 25 passed / 0 failed. It now contains the actual original waitForSearchLayoutSettle method and three focused cancellation controls: cancelling the retained section task during that wait, observing cancellation before publication, and preserving the replacement B route after old A cancellation. Exact receipt, input, boundary and method hashes are in the JSON.

Both still use NativeSinkBoundary for NSTextView presentation; the boundary assigns a string/query and returns success. They do not execute the actual ArabicTextRenderer, NSTextStorage, native queue apply, annotation menus/editor, scroll viewport or app window. Review3's only delta is inside the real native TextView; it was inspected, not executed through the portable sink. No old control or corpus test was rerun for this review.

The reader owner is preparing the exact original AppKit closure for root's sole Apple execution lane. This review does not authorize a separate Mac/Simulator job.

Separately, root's 37-file Apple XCTest SDK typecheck PASS is recorded in mac-reader-review1.md/.json. It validates the new native acceptance test source. The original-app UI selectors remain AUTHORED_NATIVE_NOT_RUN and exact target glyph viewport remains NOT_PROVEN.
