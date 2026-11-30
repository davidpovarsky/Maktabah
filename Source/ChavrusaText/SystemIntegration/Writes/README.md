# Original user-data writes from native system surfaces

## Scope and ownership before editing

Worktree `Maktabah-system-notes-20261130`, branch
`codex/system-notes-20261130`, base `51b3e903c48c129474179443ce9d4ba7dbc2cbf3`
(product base `914ac2e359a9430999638235dc99e74f4fd951ff`). Pinned maintained
upstream `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`.

| Path | Ownership | Necessary seam | Verification |
| --- | --- | --- | --- |
| `Source/ChavrusaText/SystemIntegration/Writes/**` | DOWNSTREAM_OWNED | Native mutation adapters, shared-location owner and original editor host | Focused migration/transaction tests; real extension acceptance |
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionUserDataMutation.swift` | DOWNSTREAM_OWNED | Trusted typed commands/receipts and original-store port | Portable Core tests |
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionUserDataMutationRunner.swift` | DOWNSTREAM_OWNED | Same injected backend/resolver/clock; synchronous final commit guard | Portable Core tests |
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionExecutor.swift` | DOWNSTREAM_OWNED | Typed original-store entry and separately committed native invocation retirement; generic mutation rejection stays | Core regression tests |
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Policy/ActionExecutionContext.swift` | DOWNSTREAM_OWNED | Explicit trusted `userDataWrite` scope | Core authorization tests |
| `Source/LibraryBackend/QualifiedLocatorStore.swift` | DOWNSTREAM_OWNED | Same canonical favorites/history file; serialize reload/mutate/persist across processes | Concurrent writer and reload tests |
| `Source/LibraryBackend/LegacyIdentityRegistry.swift` | DOWNSTREAM_OWNED | Preserve and share original negative IDs; no per-extension allocator | Migration/collision/replay tests |
| `Source/Core/Configuration/AppConfig.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Canonical folder injection; shared maintenance guard for original iCloud folder migration | Existing settings/launch behavior + migration tests |
| `Source/Core/Configuration/SettingsActions.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Original folder change holds the same maintenance owner; busy is recoverable | Open-reader folder-change refusal |
| `Source/Core/Database/SQLiteDatabase.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Optional retained file lifetime, default nil; captured DB keeps lease until close | Original SQLite acceptance + lease tests |
| `Source/Features/Annotations/Database/AnnotationRepository.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Throwing extension-safe connect; retained shared file lease; captured original insertion in the same transaction | Original annotation transactions and disconnect tests |
| `Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift` | SHARED_INTEGRATION_SEAM / original presentation | Optional async Save/Cancel callbacks; extension-only exclusion of app scene/rich-document tools | Actual editor extension SDK gate; integrated hosted UI acceptance |
| `Source/Features/Bookmarks/Database/ResultsHandler.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Retained lease on the original SearchResults connection | No saved-search semantics/schema change |
| `Source/Features/History/Database/HistoryDatabaseManager.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Retained lease; drain and close before original folder migration | No history semantics/schema change |

The root integrator owns app startup/activation hooks, PBX, entitlements, new
extension targets, localization and the full Share host. No original reader or
note editor is copied. The mutation layer uses `MAKTABAH_EXTENSION` only where the
compiler identifies app-only calls; the full application's behavior stays intact.

## Contracts

The generic wire executor continues rejecting all `mutatesUserData` actions and
risk tiers >= 3. `notes.prepareDraft` remains an unsaved UI draft. New system
actions use a separate trusted typed method on the same `ActionExecutor`, with an
explicit `userDataWrite` scope restricted to native app/Shortcuts origins. The
original state object, resolver and synchronous source guard remain authoritative.

Preparation may load source, register original source identities and capture the
canonical storage connection. It may not persist notes or favorites. The original store commits synchronously after a
final source/cancellation/deadline check inside its transaction. A successful
commit is not relabeled as cancelled because cancellation arrives afterwards.
Request replay is recorded atomically with the original note row. Generic MCP,
AI, guide, URL and future package-write commands gain no mutation authority.

Notes are original `Annotation` rows through `AnnotationStore` /
`AnnotationRepository`, retaining tags, range mapping, canonical locator, original
CloudKit pending records and editor policy. The original `iOSAnnotationEditorSheet`
owns Save/Cancel in the Share extension. Favorites use the original
`QualifiedLocatorStore.setFavorite` owner; saved search results are a different
feature and are not rewritten to imitate bookmarks.

## Storage invariants

- Main app and extensions resolve one published canonical user-data location.
- Preserve `Annotations.sqlite`, `SearchResults.sqlite`, `History.sqlite` and all
  associated WAL/SHM files together. Never move a live database connection.
- A read lease lives as long as the actual `SQLiteDatabase` object, including
  captured old connections. Folder maintenance needs an exclusive lease and
  returns a recoverable busy error while an extension retains a connection.
- Initial migration is resumable; unavailable source, conflict and failed moves
  preserve all recoverable files. Extensions never invent empty private stores.
- Existing negative IDs are imported without reallocation. Cross-process lookup
  and allocation use one durable authority. User-data/profile/source identity is
  captured before asynchronous work and validated at the original commit.
- After an external write, the app reloads through original owners/events. No
  parallel in-memory note or bookmark index is created.

Storage migration is committed separately from new App Intents and editor entry.
Compilation alone does not establish full extension, physical-device or
TestFlight acceptance; those gates require evidence from the integrated build.

## Identity error propagation

Durable shared allocation can fail (busy storage, unavailable folder or a
conflicting preserved legacy map). These exact integration consumers propagate
the error through existing reader/search/TOC error handling, or refuse native
navigation without inventing a numeric ID:

- `Source/LibraryBackend/MaktabahBackendAdapter.swift`
- `Source/Features/Reader/ViewModel/BookTOCViewModel.swift`
- `Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift` (one `try`)
- `Source/Features/Search/ViewModel/Extensions/Search+Execution.swift` (two `try`s)
- `Source/ZayitSearch/ZayitSearchReaderNavigationAdapter.swift`
- `Source/ZayitSearch/UnifiedSearchSessionController.swift`
- `Source/Otzaria/Reading/iOSNavigationManager+OtzariaLinkedSource.swift`
- `Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift`
- `Source/LibraryBackend/SharedTorahDataDiagnosticRunner.swift`
- `Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotationActions.swift`

The integrator owns the identical guarded diagnostic allocation in
`Source/UI/iOS/Views/iOSMainView.swift`. The adapter changes do not replace any
upstream provider, renderer, resolver, history policy or original transaction.

The live `git ls-tree` ownership check against the pinned upstream confirms
`SQLiteDatabase`, `AppConfig`, `SettingsActions`, `AnnotationRepository`,
`AnnotationStore`, `ResultsHandler`, `HistoryDatabaseManager`, `BookTOCViewModel`,
`Reader+Content` and `Search+Execution` are upstream-owned files with existing
downstream seams. The storage checkpoint changes the lease/location seam and
necessary error propagation. R5 additionally exposes captured original insertion
and the original editor's optional async save. Their original models, tables,
queries and presentation stay authoritative. `LegacyIdentityRegistry` and `QualifiedLocatorStore` are absent
from that upstream tree and are downstream-owned. The verified merge base is
`a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.


## Native write entry points and target membership

The R5 product adds three background-only App Intents, restricted to the native
App Intents extension: `AddMaktabahNoteIntent`,
`SetMaktabahPassageFavoriteIntent`, and `SetMaktabahBookFavoriteIntent`. They reuse
the existing R2 book/passage entities and the exact retained original background
executor. The generic action catalog and read-only BackgroundActionSession do
not gain write authority. Each attempt has a fresh correlation; the durable
request UUID belongs to the original store's replay metadata. Both success and
failure retire the native invocation only after its owned worker has finished.

Compile all four `Integration/*.swift` files in the main app, App Intents and
Share targets together with the existing shared storage files. Compile
`Intents/MaktabahUserDataIntents.swift` in the same App Intents metadata closure
as the original R2 native intents. Compile
`Presentation/MaktabahCompactNoteEditor.swift` and the original
`Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift` in app and Share;
the pure value declarations remain in `AnnotationValueModels.swift`.
The new portable Core files are discovered by the existing Swift package.
Quick Look and the read-only Action target do not need the write service/editor.
The integrator owns exact PBX/source closure and the extension host entry point.

`MaktabahBackgroundUserDataService.shared` is a main-actor owner with these
native interfaces:

```swift
prepareNote(at: TextLocator, note: String? = nil,
            selectedText: String? = nil, selectedRange: NSRange? = nil,
            textMode: LibraryReaderTextMode = .source,
            requestID: UUID = UUID()) async throws -> MaktabahBackgroundNoteDraft
saveNote(_: Annotation, draft: MaktabahBackgroundNoteDraft)
    async throws -> ActionUserDataMutationReceipt
createNote(at: ActionTextRef, note: String, selectedText: String? = nil,
           requestID: UUID = UUID()) async throws -> ActionUserDataMutationReceipt
setFavorite(_: Bool, at: ActionTextRef, requestID: UUID = UUID())
    async throws -> ActionUserDataMutationReceipt
```

The Share host supplies the same `textMode` and exact UTF16 range as the original
compact reader. The factory uses the original LibraryPresentationPolicy,
LibraryStudyTextRanges direction projection and AnnotationCoordinator. A
text-only selection must be a unique byte-exact occurrence, including overlapping
matches; stale source, changed identity, changed selection or changed storage
publication refuses the save. The editor may change only note, style and tags.
Book favorites validate the original work without loading a whole work as text.

`MaktabahCompactNoteEditor(draft:onSaved:onCancel:)` hosts the original editor.
Its new optional async Save callback leaves existing sync callers unchanged.
All Save paths and editable fields become busy until the original transaction
returns. The original error alert retains the draft on failure. Explicit Cancel
uses the host callback; disappearance only cancels unfinished preparation and
must not announce a false cancellation after a durable COMMIT. The receipt is
returned even if cancellation arrives after COMMIT. The native editor does not
copy the app's form, color controls, tags control or text view. Extension-only
compile guards exclude scene controls, Mini Apps and the expanded rich-body
editor (these new drafts have no existing rich document).

The note transaction adds only `system_note_requests_v1` to the original
Annotations.sqlite. Original annotation row, tags, pending CloudKit queue and
identity alias commit atomically with its receipt. Replay does not overwrite a
later user edit or resurrect a deleted note. Favorites retain the original
QualifiedLocatorStore JSON/schema and use its original cross-process mutation.
The app refreshes through the original AnnotationStore notification/reload.

## Localization keys

All new resources use table `SystemIntegration`. Integrate the following keys
into the central en/he/ar/id catalog; original editor resources keep their
existing catalogs.

- `Add a Passage Note`
- `Save a passage note without opening the app.`
- `Passage`
- `Note`
- `Selected Text`
- `Saved the note.`
- `Set Passage Favorite`
- `Add or remove a passage in favorites without opening the app.`
- `Favorite`
- `Added to favorites.`
- `Removed from favorites.`
- `Set Book Favorite`
- `Add or remove a book in favorites without opening the app.`
- `Book`
- `Saving Note`
- `Choose an available passage before saving a note.`
- `This text occurs more than once. Select a longer passage and try again.`
- `The passage changed. Reopen its preview before saving.`
- `Enter a note of up to 64 KB.`
- `The note style or tags are not valid. Review them and try again.`
- `This request already saved different content. Start a new save.`

## Verification boundaries

The separate storage checkpoint has 15 actual Swift/SQLite acceptance groups,
including multiple processes, plus low-level extension SDK qualification. The
independent native invocation retirement checkpoint has the complete 241-test
pre-write Core suite; R2 separately verifies 300 reads on one retained executor.
The final R5 receipt records the combined actual Core suite.

`run_note_commits.py` compiles the actual original repository, SQLite, shared
lifetime, sync pending owner, identity aliases and the new note transaction. It
runs 10 groups including original default save, atomic receipt, replay, later
edit/deletion preservation, conflict, rollback at both guards, SQLite abort,
retired connection and cold child process replay. The environment is redirected
to an owned temporary directory; no real App Group or user database is opened.
Unrelated rich-body/tag projection and display helpers are explicit unused
boundaries. This is original-store component acceptance, not provider/UI proof.

`run_native_write_sdk.py` compiles the actual original note editor, shared theme,
paragraph helper, repository/storage and all new write sources with Swift 6,
iOS 27 SDK and `-application-extension -D MAKTABAH_EXTENSION`. Original provider,
preferences, generated catalog/assets and unrelated search/rich-body owners
are compile-only declarations that trap if executed. It records every actual
input SHA256 and refuses an input change during the gate. A preexisting KVC
actor-isolation warning in the original UITextView remains. This gate does not
establish original provider cold launch, resource packaging, App Intents metadata
extraction, hosted editor interaction, complete extension linking, device
behavior, or TestFlight delivery. Those require the integrated original targets.

## Integrated original extension closure

The actual MaktabahShare target uses MaktabahSaveShareViewController, the same
compact catalog/search/reader views as Action, and MaktabahCompactNoteEditor.
Its confirmation action prepares an unsaved original note, then the original
editor owns fields, validation and asynchronous Save. A successful original
transaction completes the Share request. Adding the current passage to the
original favorites also completes only after the original store returns.
The host never activates an application window. External text/URL prefills the
note intact; the original save limit remains recoverable in the editor.

Raw selection coordinates from LibraryStudyTextBlock are validated against the
same current source/mode. The original DirectionalProjection is applied to the
prefix and selected slice, preserving occurrence identity without a text search.
The resulting UTF16 range and text are passed together to the original draft
factory. The selected reader mode is captured and cannot silently change.

The app retains the original note title DAO in Annotation+BookTitles.swift.
The original plain-write policy moves into AnnotationLocalEditorStoragePolicy;
the rich editor delegates to this same implementation and namespace.
The original AnnotationOriginalTagBodyProjection and pure Array.chunked
implementation are extracted with their original bodies. Original target
memberships are inherited from their original files. The extension does not
compile an alternate repository, renderer, annotation coordinator or cache.

AnnotationStore remains the original local owner; only application CloudKit
transport calls are excluded under MAKTABAH_EXTENSION. Its original repository
still atomically maintains pending sync. Original native rich-editor SDK
lifetimes remain application-only; the identical SQLite lifetime is used in
extensions. The integrated SQL and SDK gates compile the actual extracted
policies, replacing the previous explicit unexecuted policy declarations.

The generator assembles four system targets with API-only checks, original
provider Pods, exact App Groups and separate distribution profile keys.
The app exposes ten configured shortcuts. The central catalog and extension
names include en/he/ar/id. Presentation defaults also mirror the two original
recent annotation-color preferences without publishing extension settings back.

Project assembly, source checks and previous component receipts are not full
native acceptance. The integrated Share still requires native linking, actual
hosted editor interaction, cold process/provider and original app reload checks,
signed-device behavior, and a processed TestFlight upload.

## Exact display-to-draft identity

The callback source must match the current displayed model byte-for-byte;
Swift's canonically equivalent String equality is insufficient for UTF16 ranges.
Preparation captures the SHA256 of the entire original projected document and
requires the returned draft digest to match before presenting the original
editor. A provider update cannot silently adopt another occurrence whose
selected text happens to be equal.
