# Project Board

This is a living working-memory document for this repository.
It is intentionally lightweight. Humans and coding agents should update it when useful discoveries, ideas, plans, optimizations, problems, or follow-up work arise during normal development.
Do not turn this into a duplicate issue tracker or a dump of temporary thoughts.

## Inbox

- PRO-02 now exports the original SQLite reader and optional original Zayit bindings as separate Swift package products, compiling their source files in place. The shared runtime supplies actual native index opening and one Core access/reader owner; absent artifact fails closed. Binary provenance, checked producer adoption and device/consumer acceptance remain explicit gates. See docs/unified-ai-torah-20261202/ORIGINAL-ZAYIT-PACKAGE.md (2026-12-02).

- PRO-02 provider integration retains the original Inspector session and the same scene-owned Zayit repository. Original source reads use optimistic canonical-generation snapshots outside exclusive legacy query paths; direct prepared Zayit queries may hold a shared lease. Cross-app adoption still requires the original public prepared-reader/search export and checked writer, not copied app engines. See docs/unified-ai-torah-20261202/MAKTABAH-PROVIDERS-HANDOFF.md (2026-12-02).

Quick captures that still need classification.

- Native production bootstrap evidence must bind the remote asset separately from the installed archive: v40 remote asset is a589-byte manifest while the archive is2,129,902,636 bytes. CI now verifies the bounded manifest digest and all official part identities, then the original three phase reports and actual nonzero resume. Use the original report.finalPath for the managed App Group database; a private-container legacy path is not authoritative. Source controls alone do not satisfy composed-build native installation acceptance (2026-11-23).

- PERF-02 actual full-v32 Reader source stress passed 121 outputs / 113,608 independently decoded row appearances with identical content before/after the narrow fetch-lock fix 92e7cd3e. Queued cancellation measured 4,484 ms before and 16 ms after in one instrumented Windows observation per source; focused actual-SQLite RED 23/26 becomes GREEN 26/26, including recursion/acquisition/cleanup. Original lock, statements, decoder ownership and source DB are preserved. Current BookPageCache costs page counts (200/5000), not the historical 50-MB claim; application RSS, Apple/Native and physical/UI gates remain open. See `docs/hq-integration/perf02-full-v32-20261120`.
- Before a future upstream sync, re-establish provenance: on 2026-11-16 the actual bismillah-100/Maktabah remote HEAD/main was d46af139b3a265399c16d87f5923acd8e3444024, force-updated from retained46e893c6 and with no merge base against the native493 lineage. Phase1 fetched objects for read-only ownership verification and performed no upstream merge. Do not treat the former upstream/main ref as current authority or resolve this history change by reset/ours/theirs.

- ChavrusaText production sources have explicit Xcode membership; only MaktabahTests is synchronized. Real standalone SDK/component compilation can pass while the actual app cannot find a newly added type (Native42528226791). Keep the existing Sources-phase verifier in the early faithful SDK check; the overview bridge now has explicit iOS-only membership. No synchronized-group migration is needed.

## Ideas & Opportunities

Potential improvements, features, optimizations, or architectural ideas.

## Discoveries & Tips

- The normalized ReactNativeHeaders SDK seals the original header-only module maps in `.original-header-modulemaps.json` and deliberately removes discoverable maps for SwiftPM. The downstream CocoaPods adapter must project the authenticated original map into the flattened Pod headers without editing the signed XCFramework or substituting React.framework's distinct namespace. The 2026-12-09 repair passed the exact two failed nanopb commands plus 47 focused authority/projection controls; full app acceptance remains separate. See `docs/hq-integration/20261209-react-header-modulemap`.

- The selected Hanlin SDK intentionally omits some manufacturer tooling while its published native catalog still pins the original Git blobs. Host CocoaPods preparation now reads the original JSI facade through `native_artifacts.pinned_files` and stages unchanged bytes under the host `.build`, preserving the exact installed SDK inventory. See `docs/hq-integration/20261208-sparse-jsi-facade` (2026-12-08).

- Original archive FTS SELECT loops must require SQLITE_DONE before metadata publication or COMMIT. Actual Apple SQLite WAL fixtures showed partial index commits on a later read error, and IOERR automatic rollback followed by an incorrect metadata advance. The isolated 2026-12-08 repair changed only the two existing loops and passed the same 9 native component cases (baseline 4 PASS / 5 FAIL); full app/corpus recovery remains open. See docs/hq-integration/20261208-archive-fts-read-recovery.

- Original annotation Receive close must join its retained startup, admitted local operation and actual native revision durable-history task before releasing the SDK account owner. Cancellation alone is insufficient; a prepared but never invoked revision must not wait for a nonexistent callback. The 2026-11-28 repair has 20 exact-method Apple controls and an original-close RED; current full App/native account-switch acceptance remains open. See `docs/hq-integration/receive-close-drain-20261128`.

- Reusing a pinned SwiftPM archive must account for read-only files in existing checkouts. The 2026-11-25 MiniApps prelude failed at TorahInspectorKit/PROJECT_BOARD.md before compilation. The restore helper now permits the original safe extraction to proceed only after verifying exact archive bytes, canonical build ancestry, file ownership and a single hard link; changed content and aliased paths fail without permission changes. Archive integrity controls passed; the original native prelude still requires a new run.

- The existing original-editor StageB journey is a Debug/simulator qualification using an ordinary page in an owned localOnly account. It does not enable the normal production annotation entry, dedicated Annotation visibility or cross-app exchange. A real user account's original editor writes before Host Save, so the ordinary Otzaria UI requires an owned localOnly draft lifecycle with canonical SQLite body/CAS, explicit source retirement and recovery; keep cross-app delivery separate. Implementation is in progress under docs/hq-integration/production-annotation-lifecycle-20261124 (2026-11-24).

- Guided-tour research: keep explicit tutorial execution on the existing Core/Registry and use native scene-bound coaching; TipKit is for contextual feature discovery. Beacon a177c6fa uses a global coordinator, the first connected scene and automatic missing-target skips, so it is not safe to adopt as-is for this app's exact-scene/receipt contract. No tour SDK or product code was added. See `docs/hq-integration/guided-tours-20261120/GUIDED_TOURS_DECISION.md` for the implementation decision and remaining native/RTL/accessibility gates (2026-11-19).

- A deliberate chat-source handoff must retain its exact host identity through actual sheet dismissal. The original AgentSession invalidation callback can arrive after presentation revocation; ignore that echo for a closed owner or it cancels the pending source route. API1.2 carries the original request/scene acknowledgement and a newly observed successor separately; Reader/selection freshness must use the original scene projection, never a new content grant. See `docs/hq-integration/hanlin-api12-20261120` for scoped evidence and remaining Native gates (2026-11-20).

- Full v32 prebuilt acceptance can reuse the original native downloader/installer and three-mode/golden-query runner. The explicit `native_existing_v32` workflow mode uses the current source-pinned Xcode27 build and a newly created exact simulator, then checks original query identities across distinct app PIDs. Wrapper controls are not native evidence; installation, complete UI, Zayit and physical-device results remain separate gates (2026-11-19).
- The native v32 partial-download fixture must use the actual production profile cache root (`Maktabah/Otzaria/Downloads`), not the obsolete `SearchDownloads` directory. Run 44628513017 installed/searched/reopened successfully but correctly failed its strict resume gate with 0 seeded bytes. The compiled original-storage parity regression reproduces the old mismatch and checks the corrected seed; corrected native resume remains pending on the final source. See `docs/hq-integration/full-v32-resume-repair-20261120/REVIEW.md`.

- Runtime27's saved xcresult verifier hashes canonical Python JSON (`json.dumps(value, sort_keys=True)`), not the pretty-printed summary/tests file bytes. Reproducing that serialization verifies the recovered `43891893650` receipts; the exact-source reader outcomes are 9 PASS / 13 FAIL, not aggregate acceptance. Also distinguish similarly named HQ evidence folders from the actual run/device before reuse. See `docs/phase1-cezar/MANAGER_EVIDENCE_REVIEW.md` (2026-11-17).

- Xcode27.1 `XCUIApplication.open` restarted the target PID for nominal warm/replay URLs in Native43844345630; two receipts therefore belonged to separate process lifetimes. The background XCTest Runner's `UIApplication.open` was rejected in43863125434. The Phase1 owned `simctl openurl` fixture retains strict actual same-PID and original canonical receipt/UI checks; its real Native validation remains pending. Do not add persistent replay storage to compensate for a cold-launching warm fixture (2026-11-16).

- Global Search's loaded book-title filter must disable the original result-row `onAppear` prefetch while keeping explicit Load More, including zero matches. Otherwise rendering a filtered five-row projection triggers an unintended backend page request. The default-true `automaticallyLoadsMore` list argument preserves existing callers (2026-11-15).
- Otzaria's blank custom-spacing text must map to an empty dictionary. A dictionary containing `"0-1": ""` makes the upstream gap resolver fall back to zero instead of the configured global distance. Preserve empty positional entries only when an actual custom expression is supplied (2026-11-15).

- Books Updates must authorize a typed registered backend at every synchronous file/network/cleanup entry. A saved raw `maktabah` preference and `usesNativeMaktabahDataPath` do not establish ownership. The three current backends are explicitly unavailable; separate archive/FTS/author/main commits still require a genuine native recovery contract before any future enabling. The updater now leaves WAL/SHM cleanup to SQLite and propagates checkpoint errors before its integration-cache publication. Disposable safety fixtures cannot establish full native update acceptance.
- Zayit's lexical cache must retain the selected expansion, not all candidate groups in HashMap order. Otherwise the warm lookup can choose another lemma and an identical query scoped to its own first-hit book can return zero. A real v32 C ABI reproduction and a public 64-token SQLite ambiguity regression cover this. It requires a matching rebuilt runtime binary, not an index/schema rebuild or user-package reset.

- `LibrarySearchPage.total: Int` alone cannot establish genuine zero after source mapping: raw rows may have been dropped and an Elasticsearch total may be a lower bound. Preserve optional raw-hit/mapping/relation evidence at the existing provider boundary. Legacy Action zero requires explicit source `eq`, zero raw rows and complete mapping; absent precision stays unknown.

- Action discovery must avoid `OtzariaTantivySearchRepository.engine`/`documentCount` when the engine is unopened: construction may write an index. Use `observedOpenIndexDocumentCount` with its profile/database/meta/identity stamp, then combine it with canonical artifact/engine and expected production count validation. A cached successful query alone does not establish current installed-index readiness.

- The exact-9401 blob gate passed the 11001 sidebar even though TOC navigation ownership was missing. The native-sidebar repair now adds composition mutations alongside blob identity: inactive navigation trees must be unmounted, the original TOC must own its stack/search, and the existing public split must request a visible native toggle and width-qualified tiling. Page drag is confined to the page-control strip so it cannot compete with native edge/list gestures. These checks remain static; physical iPad geometry and reader continuity still require owner acceptance.

- Production archive 11001 reports a duplicate Compile Sources entry for OtzariaReaderSourcesInspectorHost.swift. The project file is unchanged from the feature base; verify-otzaria-xcode-project.py checks membership presence but not uniqueness. A separately approved project-membership cleanup and duplicate-detection extension would prevent this warning; no project edit was made during UI restoration.

- Restoring the original iPad reader must preserve the scene-lived StudyWorkspaceNavigationAdapter outside visible chrome. Its old ChavrusaReaderHost alone attached the sidecar/checkpoint lifecycle; detaching that host without a scene-level attachment silently loses later checkpoints and group reconciliation. The exact-9401 branch attaches it through the existing main-view modifier and exposes the same adapter to native profile actions; physical-device acceptance remains pending.

- Native menu labels may insert Unicode bidi isolates around interpolated group names (`העבר אל ⁨שם⁩`), and the original Library action is `Select…`. Match the real menu's action prefix and group membership while keeping uniqueness/scope assertions; do not assume plain concatenated labels. Cold reader assertions must wait for the actual asynchronous sidecar projection, and retain before/after UUID-scoped sidecar attachments to distinguish stored-state loss from hydration timing.

- Genuine 9401 compact-window captures in run 42008440372 show UIKit replacing the overflowed `reader-more-menu` with a native `BottomOverflowBarButtonItem` in the original bottom toolbar. Measure actual visible native controls for reader-body pixel checks; neither a missing overflowed child identifier nor a full-height Toolbar accessibility frame proves that the bottom bar disappeared. The 13-inch window was 375×557 with real text visible; retain its native screenshot/hierarchy as evidence.

- iPadOS 27 cross-tab geometry needs actual flags-off/on comparison. In native 41960978106 captures, a viewer-only safeAreaInset for the 40pt document strip shifted global Search navigation from y=86pt to106pt, while candidate flags off matched immutable 9401. A downstream measured content stack and native navigation-frame assertions are prepared; do not classify this unapproved global movement as a transient screenshot difference.

- Native XCTest acceptance must distinguish durable app state from a pre-install Simulator container UUID. Resolve UUID-scoped test sidecars in the actual installed data container; viewport observation must use the app's current Documents directory. Keep native system-setting/window restoration in XCTest teardown blocks, since an assertion abort can skip a Swift defer and contaminate later tests (including VoiceOver interpreting ordinary taps differently).

- CoreSimulator runtime/device compatibility and install readiness are separate checks. One M5/27.1 pair was rejected at creation; a later 11-inch/27.0 pair was listed as supported but still timed out during install/launch. Filter `supportedDeviceTypes`, record the exact pair, keep only the current validation simulator active, and collect service diagnostics on timeout. Do not attribute the latter failure to an unsupported profile without evidence.

- Read-only tab/group snapshots must read `fetchScrollPosition` / `fetchSelectedRange` into a local state copy. `ReaderViewModel.saveCurrentState()` also clears search and annotation events, so invoking it merely to update sidecar metadata can consume a pending search highlight before the original reader renders it. The faithful workspace adapter captures without that mutation.

Useful technical discoveries, undocumented behavior, shortcuts, implementation tricks, platform behavior, or reusable knowledge discovered while working.

- CocoaPods PBXTargetDependency Matching in Build Verifiers: Build scripts parsing `project.pbxproj` (such as `verify-otzaria-xcode-project.py`) must isolate target matching strictly within the `PBXNativeTarget` section (`isa = PBXNativeTarget; name = "Maktabah-iOS";`). Matching comments like `/* Maktabah-iOS */` indiscriminately matches `PBXTargetDependency` proxies from test targets (such as `Maktabah-iOSUITests`), causing false-positive verification errors regarding missing files.
- Expo Autolinking Root Resolution in Standalone Workspaces: When compiling an embedded React Native/Expo app in Xcode/CI from a workspace (`Maktabah.xcworkspace`), the CocoaPods `[Expo] Configure project` phase runs `npx expo-modules-autolinking` from `PROJECT_DIR`. Symlinking or staging `package.json`, `app.json`, `metro.config.js`, and `babel.config.js` to the repository root and passing `PROJECT_ROOT`, `NODE_PATH`, `RCT_NO_LAUNCH_PACKAGER=1`, `SKIP_BUNDLING=1` ensures Expo autolinking resolves correctly in Release builds.
- Clang Optimization Profile Missing in Release Configuration: If Xcode project configuration declares `CLANG_USE_OPTIMIZATION_PROFILE = YES;` without a committed `.profdata` file (e.g. `OptimizationProfiles/Maktabah.profdata`), Release builds fail with `error: Build input file cannot be found`. Explicitly setting `CLANG_USE_OPTIMIZATION_PROFILE = NO;` in `project.pbxproj` and passing it via `xcodebuild` ensures reliable release builds.
- Hermes RPC Generation and Epoch Tokens: Securing the native-to-Hermes RPC bridge requires monotonic per-session generation tokens (`UInt64`) and strict lifecycle invalidation (`clearTransportIfMatches`), preventing stale event loops, cross-talk, and duplicate continuations across app background/foreground or backend transitions.
- Sefaria Relationship Loading Quadratic Elimination: Parsing `/api/related/{sectionRef}` with a single-pass tolerant collection `SefariaRelatedResponseDTO` reduced Genesis 7 (2,317 links) decode time from >20s (quadratic dictionary re-encoding loop) to ~2.29s with zero MainActor lockup and per-request inspector timeouts.
- Otzaria Relationship Semantic Classification: SeforimLibrary v32 relationships must retain `rawConnectionType`, `matchedSide`, `sourceBookId`, `targetBookId`, `linkedBookIsBaseBook`, and `linkedBookDependenceType`. Commentary categories (`COMMENTARY`, `SUPER_COMMENTARY`, `PARSHANUT`, `DIBUR_HAMATCHIL`, `ELUCIDATION`, `EXPLICATION`, `FOOTNOTES`) must not be squashed to `'SOURCE'` in SQL queries when `matchedSide == 1`, but classified based on whether the linked book is a commentary or base text.
- Multi-Candidate Search Release Resolution: `ZayitSearchArtifactService.resolveArtifact(matching:)` must evaluate database compatibility across all published releases instead of picking the first tag prefix match, gracefully skipping incompatible releases (e.g. v22 vs v32) and presenting `.unavailable` ("אין עדיין חבילה תואמת לגרסת מסד זו") without failing search data views.
- Otzaria schema 6 stores both `line_content.content` and populated `version_line.content` as dictionary-compressed zstd BLOBs in the official v32 database. Decode by the frame's dictionary ID against `zstd_dict`, retain the 16 MiB safety cap, and never treat these values as plain SQLite text.
- Active SQLite prepared statements left unreset cause SQLite to return SQLITE_BUSY / code 5 (`cannot commit transaction - SQL statements in progress`) upon `COMMIT`, `ROLLBACK`, or `RELEASE SAVEPOINT`. Ensure `_executeNoLock` and `_fetchNoLock` always reset statements and clear bindings via `defer`, and call `_resetAllCachedStatements()` before committing or releasing any transaction/savepoint.
- TorahLinkedSource parameter order in TorahInspectorKit places `commentatorID`, `commentatorName`, and `workTitle` right after collective titles and before `hebrewText`; `rawProviderPayload` is the final parameter.
- Otzaria commentator grouping requires resolving real author identity (via `book_author` or title normalization for Hebrew/English patterns like "על", "on", "חידושי", "פירוש", stripping 'ה' on acronyms) so distinct tractates or works by the same author (e.g., Ramban on Torah vs. Talmud) group under one commentator identity while keeping individual work titles distinct.
- Search result full-text previews must bind their view identity and async task to `item.stableID` instead of `item.backendLocator?.persistenceKey`, ensuring switching between versions of the same passage resets view state and triggers an immediate reload of the chosen version.
- Sefaria's mobile relationship path fetches `/api/related/{sectionRef}` once and assigns rows to segments through `anchorRefExpanded`; an empty local `links` array is complete offline data and must not trigger a network fallback.
- Current Sefaria `/api/related` rows may omit `text`/`he` and expose only `displayedText`; use that as the no-extra-request snippet fallback, and sort exact/small `anchorRefExpanded` sets ahead of book-wide relationships for deterministic linked-source navigation.
- Sefaria `/api/index` can list one canonical work under multiple category paths (currently `Ten Paths to God`, and intermittently `Celebrating Life; Finding Happiness in Unexpected Places`). Diffable identifiers must therefore describe a stable tree occurrence; `TextLocator`/canonical book IDs remain persistence identity and must not be used alone as UIKit item identifiers.
- IDB `ui set-value` on iOS Simulator text views sets accessibility value via private `_accessibilitySetValue:(id)value`. In custom `UITextView` subclasses, declaring `@objc func _accessibilitySetValue(_ value: Any?) -> Bool`, supporting `smoke-note-input.txt` container input in debug/smoke mode, and passing `--udid <UDID>` flags before positional text arguments in `idb ui text` ensures automated UI tests reliably synchronize and preserve entered text when saving annotations.
- In `TorahInspectorKit` study notes list, `TorahSegmentDetailView` must invalidate the repository note cache upon receiving `notesDidChange()` before reloading, and provide `accessibilityLabel(note.note)` on note row buttons so UI automation can discover and tap notes by text label.
- When adding notes from Torah Inspector study tools, ensure the Add Note button is placed above the notes list to remain visible in the initial viewport without requiring scroll, and resolve the target range from the inspector selection / backend render model if the reader has not established an active text selection.
- In `iOSAnnotationEditorSheet`, prevent `.onAppear` from re-initializing `@State` after initial display (e.g. during sheet keyboard/layout recalculations) with a `hasInitialized` guard, and protect `AccessibleAutoDirectionTextView` from having its text wiped by empty SwiftUI state passes by maintaining `lastEnteredText` and syncing one-way when non-empty.
- In `MaktabahTorahInspectorAdapter`, inspector note queries matching by range overlap (`overlapsSelectedRange`) must verify that the annotation matches the selected locator's `backend` and `workKey` (or matches `currentBook.id`), preventing cross-backend or cross-tractate annotations (e.g., Otzaria Berakhot) from leaking into unrelated reader documents (e.g., Sefaria Genesis) that share identical character offsets.
- Sefaria-Mobile Embedded TurboModule & Metro Interception: In React Native New Architecture (`RCT_NEW_ARCH_ENABLED = 1`) under Expo, extra native modules must be registered via `ChavrusaReactNativeDelegate.extraModules(for: bridge) -> [RCTBridgeModule]` returning instances directly without delegating to `super`. To prevent unconfigured third-party native services (like Firebase) from halting bundle evaluation on launch, Metro's resolver must intercept packages via `resolveRequest` rather than `extraNodeModules`, routing them to mock implementations before `node_modules` resolution.
- In IDB accessibility automation, direct identifier/label taps (`idb ui tap <id> --match-key AXUniqueId`) use XCTest `[XCUIElement tap]` which automatically resolves orientation in the active interface coordinate space and executes accessibility actions reliably without touch synthesize inaccuracies. Coordinate taps (`idb ui tap <x> <y>`) bypass XCTest and send raw IOHIDEvents to the hardware digitizer, which on iOS Simulator remains fixed in portrait orientation (1032x1376) and requires explicit translation (`(hid_x, hid_y) = (y, screen_w - x)` in landscapeLeft). When parsing `idb ui describe`, handle dictionary return types directly so element frames are not discarded when an outer `elements` list key is absent.
- In iPad modal sheet forms (`iOSAnnotationEditorSheet`), Form bottom action buttons can be scrolled out of the initial modal viewport in landscape orientation (~y > 850), causing IDB coordinate taps to miss the window bounds; placing the action button section (Save, Delete, Cancel) directly beneath the note text ensures all primary targets stay within the initial modal viewport bounds (~y ~ 390..490), while `ToolbarItem(placement: .navigationBarTrailing)` with dedicated accessibility identifier and `label_fallback="Delete Annotation"` ensures navigation bar actions are rendered and accessible.
- Otzaria TOC root title line prepending policy: When a root entry has children and <= 3 title lines (e.g. Tractate Berakhot 103, Tehillim 28, Derashot HaRan 5826), prepending its line indices to the first child unit (Daf 2., Psalm 1, Chapter 1) ensures line 0 is rendered as the header on the opening readable page, lands on content immediately upon opening, maps line 0 lookups to the first unit, and preserves 100% of all lines without omissions. Substantial root entries (> 3 lines, such as Book 2128 with 477 lines) and root-only books (Book 6866 with 3,715 lines) remain independent units.
- Contiguous line index scan vs line_toc join: Table `line` has index `idx_line_book_index (bookId, lineIndex)`. Fetching unit lines via `WHERE l.bookId = ? AND l.lineIndex >= ? AND l.lineIndex <= ?` performs a single contiguous index scan without touching `line_toc`, achieving a 5x speedup (~0.36ms vs ~1.8ms) and automatically incorporating prepended root header lines.
- Fast single-line commentary expansion in TorahInspector: When expanding a commentary segment card in Torah Inspector, performing a point-lookup via `fetchLineContent(bookId:lineIndex:)` returns the snippet/line content in ~0.1ms, avoiding multi-second MainActor stalls and massive SQLite chapter decoding churn.
- Swift Actor Isolation with `Task.detached`: When calling static helpers of a `@MainActor` class from within `Task.detached`, Swift treats them as actor-isolated by default, causing compilation errors. Declaring pure helper functions as `nonisolated static func` on an unisolated utility enum or struct eliminates actor isolation violations while maintaining strict thread safety.
- Zero SQLite I/O on `@MainActor` SwiftUI View Evaluation: Calling database access methods (like `otzaria.getReadingUnit`) inside SwiftUI `body` evaluation (e.g. `selection()`) causes UI hitches and frame drops. Returning a lightweight descriptor/locator selection on cache misses and letting asynchronous background tasks fetch full unit data and commentary links guarantees instant UI responsiveness.
- Multi-Root Title Line Association: When a book contains multiple root TOC entries (each having sub-trees), root title lines must be tracked in a dictionary keyed by `rootEntryId` (`heldRootLinesByRootId`) rather than a single list, ensuring each root's title lines attach strictly to child units descending from that exact root.
- Atomic SQLite Connection Swaps & Generation Tracking: Cache invalidation must occur under the synchronization lock prior to exposing a new connection or dropping an old one, with cache entries tagged by database generation counter (`dbGeneration`). In-flight background queries from an earlier generation must throw `CancellationError` rather than writing stale units to cache or returning empty results.
- Structured Cancellation Bridging for `Task.detached`: When offloading CPU or SQLite operations from `@MainActor` to `Task.detached`, wrapping the task with `withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })` ensures cancellation cascades properly. Throwing `CancellationError` rather than returning empty arrays prevents UI components from misinterpreting a cancelled query as an absence of data.
- Strict Contiguity Range Verification: A count-based span heuristic (`endLineIndex - startLineIndex + 1 == sourceLineIndices.count`) is vulnerable to duplicates or non-monotonic gaps. Explicit monotonic contiguity verification (`val == start + i`) guarantees single-index range scans on `(bookId, lineIndex)` are mathematically sound, falling back to chunked `IN` queries when indices have gaps.
- Eager Commentary Text Decoding in Background Tasks vs Empty Metadata: Stripping `content` (`includeContent: false`) from `getLinks` breaks TorahInspector commentary snippets and fails the shared Torah data diagnostic check (`snippets=0`). With `Task.detached` offloading SQLite from `@MainActor`, batching commentary queries via single `IN` scans decodes tens of commentary rows in 1-2 ms without MainActor hitches, providing full text previews in the inspector.
- Two-Stage Commentary Loading & Progressive Hydration: Eagerly decoding commentary Zstd content inside `getLinks` (even in a background task) blocks the SQLite connection when hundreds or thousands of links exist (e.g. Genesis 1:1 with 1,828 links). Separating commentary link metadata query (`includeContent: false`, taking ~2ms) from on-demand batch snippet decompression (`fetchSnippets(for:)` taking ~6ms for visible rows) eliminates reader stalls while populating card previews progressively without UI jumps.
- Momentary Database Lock Acquisition: Holding `NSRecursiveLock` across long SQLite query iterations stalls the `@MainActor` whenever UI components touch the container. Capturing `(db, dbGeneration)` under momentary lock acquisition followed by an atomic generation guard check post-query guarantees thread safety without blocking the main thread.
- Decoupling Search Data from Library Bootstrap: In bootstrap setup, database activation (`backendCoordinator.commit(.otzaria)`) must precede optional search package installation. Isolating search index downloads and policy checks in a non-fatal `do/catch` block ensures that missing or schema-mismatched search release artifacts (e.g. v22 search packages vs v32 production DB) never block the user from immediately opening and reading library texts.
- Scope Separation in TorahInspectorKit: `TorahInspectorSelection.relationshipRef` must branch strictly on `scope`: `.section` returns `canonicalRef` directly (preventing unit commentary lookup from being narrowed to a title/header line with 0 relationships), whereas `.segment` returns `preferredSegmentRef ?? canonicalRef`.
- Deterministic Snippet Hydration Lifecycle: Batch hydration in `TorahSegmentDetailView` must clean up `loadingSnippetIDs` via `defer` across all exit paths (empty, partial, throw, cancellation). Missing snippets transition explicitly to `unavailableSnippetIDs` to avoid permanent loading spinners.
- Trusted Installed Database Fast-Path on Cold Startup: Running `PRAGMA quick_check(1)` twice on cold startup of a 6.74 GB database causes a ~145.5s launch freeze. Validating file existence, SQLite format 3 magic header (16 bytes), manifest identity, and required tables verifies startup readiness in ~2.93 ms (24,800x faster) while reserving full `quick_check` strictly for initial installation or corruption recovery.
- Reader Title and Locator Hierarchy: The primary reader title in `iOSReaderWorkspaceView` must be anchored strictly to `book.book` (or the active canonical work identity), confining navigation item titles (such as chapter number "2") to the secondary subtitle to prevent numeric index strings from replacing the canonical book title.
- Thread-Safe Reading Unit Service Caches: Protecting `indexCache`, `summariesCache`, `contentCapabilities`, and `contentDecoder` with dedicated `NSLock` synchronization in `OtzariaReadingUnitService` eliminates data races when concurrent reader background tasks perform lookups and mutations simultaneously.
- Otzaria Schema Projection Table Aliasing: `OtzariaBookSchemaCompatibility.projection` defaults alias to `b`. When querying with different table aliases (e.g. `JOIN book linked_book ON ...`), the alias must be passed explicitly (`alias: "linked_book"`) to prevent SQLite statement preparation failures like `no such column: b.isBaseBook`. Furthermore, `OtzariaBookSchemaProjection` must provide safe fallback expressions for optional columns (`isBaseBook`, `hasTeamim`, `hasNekudot`) to guarantee cross-version compatibility across minimal test and production schemas.
- ReaderContentLoadCoordinator Request Generation Token: Monotonic request generation tokens bound to `(backend, workKey, sectionLocator)` strictly prevent stale out-of-order asynchronous load responses from clobbering active reading units, TOC nodes, and scroll targets during rapid bidirectional navigation. Stale completions, catch handlers, and background navigation items requests are dropped cleanly before mutating ViewModel state.
- XCUITest SwiftUI NavigationSplitView Detail Accessibility: Placing direct, unobscured accessibility text nodes inside a surface overlay with `.allowsHitTesting(false)` guarantees reliable element discovery for reader titles and locators in XCTest without conflicting with toolbar principal item folding on iPadOS.
- XCUITest Hittability vs Existence in Animated Toolbars: Animating toolbar elements (such as bottom bar clear 'X' button) require predicate-based hittability waiting (`isHittable == true`) or coordinate fallback to avoid transient hit-test rejections during layout settling.
- SwiftUI TabView Selection Synchronization in Automation Scenarios: Multi-tab automation scenarios (such as `searchOpen`) require explicit programmatic synchronization of both `navigationManager.currentMode` and `@State var selectedTab` in root views to properly activate the destination tab's split view and toolbar controls.
- Backend Session Quarantine and Transition Ordering: `iOSNavigationManager.publishTransition` must reset `isSwitchingBackend = false` before calling `persistCurrentSession(immediate: true)`, otherwise the guard inside `persistCurrentSession` silently aborts session persistence, leaving stale foreign-backend tab data on disk. Isolating cross-backend tabs into `QuarantinedSessions/` and normalizing `activeTabId` prevents permanent UI lockout (`foreignBackendLocator`).
- Explicit TOC Loading in Reader Backend Transitions: `loadBackendContent` in `Reader+Content.swift` must explicitly invoke `loadTOC(book: book)`, and `BookTOCViewModel` must track a 4-state lifecycle (`TOCLoadingStatus`: idle, loading, loaded, failed). Guarding `iOSTOCView` against displaying "אין תוכן עניינים" while in `idle` or `loading` states prevents premature empty states when opening or restoring books on iPad.
- Structured FFI Error Diagnostics vs Null Pointer Assumption: C FFI constructors (such as `otzaria_search_engine_new`) returning a raw null pointer cause Swift wrappers to misdiagnose initialization failures as missing XCFramework binaries. Exposing `otzaria_search_engine_new_with_error` with thread-local structured JSON error info (`code`, `message`, `path`) enables precise localized diagnostics (e.g. `MISSING_DIRECTORY`, `CORRUPTED_METADATA`).
- Swift 6 Key Path Isolation in UI Tests & iPad Simulator Coordinate Taps: In Swift 6 on Xcode 27, `XCUIElement.label` is isolated to `@MainActor`, prohibiting `.map(\.label)` and requiring `{ elem in elem.label }`. On iOS 27 iPad simulator, `XCTNSPredicateExpectation(isHittable == true)` on small toolbar buttons can crash XCTest with activation point calculation failures; using `coordinate(withNormalizedOffset:).tap()` is safe and robust.


## Experiments / Investigations

- Zayit applies its base-book score factor after collecting/skipping raw TopDocs, so changing limit20 to50 can change which document rises to the front. Keep query/near/offset/limit identical for restoration identity acceptance. Investigate global ranking before TopDocs separately against upstream behavior; the v32 cold-oracle-limit log captures the observed page-size dependence. No runtime ranking rewrite was included in the cache fix.

Things worth testing or researching before deciding whether to implement them.

- Baseline 9401's optional DEBUG `writeAcceptanceViewportReport` can assert during rotation **and sidebar width reflow** when `MAKTABAH_SMOKE_READY_FILE` is supplied (`41918768696`, `41926195676`, protected `iOSIbarotTextView.swift:153`). Do not activate it for acceptance. The faithful rebuild prepares a downstream read-only observer of the existing native source-anchor metadata, with fresh request IDs; protected renderer remains unchanged. Exact original JSON/file failure still needs diagnosis before any separately approved renderer fix.
- Native `reader-text.value` in 9401 is diagnostic JSON, not book text, because `ReaderRenderedHighlightInspector` overrides UITextView accessibility. Never count its string length as rendered-content evidence. The rebuild preserves the native text value and existing dedicated diagnostics child; immutable-baseline verification requires physical screenshot evidence, with test-side pixel text-region detection prepared. Neither diagnostic counts nor a host identifier prove visible text.

## Open Questions

Important unresolved questions or uncertainties.

- The Release114 manifest requires genuine VoiceOver speech on both iPad sizes. The same Apple navigation call failed with Code 3 in an independent fixture on Scaleway and with matching Xcode and iPadOS 27.2. Apple's accessibility testing guide specifies physical devices for VoiceOver. Native116 has no speech case, and the two Release114 speech cases remain required. [Apple accessibility testing](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) · [Matching Apple toolchain evidence](https://github.com/davidpovarsky/Maktabah/actions/runs/45805582119)

## Planned / Todo

- [ ] Complete native and physical acceptance for the unified study layouts
  (`codex/unified-study-layouts-20261129`). Portable graph/SQL/decoder, session,
  measured-column/UTF-16/RTL/pull geometry controls are recorded separately from
  actual app execution. Native Otzaria uses book/line IDs without a backend
  surrogate: derive its canonical identity at the study boundary. Preserve that
  original route in the same three-provider acceptance matrix. Implementation
  and ownership: `docs/architecture/UNIFIED_STUDY_LAYOUTS_20261129.md`.

- [ ] Tighten the existing sidebar viewport UI test's swipe section: require the
  expected physical direction per RTL/LTR instead of retrying the opposite
  swipe. The old retry can conceal reversed paging. Direction-specific prepared
  coverage is in `Tests/HQ/sidebar/Sidebar11201AcceptanceTests.swift`; runtime,
  native gesture conflicts and physical-iPad acceptance remain NOT_RUN (2026-11-15).
- [ ] Bound the Inspector reference-to-locator cache after canonical source reconstruction is verified. `MaktabahTorahInspectorSession.locatorsByReference` grows for every remembered segment/link although its unit and link-array caches have limits of 20/30; source browsing can retain locators for the entire session. Eviction must preserve exact numbered/complex Sefaria work identities and active source navigation; coordinate with the genuine Embedded catalog fix, rather than reconstructing identities with an invented alias/parser. (I, 2026-11-15)


- [ ] Review legacy synchronous backend entry points separately from the strict
  10601 async settings/group repair. `iOSMainView`, annotation navigation and
  Bootstrap still call synchronous `commit`; cold target catalogs cannot be
  awaited there. The new target-scoped catalog and snapshot staging cover the
  async settings/group paths. Any routing change in original app/navigation
  files needs an exact owner-approved hook and real device regression evidence.

- [ ] Verify a genuinely compact iPad window below the regular-width size class in the faithful rebuild. `iOSMainView` currently chooses `iPhoneLayout` solely by size class, which can discard the new iPad host when a physical iPad window becomes compact. The prepared window drag currently targets 55% of landscape width and may remain regular. Check actual geometry first; if needed use only the package-authorized minimal Scene routing hook, preserving phone/flags-off defaults and the existing FloatingPanel. Do not fake the size class or broadly rewrite root navigation.

- [ ] Separate native bootstrap search-acceptance expectations by data profile. `OtzariaNativeBootstrapAcceptanceRunner` currently requires exactly `18_879` index documents in its optional search fixture, which is specific to miniTest10. Full production UI provisioning therefore uses the original digest/schema-verified installer with that optional fixture disabled; this is not full production search acceptance. Do not broaden DB/search-engine changes as part of the faithful UI rebuild.

Concrete work that is worth doing but is not part of the current task.

Use Markdown checkboxes where useful:

- [ ] Example item

## Done

- [x] Add the Otzaria MiniApps consumer bridge and durable original-annotation receipt (2026-11-23). Reader selection and the original note editor share through the lean HanlinMiniAppsBridge/Picker products; execution remains in the separate app. External edits use the original captured SQLite handle and row writer because existing note onSave callers have mixed synchronous/asynchronous persistence semantics. The edit and receipt commit atomically before callback acknowledgement. Focused portable checks: 10 document + 7 real SQLite receipt checks passed, including process restart replay; Apple/native acceptance remains a separate integration gate. Evidence: `Tests/HQ/miniapps/README.md`.

Completed items that are still useful to retain because they document an important decision, discovery, or implementation.

- [x] Archive the previous experimental study workspace before faithful rebuild migration (2026-11-05, `[נועם | DEV] [MAIN_SESSION]`). The old build used `Maktabah/States/study_workspace_v1.json` and `study_workspace_v1.bak.json`, while the rebuild uses a separate sidecar path. Both old files are copied as opaque bytes, never decoded, imported or overwritten; repeat attach preserves the first archive. Four additional real persistence checks passed locally (41 total). Apple runtime validation remains separate.

- [x] ChavrusaText Sefaria-Mobile Embedded Final Preflight & TestFlight Delivery (Build 9401)
  - Implemented: 2026-11-01
  - Commit/PR: `f243d06` / `experiment/sefaria-mobile-original-embedded-20261029`
  - Notes: Completed final preflight fixes for embedded Sefaria-Mobile runtime. Verified 15/15 acceptance diagnostic stages and 4/4 UI tests on real iPad Simulator CI (`41323238956`), verified 379/379 portable component assertions, verified signed production Release archive and exported IPA preflight (`41340314211`), and delivered Build 1.0.0 (9401) to Apple TestFlight with valid App Store Connect processing (`41345570389`).

- [x] Complete Build 6601: Otzaria & Zayit v32 search packages, streaming decode, and TestFlight delivery
  - Implemented: 2026-10-21
  - Commit/PR: `a6a2fd8`
  - Notes: Published official v32 search data releases for Zayit (`zayit-search-data-v32-20261010190601-81cc25fa8fc3`) and Otzaria (`otzaria-search-data-v32-20261010190601-102293b3a63c`). Resolved Genesis 7 quadratic decode via streaming parsing, preserved Otzaria commentary/links split without collapsing to SOURCE, resolved schema projection table aliasing in SQLite queries, verified 37/37 checks in iPad acceptance matrix, and delivered signed Build 6601 (VALID) to TestFlight.

- [x] Make production UI acceptance fail closed
  - Implemented: 2026-10-13
  - Notes: IDB `describe` responses wrap a matched element under an `elements` key, while `describe-all` returns a list. The acceptance runner now handles both shapes, uses distinct container accessibility elements, and exits on failed gestures, waits, geometry checks, or assertions instead of allowing a green workflow with swallowed UI failures.

- [x] Consolidate the iPad reader into one native three-column split
  - Implemented: 2026-10-12
  - Notes: The Library tab now owns one `NavigationSplitView` with Library/TOC/Reader columns. Study remains an adaptive presentation inside Reader detail, and TextKit restores a source-character viewport anchor after width reflow.

- [x] Keep the Sefaria catalog as durable offline-critical metadata
  - Implemented: 2026-10-12
  - Notes: The last-known-good catalog snapshot is written atomically under Application Support with schema/timestamp metadata, rendered immediately on later launches, and refreshed in the background after its TTL.

- [x] Publish miniTest10 only after enabling GitHub immutable releases
  - Implemented: 2026-10-12
  - Notes: Repository release immutability applies only to future releases. Bump the canonical profile version/tag when enabling it, and pass all assets directly to `gh release create` so GitHub can upload them while the release is a draft and lock the tag and assets atomically on publication.

- [x] Make native bootstrap resume and search screenshots deterministic
  - Implemented: 2026-10-12
  - Notes: A production download may be resumable even when a later unauthenticated GitHub release lookup is rate-limited. Resume only from an app-owned sidecar whose repository, GitHub HTTPS asset URL, production asset name, size, SHA-256, partial file, and strong validator all pass validation. Simulator search evidence now waits for an explicit success marker from the production search controller instead of relying on a fixed sleep.

- [x] Preserve the intended Reader/TOC column and sequence Study-to-TOC transitions in compact layouts
  - Implemented: 2026-10-08
  - Notes: A collapsed `NavigationSplitView` must bind `preferredCompactColumn` in addition to `columnVisibility` for its initial column. On iOS 26, mutating those bindings after a sheet dismissal may leave the visible column unchanged; rendering the TOC through its detail fallback adds a second automatic navigation bar, while changing the split view identity can leave the column subtree empty. For a runtime compact transition, present the same `tocColumn` at the workspace root until it closes; this preserves one TOC implementation without reintroducing the old sheet or duplicate toolbar controls. When TOC is requested from the Study sheet, defer that transition until the sheet's dismissal callback so the two presentations never overlap; screenshot scenarios must first observe the sheet's presented state before exercising it.

Example:

- [x] Example improvement
  - Implemented: YYYY-MM-DD
  - Commit/PR: ...
  - Notes: ...

## Archive

Older completed/superseded items that still have historical value.

- Stage B original SDK composition: reuse byte-identical SwiftPM Clang declarations through the host context; Firebase/Promises/Google/nanopb need one shared runtime product closure because the retained AnytypeOriginalEditor binary also defines their ObjC classes. Failure and focused repair evidence: docs/hq-integration/stageb-host-context-20261123. Native save/relaunch acceptance remains open. The shared-provider Host route is prepared in docs/hq-integration/stageb-shared-runtime-20261123, with complete source/header/library ownership checks and generated-project inverse; final core/Hanlin/ABI and native producer/Stage B gates remain open.


## PRO-02 original reader source export — 2026-12-02

- Implemented in the isolated feature branch: root OtzariaSharedCorpus Swift product compiles fourteen original reader/classifier files in place; one concrete Core provider factory is shared by Notebook and Anytype/Pinkha. The original app compiles the same base-edition/address contract and accepts bounded ranges via its existing prepared reader. See docs/unified-ai-torah-20261202/ORIGINAL-READER-PACKAGE.md.
- Remaining measured work: original catalog loading occurs for stable-key/provider resolution; do not claim real-corpus latency before native measurement. Original Zayit artifact provenance and checked producer adoption are distinct acceptance gates.


## OTZ-PRO-03 original full Hanlin composition - 2026-12-02

Original8f24 + full541 are composed with Kit96 and accepted Library/Reader/MiniApps preserved. The exact original ActionCore appIntent/contribution/late-worker control passed1/1 on GCP Swift6.4.3; no App/native gate is inferred. See docs/pro03/full-hanlin-composition-20261202/INTEGRATION.md for ownership, full input identities, raw control evidence and remaining original SDK/UI/MiniApps-engine/signing/release gates. Unified Documents PRO-03 remains the sole final shared merger and three-app publisher.

## OTZ-PRO-03 original package graph consumer - 2026-12-03

The newer original Hanlin selected_source_paths API evaluates retained Swift manifests. Source inspection must use a separately qualified original graph plus the original nonexecuting closure checker; the explicit package-graph-v1 consumer now does so. The genuine four-package graph and four focused refusal/inventory controls passed; the current production contract remains unbound pending genuine native catalog/support reconciliation. See docs/hq-integration/20261203-pro03-original-package-graph-consumer/HANDOFF.md for exact source, evidence and remaining gates.

## OTZ-PRO-03 composed application contract routing - 2026-12-03

The composed Vendor guard forwards the optional explicit `application.application_contract` to both the original contract reader and installed check. Omission or `source-v1` preserves current production behavior; `package-graph-v1` retains the original pending-contract refusal. Canonical contract paths, returned schema and complete marker/profile/source checks remain strict. One actual GCP phase (`job_397e5dc44d4e`) reproduced the unchanged guard's legacy-reader fallback and passed all six candidate methods with zero skips. Positive inspection/profile cases are routing-only doubles; the pending-reader refusal uses the original helper and a real isolated Git fixture. This adds no SDK pin, graph-contract qualification, installation, native or full-App acceptance. See `docs/hq-integration/20261203-pro03-composed-application-contract-routing/HANDOFF.md` for exact inputs and raw scope.

## OTZ-PRO-03 HQ application contract routing - 2026-12-03

HQ now reads the explicit application-contract selector from the already authenticated Vendor review and forwards the same choice to the original contract reader and preparer CLI. Omission or `source-v1` preserves production defaults; the pending `package-graph-v1` contract refuses through the original reader. Initial, prepared-reuse and post-build checks retain canonical helper/contract hashes and the same complete preflight, marker, profile and source proof. One actual GCP phase (`job_0422274be422`) reproduced the unchanged HQ's wrong legacy route, then passed all six candidate methods with zero skips. The baseline's real original CLI omitted the selector; its actual call and resulting constructed legacy proof are retained. Positive graph inspection and installed checks remain routing-only doubles. No SDK pin, pending-contract qualification, installer, physical SDK, native or full-App acceptance is added. See `docs/hq-integration/20261203-pro03-hq-application-contract-routing/HANDOFF.md` for exact inputs and raw outcomes.
## OTZ-PRO-03 active Hanlin proof consumers - 2026-12-03

Release and conditional imported Debug now consume the explicitly selected original Hanlin proof format through the authenticated Vendor review and original installed verifier. Legacy `packages-v1` retains its original verifier/result shape; application omission or `source-v1` retains its current contract default. Unknown modes/schemas and the original UNBOUND graph contract still refuse. Complete before/after proof equality, canonical helper/contract/profile/marker checks, imported source/package audit, both live-origin checks and producer/implementation immutability remain strict. One actual GCP phase (`job_bac3fe6b66ba`) reproduced both exact old-format errors (Release `KeyError('sha')` and imported Debug's original pin-mismatch refusal), then passed all eight candidate methods with zero errors, failures or skips. Both children were reaped with empty groups, and all 59 inputs stayed unchanged. Positive application admission/installed inspection and positive graph/UI/live-origin cases remain declared routing-only doubles; the pending graph refusal and original marker/source checks use their genuine boundaries. The prior six-plus-six routing campaigns were not rerun. No SDK pin, production input, pending graph qualification, SDK installation, native or full-App acceptance is added. See `docs/hq-integration/20261203-pro03-runtime27-hanlin-proof-routing/HANDOFF.md` for exact source, raw result and Root acceptance.

## OTZ-PRO-03 MiniApps application-source routing - 2026-12-03

The reviewed MiniApps consumer adds an explicit `application-v1` route through the existing authenticated application-source proof, requiring a same-revision original producer and preserving the historical `packages-v1` lane. Before product export it validates the current profile/build-input mode and binds it to the original source-before profile; removing or changing the mode, including downgrading both current inputs, refuses before product/closure/archive work. Complete source/build proof equality remains required. The application collector retains its own fresh proof audit without rewriting the original HQ exclusive output. One actual GCP phase (`job_d0b3510cf0b8`) reproduced the original baseline's exact missing pending-reader refusal (`AssertionError: ValueError not raised`, actual calls empty and last admission null), then passed all eight candidate methods with zero errors, failures or skips, including five selector-drift subcases. Both children were reaped with empty groups, no signals, and all 17 inputs unchanged. Installed/source/editor/legacy positive proofs remain declared routing-only doubles; the pending reader and committed-profile drift checks use the original helpers, and collection stops before native work. No production profile, SDK pin, catalogue, pending graph qualification, installed SDK, App or native acceptance is added. The current producer/catalog and upstream original-editor binary contract remain separate prerequisites. Source integration/commit and publication are pending in the prepared packet and remain Root-owned. See `docs/hq-integration/20261203-pro03-miniapps-application-source/HANDOFF.md` for exact source and accepted raw evidence.


## OTZ-PRO-03 shared-editor application-source consumer - 2026-12-03

The shared-editor consumer adds an explicit authenticated application-v1 route through the existing original managed proof API. It retains packages-v1 values and every original producer/source-map/ownership/lock/Pods/Clang/signature/App-embedding check. The same typed whole proof is used at preparation and later verification; no sha/git_blobs projection is fabricated. Unknown, mixed, downgraded or UNBOUND selection refuses before hosted mirror/transfer. Only authenticated consumer annotations are removed from exact original producer-dictionary comparison.

Root ran job_7898be0560f2 once at 12:36:01–12:36:03 UTC. The actual causal baseline produced exactly AssertionError: RuntimeError not raised, with observed would-start mirror/transfer sentinels and no installed action; all eight candidate methods then passed with zero errors/failures/skips, including empty first-instance effects. Both children were reaped with empty groups and no signals; all 21 inputs / 488,039 bytes stayed identical. Root acceptance is shared-editor-application-controls54/ROOT-ACCEPTANCE.json, 3,534 bytes / SHA256 32ebf0b9e175748b395633f16964488dd55a9afd0f47eee2706e590d25f40b5a. Qualified metadata, installed/producer and committed-Git observations are declared doubles; no real mirror/transfer, SDK, original binary, source gate, App/native, signing or release acceptance follows.

The source commit also appends 16 actual consumer/import dependencies to both reader input lists while leaving their existing source/status/hash fields untouched. Counts are 75/97, anticipating 79/101 after the original a3c915 transition adds its four authenticated inputs. Genuine managed SDK admission is required before that unchanged six-output preparation can run. The shared-editor production contract remains UNBOUND until the original owners supply the complete intended managed proof, real compiled-source/ownership/lock/Clang handoff and full regular-Package.resolved review. Shared merge/publication and native allocation remain with their original owners. See docs/hq-integration/20261203-pro03-shared-editor-application-source/HANDOFF.md for the full source and accepted control scope.


## OTZ-PRO-03 original first-save acceptance fixture — 2026-12-03

Adopt the exact original UD `c695897f9975adee3a64f6e7684f377283e06c02` first-save fixture. Fault injection must preserve the ledger schema: connection-scoped SQLite authorizer/update-hook callbacks reach the real version INSERT and owner-retirement boundaries without test triggers causing an early schema refusal. The production engine, schema and admission checks stay unchanged. Current-source test execution remains pending; donor-reported passes do not establish App acceptance, and Native116 counts are unchanged. See `docs/hq-integration/20261203-pro03-annotation-first-save-c695/HANDOFF.md` for the exact donor/base and retained scope.

## OTZ-PRO-03 canonical Library category prerequisite — 2026-12-03

The Library query binding now includes the original 29d99 canonical category preparation and identity helper, with the helper registered only in Maktabah-iOS. The current unfiltered planner, model, publication revisions and original registry supply the dependency closure. Existing provider formulas are equivalent and retain their later reader/search fixes. The exact four-path source change and base a10 are documented in docs/hq-integration/20261203-pro03-canonical-library-category/HANDOFF.md. This prerequisite prepares the generic system caller; native Library/Spotlight behavior and the separate semantic-source and shared-editor contracts remain open. Source65 retains actual commit/command evidence and adds no native PASS.

### 2026-12-03 — original scene-scoped Library query service (source68)

- Integrator: OTZ-PRO-03. Original System/Library source: OTZ-PRO-01/02, donor29d99ad414f53a3c5e7a276f6992066d3d2426fa.
- On parent5fcb6aff937327acc2538275b107d6c51ee18274, adopt exactly three original composition edits: scene-filtered scope discovery, original service factory and default intent registration. Product SHA256e6a22b6fd367c0040dc1d03780fa9bae9d8e586907cff9cc467960f6c682908e.
- Full byte inverse preserves all367008 outside-edit bytes; existing query completion and public/semantic guards remain. No SDK/project/target/editor/signing change.
- See docs/hq-integration/20261203-pro03-scene-library-query-service/HANDOFF.md and canonical scene-query-service-source68 runtime receipts. Spotlight support/hooks, managed SDK, App/native and release acceptance remain open; prior5c17 publisher offer unchanged.

### 2026-12-03 — original Spotlight support (source71)

- OTZ-PRO-03 integrates seven exact d85f464760befbe1a9444790e5c7547f73ae746e support files on parent f43f2ce06e5194777a3ed15356049a8b6aa3c411: identities, projection, storage, batched indexer, destination validation and native observation.
- Main-app membership increases 17→24. Four additive PBX regions introduce 14 records and the matching group/source references; every prior PBX byte and all other manifest values are preserved.
- See docs/hq-integration/20261203-pro03-spotlight-support/HANDOFF.md and the canonical source71 runtime receipts for actual commit/acceptance. No lifecycle activation, SDK/extension/signing change or native credit.
- Original entity, four operational files and additive app/resource hooks remain the next source steps. Shared-main/final publisher remains UD; original5c17 offer unchanged.


## 2026-12-03 — OTZ-PRO-03 original Spotlight activation (source73)

- Parent b0b3b92e91ab32afd2ecbc928dcd9551628f89f6. Exact original d85f464760befbe1a9444790e5c7547f73ae746e operational sink/coordinator/lifecycle/router, shared IndexedEntity prerequisite and additive app/user-activity hooks.
- Four new original Swift bodies25,986bytes; all eleven Spotlight originals56,694bytes. Five original multilingual members74→79; appSources24→28 and four main-app PBX memberships. Sixteen verified forward/inverse regions across seven existing files.
- Preserve annotation editor presentation/detached windows, multiple scenes, existing Library/reader/search/MiniApps handlers, source65/source68, original background/focused-window/public identity/typed Sefaria authority. No SDK/extension/signing changes.
- Exact13path source operation and raw acceptance: spotlight-activation-source73. See docs/hq-integration/20261203-pro03-spotlight-activation/HANDOFF.md. Apple compilation, actual Spotlight native/UI and physical-device gates remain open. UD sole shared-main/release ownership and original5c17 publication offer remain unchanged.

## 2026-12-03 — OTZ-PRO-03 original Hanlin graph consumer source75

Integrated four reviewed Scripts/CI postimages over555b: six original Node package-owner/identity literals, the genuine0eb selected14 graph with actual Widget72 support, and two necessary legacy authentication hashes. All32+23 function/class bodies, current SDK99 source-v1 selection/pin, Vendor contents, application/Xcode/test trees and enforcement are preserved. Independent source review10504/e33e52bf6cf3adc9838d2c72c38602c35fc4d64f7971560a414ce1b969a1a5f4; full evidence and remaining gates: docs/hq-integration/20261203-pro03-hanlin-package-graph/HANDOFF.md. The actual committed reader is a separate next operation; current catalog/NodeHost/install/App/native gates remain open. Local source only; UD sole shared-main/release ownership and earlier5c17 offer unchanged.

- OTZ-FINAL-04 original Share lifecycle: joined admitted startup/import/callback/durable receipt before original account close; late UI publication is fenced. Product85d1c1cafaf99bcf1656491f231ddf07a8f04215, fixtures61a4bc8fa648bc7da484e3249d8c741399809bd0. AppleSwift6.4 baseline3PASS6FAIL, corrected9PASS plus8 actual import-drain component controls. Producer callback source binding and full SDK/app/three-application acceptance remain open. See docs/hq-integration/original-editor-share-20261203 (2026-12-03).


## OTZ-FINAL-03 — native extension integration, 2026-12-03

Original SYS-R3/R4/R5/R6 source is restored on current1642 without changing bundle IDs or App Groups. The four-target manifest retains the current shared engine closure and resolves Hanlin products through the current SDK99 root package. Original captured annotation connection, shared refresh observer and current ActionCore mutation contracts are integrated. Native component evidence: 14 mutation tests and 10 original SQLite transaction groups passed on Mac1; Spotlight readiness 8 controls passed. Guided-tour VoiceOver and same-scene Inspector ownership are repaired. Signed extension, real Siri/Spotlight/Share and current full-app gates remain open; existing release ownership is unchanged. Exact receipts are under docs/hq-integration/20261203-final03-*; no source inspection is counted as native runtime acceptance.


## 2026-12-08 — recovered provider bulk cancellation

The original bulk caller now treats typed and bridged cancelled URL errors as cancellation while retaining offline/corrupt/foreign-domain failures. Product f3b64192d adds two lines to the existing provider hook. Scoped Apple Swift caller controls: seven affected cases/98 assertions PASS; three unchanged baseline cases/42 assertions reused. Frozen release6567494 remains unchanged; source-bound next-wave intake required. See docs/hq-integration/20261208-bulk-download-cancellation-recovery/HANDOFF.md.


## 2026-12-08 — next-wave original FTS UTF-8 binding

Original ArchiveDatabaseTools unified/legacy indexing now binds the complete UTF-8 byte count and propagates native binding failures. Whole-original Apple SQLite/Zstd component baseline1/9, fixed9/9, identical nine cases: English/Hebrew NUL suffixes, genuine compressed input, ordinary text and actual SQLITE_TOOBIG rollback/metadata. Two production hunks only; original read-recovery suite was not replayed. Existing indexes need the original rebuild route; no automatic migration or app/corpus acceptance claimed. First TestFlight candidate remains unchanged. See docs/hq-integration/20261208-archive-fts-text-binding/HANDOFF.md.


## 2026-12-09 — required next-wave FTS deletion rollback

Original archive_fts deletion errors must propagate before replacing archive_index. Genuine SQLite3.54 authorizer refusal and old contentless FTS5 schema both reproduced durable orphan tokens/current metadata; original1/5, one-byte correction5/5, including WAL reopen/outer rollback/retry. Branch otz/archive-fts-delete-05536079 includes prior2b488/5cb6 fixes. First5b scope retained by coordinated decision; original legacy fallback remains and new protected-source attestation/full acceptance are required. See docs/hq-integration/20261209-archive-fts-delete-recovery/HANDOFF.md.


## 2026-12-09 — exact sanitizer lock admission for original native Pods

The original auth/native Ruby consumers now admit only the authenticated cb649/aa6 or 1e7/c9 source-lock pair. Historical native manifests and all other complete helper predicates remain byte-exact under inverse review. The successor independently binds the original 1737-row lock, exact16 sanitizer changes and240 native entries; component28/28 passed on genuine Pods/source inputs. Bind the three new adapter/proof/baseline paths through the original profile producer and regenerate live observation/preparation before native acceptance. See docs/hq-integration/20261209-native-lock-cohort/README.md. No app, UI, Archive or release credit.


## 2026-12-10 — OTZ release source and original Apple gate restoration

Release owner: conv-6cae84ff6ff94bfd8beb300f7ea36486. Reviewed Expo correction ff95e75 uses authenticated canonical React header precedence while preserving explicit modules; real importer RED/GREEN and22controls retained. Original local-release control repair4ceb443 passes32 with production predicates unchanged. Restored authentic shipping R6 acceptance655624:52 required system invocations,46 policy/TLS and11 source-preparer controls; immutable native15 helper custody preserved. Root independently verified24 source files,18 exact donor originals, unchanged shipping target memberships and SDK pins. Original complete native/runtime/Study/Archive/TestFlight acceptance is pending on the combined frozen source; no component pass is claimed as product acceptance. Existing11301 VALID/internal חברותא was reverified through Apple GETs.
