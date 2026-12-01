# PRO-03 original-editor host integration

## Ownership and source

- Task: unified editor selection, Otzaria host preferences and draft handoff.
- Base: cfda7f576b19c4507597c1bd48f36747b3627e81.
- Branch: otzaria/pro03-unified-editors-20261201.
- Live upstream main/HEAD observed 2026-12-01: 4203de5fd77beb119e5826e039be1a61325f7be0.
- Merge base with upstream: a0ed0df908a6cb38bc459d4baaeb400f447b2fc4.
- The independent R6 head 119da35656b330d98c171520fcd3212cc034c20a is not a
  descendant of this canonical base. Its edits remain with the system-integration
  owner; no system branch, build workspace or native job is changed here.

| File or path | Ownership | Purpose and narrow alternative |
| --- | --- | --- |
| Source/ChavrusaText/Annotations/UnifiedEditors | Downstream; absent from upstream | Preferences, factory registration, native chooser and async draft handoff live outside upstream UI. |
| Source/Features/Setting/SettingsView.swift | Upstream-owned, present at pinned upstream | One row-composition hook in the existing annotation Section; a Swift extension cannot add rows to its private Section. |
| Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift | Upstream-owned, present at pinned upstream | One argument selects the downstream chooser outside extensions. The existing saved-draft validator and root-owned presentation remain. No replacement text editor or Save implementation. |
| Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift | Downstream | Default-true showsOpenButton preserves existing callers. When false, it supplies the inspected snapshot and existing presentOwned callback to the native chooser, hiding only the duplicated Open action. All saved-draft checks and share/sync/cloud controls remain. |
| Tests/HQ/unified-editors | Downstream | Compiles the actual host policy source and exercises persisted preferences and asynchronous cancellation/failure behavior. |
| docs/unified-documents/PRO03_EDITOR_HOST.md | Downstream | Source/provenance, exact scope and remaining gates. |

No upstream synchronization is performed. Revert these feature changes to remove
the new preference UI; original annotation records, CloudKit identifiers, SQLite
schema, exchange history and outbox are never migrated by these changes.

The follow-up adds one next-opening preference menu to the existing expanded
host toolbar and one scope-provider method on its presentation. That method
uses the original captured source.requireCurrent(), profileID and annotationUUID.
The action only changes a UserDefaults preference. Save, Close, discard and
native capture methods remain unchanged. This makes the ordinary share/receive
controls reachable again after a user selected automatic Pinkha opening.

## What is implemented

AnnotationEditorPreferences stores a versioned presentation preference in
UserDefaults. Resolution is document override, document type, then application
default. A document override uses an existing stable document identifier plus the
actual profile UUID. A title, book name, local SQL row number or new random
replacement document identifier is not used. Unknown preference schema bytes are
kept untouched, and changing a preference cannot select a storage backend.
Settings exposes plain, Markdown, AsciiDoc and rich preferences. The original
annotation host recognizes saved Notebook Markdown/AsciiDoc source formats;
other shared document classification remains a Unified Documents SDK gate.

The native chooser is additive to the original annotation sheet. It uses the
real AnnotationOriginalEditorProductionView through a concrete factory for the
already-integrated Pinkha editor. Its existing source observation, original SDK
controller, native write barrier, SQLite/CAS transaction and CloudKit publication
remain the owners. Saved-note defaults can open that original editor directly.
The chooser uses the already inspected revision and database witness and captures
the real scene/profile mapping. A callback cannot rebind itself to a later
account. Presentation passes through the original child owner, preserving its
linked-sync suppression and reinspection after close. A manual choice marks the
automatic-open attempt before publishing its preference, avoiding a second open.
Both selection and reset recheck the captured owner. An initially unavailable
owner remains fail-closed with a localized instruction to close/reopen the note;
it never adopts a different profile silently.
Unsaved or dirty quick-editor changes continue to fail the existing
AnnotationOriginalEditorEntryDraft.requireUnchanged check. They are never saved,
discarded or flattened merely to satisfy a preference.

The factory registry has no Notebook substitute and no editor-present Boolean.
The actual NotebookKit factory and original local-CAS adapter are documented in
PRO03_NOTEBOOK_CONSUMER.md and require that pinned module to be linked.
A new original SDK must provide a concrete host factory before its choice is
available. Each factory must declare supported presentation modes. The existing
Pinkha integration currently advertises full-screen iOS only.

AnnotationEditorDraftSwitch is the host-side UI handoff owner, independent of
storage. It requires a nonterminal original-SDK checkpoint, keeps the complete
outgoing export, checks profile/document/account/space identity, waits for the
target's restore receipt and rechecks the source checkpoint before publishing.
Failure, explicit cancellation, task cancellation, a late factory result,
changed source or failed retention all keep the original draft/session. A late
target is retired without replacing the accepted current editor.

These session/factory protocols are adapter requirements, not an additional
document model or storage engine. Opaque payloads belong to the original SDK.
The eventual Unified Documents SDK binding belongs to PRO-02.

## Required SDK contracts and remaining gates

The current Anytype AnnotationOriginalEditorMount.save capture terminally
retires its native editor and then commits through the original local store.
It therefore cannot implement the nonterminal draft checkpoint protocol.
No wrapper here relabels that method or bypasses its saved-row guard.

PRO-01 and PRO-02 must supply exact original SDK modules/products/SHAs with:

1. A completed nonterminal draft flush/checkpoint, or an explicit recoverable
   terminal transfer protocol that retains and restores the source on failure.
2. Complete rich data, unknown blocks, attachments, source metadata and an
   authoritative completed restore/retention receipt.
3. Existing stable document, profile/account/space and expected revision binding,
   including unsaved annotation identity before its first canonical insert.
4. Original controller/view factories for supported sidebar, window and
   full-screen platforms, with close/drain and source invalidation behavior.
5. Shared-store ownership independent of the view. A view switch cannot create a
   separate peer/account, canonical copy or silent migration.
6. Existing source-navigation, external-app link and original Hanlin MiniApps
   integration callbacks.

The handoff coordinator is **not yet wired to live Notebook/Pinkha draft
sessions**. The selector does not claim live three-editor switching, cross-app
storage acceptance, macOS original editor embedding or physical-device success.
Those require the counterpart SDK delivery plus original built-app tests.

## Focused acceptance

Run once on the assigned Apple runner (or a verified compatible Swift host):

    python3 Tests/HQ/unified-editors/run.py --output /exact/new/owned/evidence-directory

The runner refuses an existing evidence directory. It records exact source hashes,
compiler identity, actual exit codes and test output. It exercises:

- Persistence/reopen, note/type/global precedence and different-profile isolation.
- Unknown preference version preservation.
- Complete opaque draft handoff without preview conversion.
- Target failure and failed retention.
- Explicit cancellation, late result, a newer successful switch and task cancellation.
- Changed-source and foreign-profile rejection.
- Refusal of an editor with only destructive/terminal capture.

No Google Swift compiler was present during source preparation. The unchanged
five-file host-policy packet passed once on the assigned Mac: eight scenarios,
25 assertions; receipt SHA-256
2511f59bd9f609b07b7436a14c6e51a3bc4eeedbfb94540c9bfdf1c4b12f8e12.
This does not establish application UI acceptance. Root owns Apple compilation, real
UI/RTL/dark-mode/accessibility checks, application interaction gates and releases.
The final result receipt must be attached before marking focused acceptance PASS.

## UI test contract

The existing expanded-editor Open button is hidden only in the normal original
sheet where the new chooser provides that operation. Debug qualification entry
behavior and other original-entry callers retain their existing defaults.
Existing production tests that tap annotation-expanded-editor-open require an
updated entry step; their prior complete UI results cannot be reused for this
changed interaction. Use annotation-editor-choice, then
annotation-editor-option-pinkha. Qualification tests using
annotation-original-editor-open keep that separate seam unchanged.
The original expanded host/save/close identifiers and source guards remain.

| Control | Accessibility identifier |
| --- | --- |
| Per-note menu | annotation-editor-choice |
| Local / Notebook / Pinkha actions | annotation-editor-option-local / annotation-editor-option-notebook / annotation-editor-option-pinkha |
| Choice refusal/status | annotation-editor-choice-message |
| Global preference | annotation-editor-default |
| Per-type preference | annotation-editor-type-text/plain / annotation-editor-type-text/markdown / annotation-editor-type-text/asciidoc / annotation-editor-type-rich |
| Expanded host next-opening menu | annotation-editor-next-opening |
| Use app default on next opening | annotation-editor-next-default |
| Explicit next-opening editor | annotation-editor-next-local / annotation-editor-next-notebook / annotation-editor-next-pinkha |

Unregistered SDKs, unsaved notes, dirty drafts, unavailable original inspection,
and a changed profile remain disabled for Pinkha as applicable; their native
accessibility hints explain why. The existing production status row remains.

## Built-application acceptance source — NOT_RUN

The following tests have been adapted/added but have not been executed on a
built application by this source worker. Root is the single execution owner.
No prior production UI receipt covers the changed picker/toolbar interaction.

- ProductionAnnotationEditorAcceptanceTests/testOrdinaryEditorSavesSameAnnotationDiscardsDraftAndRecoversAfterTermination
  retains canonical row/UUID/revision/body/source assertions. It inspects the
  actual disabled Pinkha menu option, closes that menu through its original
  local action before typing, opens the real editor, observes automatic next
  opening, resets the preference through the live toolbar while an unsaved
  native fragment remains, and reaches the original share/receive controls.
- UnifiedAnnotationEditorPreferenceAcceptanceTests/testNativeEditorDefaultsAndTypePreferencesPersistAfterRelaunch
  sets native Settings choices, terminates/relaunches with unchanged launch
  arguments/environment and observes the persisted selections in Settings.
- UnifiedAnnotationEditorPreferenceAcceptanceTests/testSavedIdentityRequirementPreservesUnsavedOriginalText
  checks the actually linked Notebook option still cannot bypass the saved UUID
  requirement, then returns to the original local editor and continues the same
  unsaved Hebrew draft.
- UnifiedAnnotationEditorPreferenceAcceptanceTests/testHebrewEditorPreferencesRemainInsideNativeSettings
  checks actual Hebrew Settings controls fit the native window and retains a
  screenshot/UI tree for RTL visual inspection. It does not assert blanket RTL
  or accessibility acceptance merely from a Hebrew launch locale.

All use FaithfulReaderUIBase with .realUI, the original readerDetail route and
Otzaria backend on iPad landscape. None sets a qualification, resume, preference
override or substitute SDK. The new tests need no external account or HID
server. The original production journey retains its existing viewport/container
requirements (FAITHFUL_VIEWPORT_DIRECTORY) and original native SDK dependency.
Its ordinary-choice baseline is app default Otzaria with no rich-type override;
the new persistence test restores its changed defaults through actual UI.
Screenshot/UI-tree attachments use the existing retainNativeEvidence helper.

The remaining scene-invalidation gate must explicitly exercise a menu that was
opened before a profile/source owner changes, then prove reset cannot mutate the
old preference. Read-only review found and guarded that callback; pure policy
tests do not establish native scene-invalidation acceptance.
