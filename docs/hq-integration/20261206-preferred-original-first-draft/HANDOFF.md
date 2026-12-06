# UD-G4 — open the preferred original editor for a new note

The original Notebook factory already provides its first-Save route for an unsaved annotation. The chooser's automatic callback required a saved-document preference scope, so a global or document-type Notebook preference could never reach that route. Its task identity also did not observe the factory becoming available after the quick draft was mounted.

## Product change

Only Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift changes. The existing automatic task now includes the result of the original canChoose check. Its callback uses that same owner/storage/factory/presentation gate before opening. A saved note keeps its exact existing profile/document/editor attempt key. An unsaved note uses a chooser-local attempt key only while annotation.id is nil; this key is never written as a document identity or preference. A successful manual opening marks the same attempt, and a manual Local choice suppresses the pending default for that chooser.

The original Notebook/Pinkha factories, requireCurrentOwner, captureFirstSaveDraft, saved dirty-draft validation, first-Save storage, presentation/abandon and persistent preference schema remain unchanged. The chooser performs no automatic save and creates no Annotation ID or saved-document preference scope. A saved note whose scope cannot be resolved still cannot impersonate an unsaved draft.

## Actual test result

Mac2, original Swift 6/macOS compiler, with the same fixture, driver, case names and 29 assertions:

- baseline01: compile0, runtime1, 13/17 PASS; four demonstrated callback/readiness failures.
- candidate02: compile0, runtime0, 17/17 PASS.
- candidate01: NOT_RUN; original storage admission stopped before source writes or compilation. Its exact receipt is retained.

Cases cover saved Notebook and Pinkha, new-note default and type preference, Local and unavailable Pinkha, draft readiness, owner/source/profile changes while waiting, missing factories, saved dirty drafts, and manual/automatic duplicate suppression. Source and UserDefaults values remain isolated; the original Preferences implementation uses a fresh suite removed at test end.

The test compiles three complete original Foundation units and exact original request/protocol/callback/task-identity bodies extracted without rewriting their implementation. UI rendering, factory construction, workspace event sources and the Annotation carrier are declared fixtures. This is host callback/Preferences acceptance only: no actual NotebookKit/Anytype editor, UIKit mount, SQLite, iPad UI or whole-app acceptance is claimed. The original app caller and Notebook factory were inspected as source evidence; current dependent file hashes are recorded in SOURCE.json.

## Reproduction and preserved proof

Run only when another verification is necessary, from the isolated checkout:

    DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /opt/homebrew/opt/python@3.12/libexec/bin/python3 -B Tests/HQ/unified-editors/preferred_original_editor_opening_controls.py --source . --output /absolute/new/output

Use --source-ref 3e01b81cf8d5af979d1b6999ec43753304788c68 for the original product baseline. The output directory must be new. The executed supervisor used the original mac-storage plan, nonblocking workspace lock, a 512MiB reservation, peer accounting and the unchanged 4GiB OS margin. Both compiler leases are closed.

PAIR.json binds the product, fixture, driver and results. PRODUCT-INVERSE.json reconstructs the entire original product byte-for-byte from the six reviewed replacements. RAW.tar.gz contains both executed binaries, extracted sources, compile/runtime logs, results and supervisor receipts; generated module caches are the only excluded raw trees and remain physically preserved. The failed storage admission remains explicit and is not a product or compiler failure. Core's independent review is source-only and is recorded separately.

This branch is a next-wave handoff; it does not modify the physical release consumer or grant app release acceptance. Root controls intake and the final application gate.
