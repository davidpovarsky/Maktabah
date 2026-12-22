# Agent guide (fork-owned)

Technical guidance for agents working in this fork. It was moved here from the fork's earlier `CLAUDE.md` and
`AGENTS.md` when those files took the versions on `dev`, and checked against the code on 2026-12-22. Rules and
authorizations are not part of this file; they come from the owner, in `CLAUDE.md` and `AGENTS.md`. Deliberate
fixes and deviations are recorded in `docs/FORK_DECISIONS.md`.

## Build commands

```bash
# macOS (direct/Developer ID version)
xcodebuild build -project Maktabah.xcodeproj -scheme Maktabah-Direct -configuration Debug

# macOS tests (MaktabahTests via the Maktabah-Direct scheme)
xcodebuild test -project Maktabah.xcodeproj -scheme Maktabah-Direct -configuration Debug

# iOS app and unit tests on the simulator. The CocoaPods setup provides React and Expo for Release
# only, so build Release with testability; the original editor framework is a CI-only input.
xcodebuild build-for-testing -workspace Maktabah.xcworkspace -scheme Maktabah-iOSNativeTests \
  -configuration Release -destination "generic/platform=iOS Simulator" \
  ENABLE_TESTABILITY=YES DEBUG_INFORMATION_FORMAT=dwarf MAKTABAH_ORIGINAL_EDITOR_LDFLAGS=
```

Xcode 27.2 builds for the iOS 27.2 simulators. Code style: SwiftFormat with `.swiftformat` at the repository root.

## Architecture

Maktabah is a dual-platform app (macOS + iOS) for browsing the Maktabah Syamilah Islamic text library. It uses SQLite databases (zstd-compressed) downloaded from GitHub Releases, with CloudKit sync for annotations, bookmarks, histories and favorites.

The codebase is organized into three primary layers under `Source/`:

### Project Structure & Layering

- **`Source/Core/`**: Platform-agnostic core business logic, database wrappers, sync, and text processing.
  - `Database/`: Low-level SQLite management (`SQLiteDatabase`, `DatabaseManager`, `BookConnection`, `CoreDatabaseDownloader`, `ZstdDecompressor`, `FtsMigrationManager`).
  - `CloudKit/`: Sync engine & handlers (`CloudKitCoreManager`, `CloudKitSyncManager`, `AnnotationSyncHandler`, `HistorySyncHandler`, `ResultSyncHandler`, `PendingSyncCoordinator`).
  - `SearchEngine/`: High-performance concurrent FTS5 search engine across archives (`SearchEngine`, `SearchWorker`, `SQLiteConnectionPool`, `FtsQueryParser`).
  - `Configuration/`: App configuration, typography, network monitoring, and updates (`AppConfig`, `AppUpdate`, `NetworkMonitor`, `ArabicFont`).
  - `TextProcessing/`: Arabic typography, Harakat handling, and text layout (`ArabicTextRenderer`, `TextViewState`, `ArabicRangeCalculator`).
  - `AppCoordinator/`: App lifecycle, state coordination, and widgets (`AppMode`, `ScreenTimeManager`, `WidgetUpdateCoordinator`).
  - `Models/` & `ViewModels/`: Shared models, notification tokens, and base view model protocols.

- **`Source/Features/`**: Domain-driven feature modules containing MVVM components (ViewModel, Database, Models, Protocols, macOS & iOS views):
  - `Reader/`: Book reading experience (`IbarotTextVC`, `iOSReaderTabView`, `iOSReaderView`, `ReaderViewModel`, `BookPageCache`, `TOC`, `BackgroundColor`).
  - `Library/`: Catalog browsing, book download/update management (`LibraryVC`, `iOSLibraryView`, `LibraryViewModel`, `BookDownloadManager`, `BookUpdateManager`, `Library.xcstrings`).
  - `Annotations/`: Highlight, note, and tag management (`AnnotationsVC`, `iOSAnnotationViewController`, `AnnotationStore`, `AnnotationRepository`, `AnnotationCoordinator`, `AnnotationViewModel`, `Annotation.xcstrings`).
  - `Bookmarks/`: Search results bookmarking and folder hierarchy (`SavedResults`, `iOSSavedResultsView`, `ResultsHandler`, `ResultsViewModel`).
  - `History/`: Reading history tracking (`HistoryDatabaseManager`, `HistoryViewModel`).
  - `Search/`: Multi-database FTS search UI and filtering (`SearchSidebarVC`, `SearchResultsListView`, `SearchViewModel`).
  - `Narrator/`: Hadith narrator / Rijāl analysis (`RowiDataManager`).
  - `Quran/`: Quran browser & Tafsir (`QuranDataManager`).
  - `Setting/`: Preferences, storage mode, CloudKit toggle, and update checks (`SettingsView`, `SettingsViewModel`, `Setting.xcstrings`).
  - `Widget/`: WidgetKit timeline providers and configurations (`Localizable.xcstrings`).

- **`Source/UI/`**: Platform-specific presentation shells, custom controls, and shared UI infrastructure:
  - `macOS/`: AppKit windows, split views, text views, and modals (`SplitVC`, `IbarotTextView`, `MainWindow`, `Toolbar`, XIBs).
  - `iOS/`: SwiftUI presentation entrypoint (`MaktabahApp`, `iOSMainView`, `iPadLayout`, `iPhoneLayout`), UI managers, UIKit bridges (`iOSIbarotTextView`, `BookListViewController`).

- **`Source/Extensions/`**: Cross-platform Foundation, AppKit, and UIKit extensions.

### Database Layer

- **`SQLiteDatabase`**: Thread-safe SQLite wrapper (NSRecursiveLock) via `libsqlite3`. Exposes `fetch()` and `execute()`.
- **`DatabaseManager`**: Singleton managing two connections: `main.sqlite` (book catalog) and `special.sqlite` (authors, abbreviations).
- **`BookConnection`**: Per-book connection to archive SQLite files. Content blobs are LZString-compressed and decompressed on read. Tracks `currentArchiveId` and provides idempotent `connect(archive:force:)`. Tables `b{id}` (content) and `t{id}` (TOC) per archive.
- **`BookDownloadManager`**: Per-book downloader. Metadata is stored in `index.json` hosted on GitHub Releases to locate download links.
- **`CoreDatabaseDownloader`**: Downloads + decompresses (zstd) core DBs from GitHub Releases on initial launch or update.
- **`SearchEngine`**: Engine to search FTS table with multiple concurrent connections via `SQLiteConnectionPool` on `1-20.sqlite` archives. `SearchWorker` caches Unified FTS schema per archive via Mutex.
- Archives live in `~/Library/Application Support/Maktabah/Caches/Archives/` (custom) or bundled.

### Reader Architecture

`IbarotTextVC` (macOS) / `iOSReaderView` (iOS) via `ReaderViewModel` are the central reader controllers. They receive content via `BookConnection.getContent()` → `BookPageCache` → `ArabicTextRenderer` → text view (`IbarotTextView` / `iOSIbarotTextView`). `ArabicRangeCalculator` maps between source text (with diacritics) and displayed text (diacritics stripped/replaced) ranges — critical for annotation positioning.

### Annotations & Bookmarks

- **Annotations**: Stored in a separate SQLite DB at `~/Library/Application Support/Maktabah/annotations_FolderPath/`. `AnnotationStore.shared` and `AnnotationRepository.shared` manage persistence, while `AnnotationCoordinator` handles range conversion (source ↔ display).
- **Bookmarks (Saved Results)**: Managed via `ResultsHandler.shared` in the same directory.
- Both domains are synced to CloudKit custom zones via `CloudKitSyncManager.shared` and their respective sync handlers (`AnnotationSyncHandler`, `ResultSyncHandler`).

### Modular String Catalogs (.xcstrings)

- Localization is partitioned into domain-specific String Catalogs to prevent merge conflicts:
  - `Source/Features/Setting/Setting.xcstrings` — App preferences, sync settings, storage modes (`.Setting.*`)
  - `Source/Features/Library/Models/Library.xcstrings` — Catalog, book downloads, imports, error prompts (`.Library.*`)
  - `Source/Features/Annotations/Models/Annotation.xcstrings` — Annotations, tags, notes, and context menus (`.Annotation.*`)
  - `Source/Features/Widget/Localizable.xcstrings` — Widget timeline localization
  - `Source/Localizable.xcstrings` — Global UI and shared strings

### Key Singletons

- `DatabaseManager.shared` — core/special SQLite
- `AnnotationStore.shared` / `AnnotationRepository.shared` — annotations data access & caching
- `ResultsHandler.shared` — bookmarks / saved search results data access
- `BookPageCache.shared` — LRU cache for `BookContent`
- `CloudKitSyncManager.shared` — CloudKit sync coordination
- `AppConfig` — path resolution, UserDefaults keys, release URLs
- `TextViewState.shared` — reader font/size/color/harakat settings
- `HistoryViewModel.shared` / `HistoryDatabaseManager.shared` — reading history
- `ScreenTimeManager.shared` / `WidgetUpdateCoordinator.shared` — app lifecycle, screen time metrics, and WidgetKit updates

### Dependencies (Swift packages)

- SQLite.swift — SQLite wrapper
- facebook/zstd, pinned to 1.6.0 — Zstandard decompression (core DBs)
- Sparkle, pinned to 2.10.1 — macOS auto-updates (Maktabah-Direct scheme only)
- Fork packages: TorahInspectorKit (pinned in five places, see `docs/FORK_DECISIONS.md`), the private
  iTorahDiagnosticsKit, and the submodules `Vendor/HanlinSDK` and `Vendor/NotebookEditorSDK`.

## Execution, validation and reporting

Resolve routine choices from the current code and requested result.

Start each long-running operation once, record its command/run identifier, and use one bounded completion watcher. Continue independent authorized work while it runs. On completion, inspect its final metadata and retrieve the logs/artifacts needed to establish the result or diagnose a failure.

Before a build or test, identify the affected product paths and their required acceptance coverage. Reuse authentic passing evidence only where the exact relevant source, assertions, fixtures, runtime, platform and acceptance contract allow it. Reexecute failed, missing, affected or uncertain cases. Keep actual execution, verified reuse, failure, not-run and blocked states distinct.

Prefer focused searches, changed-file reads and bounded diagnostic excerpts. Preserve source and artifact provenance, avoid exposing private credentials or raw request content, and keep notes concise enough for the next session to use.

Complete the requested Definition of Done. Investigate concrete failures and dependencies until resolved; do not add unrelated refactors or replace original acceptance paths with synthetic substitutes.

Share meaningful progress, newly verified results and remaining uncertainty. Update Asana after completed tasks or acceptance milestones and read updates back. Successful source parsing or compilation is separate from real application, provider, native UI and physical-device acceptance.

## Upstream integrity and evidence

Read docs/architecture/UPSTREAM_INTEGRITY_POLICY.md for the architectural context. Preserve Maktabah's original interface and Otzaria's isolated engines/adapters, use the smallest necessary integration hooks, and verify runtime behavior as well as compilation. Technical contracts and truthful source-bound evidence remain in force.

## Unified documents and original modular editors — 2026-12-01

Otzaria/Maktabah, Notebook and Pinkha/Anytype share one versioned document infrastructure. Editor selection and document storage are independent. Reuse the original Unified Documents SDK/store, NotesSyncKit, Hanlin MiniApps libraries and original editor implementations; do not create a parallel engine, imitation editor or copied host-specific SDK implementation.

- The shared SDK has one contract owner (PRO-02 for the current operation). Pin the exact package/schema version and dependency SHA; cross-project changes require an explicit recorded contract handoff. Notebook owns its original editor package/NotesSyncKit; Pinkha owns its original native editor/store; Otzaria owns its annotation/source adapters. PRO-03 owns coordinated integration and release for this operation.
- Preserve a stable logical document identity scoped to its authenticated account/workspace. Use original revision/CAS, durable acknowledgement, journal/outbox and consent rules. A preference change never migrates data, creates an independent unsynchronised copy, grants access or replaces a database.
- Original editors are injected providers over the same document/session. Report actual capabilities. Unsupported rich/opaque blocks, attributes, attachments, source metadata and relationships must survive edits byte-exactly where the original contract requires it. Never substitute a text preview for canonical rich content.
- Switching editors, windows or apps must retain the unsaved draft before retiring the previous owner; failure/cancellation must retain or restore it. Respect async drain/fencing and any uncertain original write. A fake UI or disabled dependency is not an implemented editor.
- Torah source links retain original stable backend/work/semantic identifiers, locator and text-selection provenance (including UTF-16 ranges and source version where available). Titles and URLs are display/transport, not source authority. Reopening must validate the original source and must not jump to unrelated content.
- Existing local/encrypted notes, IDs, history, CloudKit and Anytype links remain intact. Shared enrollment is explicit, gradual, idempotent and reversible. The managed storage experiment without E2EE stays on isolated experiment branches and data routes; production adoption and existing-data migration require the full acceptance and appropriate transition approval.
- Use one writer per worktree and one execution owner per shared check. Reuse accepted evidence only for matching code/dependencies/configuration/toolchain and tested behavior. Full-product acceptance requires the actual original built apps and real UI evidence; component tests or a detached SDK cannot establish three-app success. Keep unavailable physical-device gates open.
- Preserve each product's original design, Hebrew/RTL and LTR, accessibility, dark appearance, adaptive sizing and original supported platforms. SDK documentation must state installation/version, capabilities, lifecycle/storage contracts, migration and remaining platform gates.

Coordination master: https://app.asana.com/0/0/1221057340293893 . Shared handoffs: /mnt/development/projects/evidence/unified-documents-pro-20261201/ . Development source is on Google Cloud; Apple builds/signing use the existing Scaleway Mac. Preserve Development Archive and all other active work.
