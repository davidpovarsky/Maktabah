# Proposed original macOS annotation editor preflight

Status: PROPOSAL_ONLY — no product edit, no build, no native execution. Root must reserve this original file with its editor owners before implementation. The reader owner owns only the macOS consumer integration at this point.

## Exact original contract and compatibility

Original path: Source/Features/Annotations/macOS/OutlineView/AnnotationEditorVC.swift.

The exact R2 Git object cc045dd18f56b5095fdaf9f492e0cfe8aafaa464 and this worktree's inherited file are byte-identical: 7,049 bytes, SHA256 874a983fa134b3956684d67625db3c77967a55a8ea9ac401fe9100d930d34635. The comparison is empty. onSave and onDelete are optional synchronous Void callbacks. saveTapped() calls onSave(updated) and then unconditionally calls dismissEditor(); deleteTapped() does the same. dismissEditor() dismisses the presenter, ends the sheet, or closes the window. These methods contain no confirmation step to move or bypass. A guard-return in the existing reader callback would prevent persistence but still close the unsaved editor.

## Minimal additive API

Add this optional closure to the original editor: var validatePersistence: (() -> Bool)?.

Immediately before each existing Save/Delete callback-or-fallback branch, evaluate: guard validatePersistence?() ?? true else { return }. A missing callback retains every existing caller's behavior. A false result reaches neither the persistence callback/fallback nor dismissEditor(). The original note, color, tags and window remain available. Cancel remains unchanged.

The reader-owned closure must bind the actual immutable native publication, per-render identity, displayed/source UTF16 range and annotation target when the menu/draft is created. It checks that retained identity at the synchronous persistence boundary. It must never renew ownership by sampling the subsequently current publication. On refusal, that consumer uses the existing original error surface and returns false. Existing controller and store APIs remain unchanged.

The proposal leaves the original Save/Delete callback signatures, original data-store operations, dismissal on successful actions, keyboard path through saveTapped(), and legacy callers unchanged. It does not redesign shared iOS annotation editing or persistence. Existing handling of an unrelated store I/O failure is outside this narrow source-owner preflight proposal.

## Reviewable patch

Patch: mac-reader-annotation-editor-preflight-proposal.diff.

Patch bytes: 971; SHA256 f9549216f122bcc51515632a8294b4440400ac188510802c561000f043f84c08.

Applying the proposed textual additions to the sealed preimage would produce 7293 bytes with SHA256 b55b312eb8ff72596afd2d0216cba1560662cdfde03d3f7cc6bc7c99fa8636c7. That candidate exists only in this generated diff, not in the product worktree.

## Required focused verification after coordinated implementation

Review or exercise a still-current draft Save/Delete, stale draft Save/Delete after same-section edition A→B and A→B→A, and the nil-validation legacy path. Stale refusal must perform no store mutation and leave the original draft fields/window intact. The reader's concrete original queued action witness must be captured before the transition; equal body bytes or numeric IDs do not restore authority. These are verification requirements, not executed results.
