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
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionExecutor.swift` | DOWNSTREAM_OWNED | Small typed forwarding method only; generic mutation rejection stays | Core regression tests |
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Policy/ActionExecutionContext.swift` | DOWNSTREAM_OWNED | Explicit trusted `userDataWrite` scope | Core authorization tests |
| `Source/LibraryBackend/QualifiedLocatorStore.swift` | DOWNSTREAM_OWNED | Same canonical favorites/history file; serialize reload/mutate/persist across processes | Concurrent writer and reload tests |
| `Source/LibraryBackend/LegacyIdentityRegistry.swift` | DOWNSTREAM_OWNED | Preserve and share original negative IDs; no per-extension allocator | Migration/collision/replay tests |
| `Source/Core/Configuration/AppConfig.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Canonical folder injection; shared maintenance guard for original iCloud folder migration | Existing settings/launch behavior + migration tests |
| `Source/Core/Configuration/SettingsActions.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Original folder change holds the same maintenance owner; busy is recoverable | Open-reader folder-change refusal |
| `Source/Core/Database/SQLiteDatabase.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Optional retained file lifetime, default nil; captured DB keeps lease until close | Original SQLite acceptance + lease tests |
| `Source/Features/Annotations/Database/AnnotationRepository.swift` | SHARED_INTEGRATION_SEAM / upstream-owned foundation | Throwing extension-safe connect; retained shared file lease | Original annotation transactions and disconnect tests |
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

Preparation may load source and capture the canonical storage connection. It may
not persist notes or favorites. The original store commits synchronously after a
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
downstream seams. Only the lease/location seam and necessary error propagation
are changed here; their original models, tables, queries and presentation stay
authoritative. `LegacyIdentityRegistry` and `QualifiedLocatorStore` are absent
from that upstream tree and are downstream-owned. The verified merge base is
`a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
