import Foundation
import Observation
import SQLite3
import Synchronization

@main @MainActor struct TOCRestorationControls {
    struct Check: Codable {
        let group: String
        let name: String
        let passed: Bool
        let expectedBaselineFailure: Bool
    }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let structureRequests: [String]
        let navigationRequests: [String]
        let pendingStructures: Int
        let pendingNavigation: Int
        let registry: RegistryFixtureState?
        let qualification: String
    }
    enum SetupError: Error { case failed(String) }
    static var checks: [Check] = []
    static var setupErrors: [String] = []
    static var root: URL!
    static var registry: RegistryFixtureState?
    static var backend: BackendCoordinator { .shared }
    static let workspace = StudyWorkspaceRestorationBoundary()
    static func check(_ group: String, _ name: String, _ value: Bool, red: Bool = false) {
        // Historical sourceChanges predicates are verbatim from accepted6a36;
        // its old red marker targets52bc, while this pair's baseline is7fb.
        checks.append(.init(group: group, name: name, passed: value, expectedBaselineFailure: red && !group.hasSuffix(".source")))
    }
    static func settle() async {
        for _ in 0..<25 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(10))
    }
    static func wait(_ label: String, _ predicate: () -> Bool) async throws {
        for _ in 0..<1000 {
            if predicate() { await settle(); return }
            try await Task.sleep(for: .milliseconds(2))
        }
        throw SetupError.failed(label)
    }
    static func work(_ id: BackendID, other: Bool = false) -> String {
        id == .otzaria ? (other ? "book:702" : "book:701") : (other ? "Exodus" : "Genesis")
    }
    static func locator(_ id: BackendID, _ n: Int = 1, other: Bool = false) -> TextLocator {
        let key = work(id, other: other)
        return .init(backend: id, workKey: key,
            position: id == .otzaria ? .legacyLine(n * 10) : .canonicalRef(key + " " + String(n)))
    }
    static func book(_ id: BackendID, other: Bool = false) -> BooksData {
        .init(id: other ? 702 : 701, book: other ? "ספר אחר" : "ספר מקור", archive: 0, muallif: 0,
              backendLocator: locator(id, other: other))
    }
    static func items(_ id: BackendID, alternate: Bool = false, other: Bool = false) -> [LibraryNavigationItem] {
        (alternate ? [3, 1] : [1, 2, 3]).enumerated().map { index, n in
            .init(locator: locator(id, n, other: other), title: "פרק \(n)", index: index)
        }
    }
    static func configure(_ id: BackendID, other: Bool = false, onlyPrimary: Bool = false, opaqueEmpty: Bool = false) {
        let primary = items(id, other: other), alternate = items(id, alternate: true, other: other)
        func nodes(_ values: [LibraryNavigationItem]) -> [LibraryTOCNode] {
            values.map { .init(locator: $0.locator, title: $0.title, children: []) }
        }
        var structures = [LibraryNavigationStructure(id: "primary", title: "פרקים", nodes: nodes(primary))]
        if !onlyPrimary {
            structures += [.init(id: "alternate", title: "סדר חלופי", nodes: nodes(alternate)),
                           .init(id: "empty", title: "מבנה ריק", nodes: [])]
        }
        if opaqueEmpty { structures.append(.init(id: "", title: "מזהה אטום ריק", nodes: nodes(alternate))) }
        backend.configuration[BackendCoordinator.key(locator(id, other: other))] =
            .init(structures: structures, navigation: primary, fallback: nodes(primary))
    }
    static func activate(_ id: BackendID, other: Bool = false) -> BooksData {
        backend.activeBackendID = id; backend.generation &+= 1
        configure(id, other: other)
        let value = book(id, other: other)
        LibraryDataManager.shared.booksById = [value.id: value]
        ChavrusaTextTargetBackendBookResolver.shared.result = value
        return value
    }
    static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    }
    static func seeded<T: Codable>(_ value: T, backend id: BackendID, key: String,
                                  structure: String) throws -> T {
        var data = try object(value)
        data["selectedTOCStructure"] = ["backend": id.rawValue, "workKey": key, "structureID": structure]
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: data))
    }
    static func selection<T: Encodable>(_ value: T) -> [String: String]? {
        (try? object(value))?["selectedTOCStructure"] as? [String: String]
    }
    static func has<T: Encodable>(_ value: T, _ id: BackendID, _ structure: String, other: Bool = false) -> Bool {
        selection(value) == ["backend": id.rawValue, "workKey": work(id, other: other), "structureID": structure]
    }
    static func sessionTab(_ id: BackendID, structure: String? = "alternate",
                           preferenceBackend: BackendID? = nil, preferenceWork: String? = nil,
                           tabID: UUID = UUID(), other: Bool = false) throws -> iOSReaderTabSession {
        let value = iOSReaderTabSession(id: tabID, bookId: other ? 702 : 701, bookTitle: "מקור שמור",
            backendLocator: locator(id, other: other), contentId: 10, locator: locator(id, other: other),
            page: 1, part: 1, scrollPosition: CGPoint(x: 0, y: 731), selectedRange: NSRange(location: 3, length: 2),
            expandedNodeIDs: [10, 30], sidebarScrollPosition: CGPoint(x: 0, y: 59), isSidebarCollapsed: false,
            searchText: "טקסט", searchModeRaw: 0, nearDistance: 4, highlightTerms: ["מקור"])
        guard let structure else { return value }
        return try seeded(value, backend: preferenceBackend ?? id, key: preferenceWork ?? work(id, other: other),
                          structure: structure)
    }
    static func session(_ tab: iOSReaderTabSession, id: BackendID) -> iOSReaderSession {
        .init(activeTabId: tab.id, selectedTabModeRaw: AppMode.viewer.rawValue, tabs: [tab], backend: id.rawValue)
    }
    static func loaded(_ reader: ReaderViewModel) async throws {
        try await wait("Original content and TOC finish") {
            reader.backendLoadTask == nil && reader.state == .loaded && !reader.tocViewModel.isLoading
        }
    }
    static func captured(_ reader: ReaderViewModel, id: BackendID, tabID: UUID = UUID()) -> iOSReaderTabSession {
        let manager = iOSNavigationManager()
        manager.openTabs = [.init(id: tabID, book: reader.currentBook!, initialContentId: nil, viewModel: reader)]
        return manager.fixtureCapture()[0]
    }
    static func encodedState(_ reader: ReaderViewModel) -> ReaderState {
        var state = ReaderState(); reader.updateState(&state); return state
    }

    static func codecs(_ id: BackendID) throws {
        let g = id.rawValue + ".codec"
        let source = activate(id)
        let tab = try sessionTab(id)
        check(g, "original tab decoder preserves source-qualified preference", has(tab, id, "alternate"), red: true)
        let cold = try JSONDecoder().decode(iOSReaderTabSession.self, from: JSONEncoder().encode(tab))
        check(g, "original tab encoder and cold decoder preserve preference", has(cold, id, "alternate"), red: true)
        check(g, "original tab fields remain byte-semantic equal", cold == tab && cold.scrollPosition?.y == 731
            && cold.selectedRange == NSRange(location: 3, length: 2) && cold.expandedNodeIDs == [10, 30])
        let legacy = try sessionTab(id, structure: nil)
        check(g, "old payload without optional field remains valid", selection(legacy) == nil
            && legacy.backendLocator == locator(id))
        var oldState = ReaderState(); oldState.currentBook = source; oldState.currentLocator = locator(id)
        oldState.expandedNodeIDs = [10, 30]; oldState.sidebarScrollPosition = CGPoint(x: 0, y: 59)
        let preferred = try seeded(oldState, backend: id, key: work(id), structure: "alternate")
        let other = try seeded(oldState, backend: id, key: work(id), structure: "empty")
        check(g, "original ReaderState codec retains preference", has(preferred, id, "alternate"), red: true)
        check(g, "preference participates in original ReaderState equality", preferred != other, red: true)
        let legacyState = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(oldState))
        check(g, "old ReaderState still decodes with its sidebar state", selection(legacyState) == nil
            && legacyState.expandedNodeIDs == [10, 30] && legacyState.sidebarScrollPosition?.y == 59)
        let document = ReaderDocumentTab(backend: id, session: tab)
        let copy = document.reidentified()
        check(g, "original document copy preserves preference", has(copy.session, id, "alternate"), red: true)
        check(g, "original document copy creates independent identity", copy.id != document.id && copy.backend == id
            && copy.session.backendLocator == document.session.backendLocator)
        let foreign = try sessionTab(id, preferenceWork: "not-the-current-work")
        check(g, "copy constructor refuses mismatched work preference",
              selection(ReaderDocumentTab(backend: id, session: foreign).reidentified().session) == nil)
    }

    static func coldTab(_ id: BackendID) async throws {
        let g = id.rawValue + ".cold-tab"
        _ = activate(id)
        let tab = try sessionTab(id)
        let manager = iOSNavigationManager()
        manager.fixtureRestore(session(tab, id: id))
        guard let reader = manager.openTabs.first?.viewModel else { throw SetupError.failed("Original restore returned no tab") }
        check(g, "pending preference survives synchronous capture before task", has(manager.fixtureCapture()[0], id, "alternate"), red: true)
        check(g, "pending task has not invented a published structure", reader.tocViewModel.selectedStructureID == "" && reader.tocViewModel.isLoading)
        var publications: [String] = []
        reader.tocViewModel.onTOCLoaded = { _ in publications.append(reader.tocViewModel.selectedStructureID) }
        try await loaded(reader)
        check(g, "first original TOC publication uses restored alternate", publications == ["alternate"], red: true)
        check(g, "original controller resolves the restored structure", reader.tocViewModel.selectedStructureID == "alternate", red: true)
        check(g, "restored alternate feeds original navigation array", reader.navigationItems == items(id, alternate: true), red: true)
        check(g, "original current section does not jump on restore", reader.currentDestination?.sectionLocator == locator(id))
        check(g, "existing active tab identity and sidebar fields survive", manager.activeTabId == tab.id
            && reader.readerState.expandedNodeIDs == [10, 30] && reader.readerState.scrollPosition?.y == 731)
        let saved = session(manager.fixtureCapture()[0], id: id)
        iOSReaderSessionManager.shared.saveSessionImmediately(saved)
        guard let disk = iOSReaderSessionManager.shared.loadSession() else { throw SetupError.failed("Original session writer readback") }
        check(g, "original serialized disk writer preserves preference", has(disk.tabs[0], id, "alternate"), red: true)
        let restored = iOSNavigationManager()
        restored.fixtureRestore(disk)
        try await loaded(restored.openTabs[0].viewModel)
        check(g, "fresh reader from original saved session restores alternate",
              restored.openTabs[0].viewModel.tocViewModel.selectedStructureID == "alternate", red: true)
        let observed = Mutex(0)
        withObservationTracking { _ = reader.readerState } onChange: { observed.withLock { $0 += 1 } }
        reader.tocViewModel.selectStructure(id: "empty")
        check(g, "original selected setter publishes checkpoint-observable state",
              has(reader.readerState, id, "empty") && observed.withLock { $0 } == 1, red: true)
        check(g, "selection metadata updates without moving original section",
              reader.currentDestination?.sectionLocator == locator(id) && reader.navigationItems.isEmpty)
    }

    static func workspaceCold(_ id: BackendID) async throws {
        let g = id.rawValue + ".workspace"
        let source = activate(id)
        let tab = try sessionTab(id)
        let document = ReaderDocumentTab(backend: id, session: tab)
        // Original group hydration happens before the target backend commit.
        backend.activeBackendID = id == .otzaria ? .sefaria : .otzaria
        backend.generation &+= 1
        let hydrated = try workspace.fixtureHydrate(document)
        check(g, "original hydrate carries pending preference before deferred load", has(captured(hydrated.viewModel, id: id), id, "alternate"), red: true)
        check(g, "original hydrate still defers all content and TOC requests",
              hydrated.viewModel.contentText.isEmpty && hydrated.viewModel.tocViewModel.loadingStatus == .idle)
        backend.activeBackendID = id; backend.generation &+= 1
        workspace.fixtureLoad(hydrated, document: document)
        try await loaded(hydrated.viewModel)
        let documents = workspace.fixtureCapture([hydrated], backend: id)
        check(g, "original workspace capture preserves selected structure", has(documents[0].session, id, "alternate"), red: true)
        let directory = root.appendingPathComponent(id.rawValue + "-workspace")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let canonical = directory.appendingPathComponent("canonical.json")
        let canonicalBytes = try JSONEncoder().encode(session(tab, id: id))
        try canonicalBytes.write(to: canonical)
        let persistence = StudyWorkspacePersistence(url: directory.appendingPathComponent("workspace.json"))
        let store = StudyWorkspaceStore(persistence: persistence, canonicalSessionURL: canonical)
        try store.attach(scene: "original-window", legacyTabs: documents, activeID: document.id)
        let original = store.selectedGroup(scene: "original-window")!
        let profile = try store.addProfile(name: "לימוד שני", symbol: "book")
        let copy = documents[0].reidentified()
        let copiedGroup = try store.addGroup(profileID: profile, name: "העתק", tabs: [copy], activeID: copy.id)
        let cold = StudyWorkspaceStore(persistence: persistence, canonicalSessionURL: canonical)
        guard let saved = cold.snapshot?.groups.first(where: { $0.id == copiedGroup })?.tabs.first else {
            throw SetupError.failed("Original Store lost copied document")
        }
        check(g, "real Store copy and cold disk decode retain structure", has(saved.session, id, "alternate"), red: true)
        check(g, "copied group keeps independent profile document and original identity",
              saved.id != document.id && cold.snapshot?.groups.first(where: { $0.id == original.id })?.tabs.first?.id == document.id)
        ChavrusaTextTargetBackendBookResolver.shared.result = source
        let reopened = try workspace.fixtureHydrate(saved)
        workspace.fixtureLoad(reopened, document: saved)
        try await loaded(reopened.viewModel)
        check(g, "cold copied group rehydrates its original alternate",
              reopened.viewModel.tocViewModel.selectedStructureID == "alternate", red: true)
        reopened.viewModel.tocViewModel.selectStructure(id: "empty")
        try cold.saveTabs(workspace.fixtureCapture([reopened], backend: id), activeID: saved.id, groupID: copiedGroup)
        let final = StudyWorkspaceStore(persistence: persistence, canonicalSessionURL: canonical).snapshot!
        check(g, "later copied-group checkpoint retains its independent choice",
              has(final.groups.first(where: { $0.id == copiedGroup })!.tabs[0].session, id, "empty"), red: true)
        check(g, "copy checkpoint leaves original group's preference unchanged",
              has(final.groups.first(where: { $0.id == original.id })!.tabs[0].session, id, "alternate"), red: true)
        check(g, "workspace operations leave canonical migration bytes unchanged",
              try Data(contentsOf: canonical) == canonicalBytes)
    }

    static func staged(_ id: BackendID) async throws {
        let g = id.rawValue + ".staged-backend"
        let source = activate(id)
        let tab = try sessionTab(id)
        let manager = iOSNavigationManager()
        let staged = manager.fixtureStage(tab, resolvedBook: source)
        let changedTab = try seeded(tab, backend: id, key: work(id), structure: "empty")
        let changed = manager.fixtureStage(changedTab, resolvedBook: source)
        check(g, "original staged value equality includes durable choice", staged != changed, red: true)
        let restored = manager.fixtureRestoreStaged(staged)
        check(g, "original staged restore sets choice before first task",
              has(captured(restored.viewModel, id: id), id, "alternate"), red: true)
        try await loaded(restored.viewModel)
        check(g, "original backend publication restores alternate",
              restored.viewModel.tocViewModel.selectedStructureID == "alternate", red: true)
        check(g, "staged restoration keeps source and tab identity",
              restored.book === source && restored.id == tab.id && restored.viewModel.currentDestination?.sectionLocator == locator(id))
    }

    static func retry(_ id: BackendID, cancellation: Bool) async throws {
        let g = id.rawValue + (cancellation ? ".cancel-retry" : ".failure-retry")
        _ = activate(id)
        let document = ReaderDocumentTab(backend: id, session: try sessionTab(id))
        let tab = try workspace.fixtureHydrate(document)
        let reader = tab.viewModel, key = BackendCoordinator.key(locator(id))
        backend.failNext[key] = cancellation ? .cancellation : .offline
        workspace.fixtureTOCOnly(tab)
        try await wait("Original failed/cancelled TOC settled") { !reader.tocViewModel.isLoading }
        check(g, "original failure or cancellation state remains authoritative",
              cancellation ? reader.tocViewModel.loadFailure == nil : reader.tocViewModel.loadingStatus == .failed(.unavailableOffline))
        check(g, "failed pending restoration still captures desired choice",
              has(captured(reader, id: id), id, "alternate"), red: true)
        reader.loadTOC(book: tab.book)
        try await wait("Original bare retry finishes") { !reader.tocViewModel.isLoading }
        check(g, "original retry retains unfinished preference", reader.tocViewModel.selectedStructureID == "alternate", red: true)
        check(g, "successful retry removes original error and ends loading",
              reader.tocViewModel.loadingStatus == .loaded && reader.tocViewModel.loadFailure == nil)
        check(g, "retry has no authority to move text destination", reader.currentDestination == nil && reader.contentText.isEmpty)
    }

    static func fallback(_ id: BackendID, kind: String) async throws {
        let g = id.rawValue + ".fallback-" + kind
        _ = activate(id)
        if kind == "removed" { configure(id, onlyPrimary: true) }
        if kind == "opaque-empty-id" { configure(id, opaqueEmpty: true) }
        let otherBackend: BackendID = id == .otzaria ? .sefaria : .otzaria
        let target = kind == "empty-tree" ? "empty" : (kind == "opaque-empty-id" ? "" : "primary")
        let tab = try sessionTab(id,
            structure: kind == "legacy" ? nil : (kind == "empty-tree" ? "empty" : (kind == "opaque-empty-id" ? "" : "alternate")),
            preferenceBackend: kind == "backend-mismatch" ? otherBackend : nil,
            preferenceWork: kind == "work-mismatch" ? "unrelated" : nil)
        let manager = iOSNavigationManager(); manager.fixtureRestore(session(tab, id: id))
        let reader = manager.openTabs[0].viewModel
        if kind == "backend-mismatch" || kind == "work-mismatch" {
            check(g, "foreign pending preference refused synchronously",
                  selection(manager.fixtureCapture()[0]) == nil)
        }
        try await loaded(reader)
        let custom = kind == "empty-tree" || kind == "opaque-empty-id"
        check(g, "actual available structure determines restored selection",
              reader.tocViewModel.selectedStructureID == target, red: custom)
        check(g, "resolved actual selection replaces durable preference",
              has(manager.fixtureCapture()[0], id, target), red: true)
        check(g, "fallback leaves current original source in place", reader.currentDestination?.sectionLocator == locator(id))
        if kind == "empty-tree" {
            check(g, "valid empty structure keeps both tree and navigation empty",
                  reader.tocViewModel.tocNodes.isEmpty && reader.navigationItems.isEmpty, red: true)
            reader.loadTOC(book: reader.currentBook!)
            try await wait("Explicit reload finishes") { !reader.tocViewModel.isLoading }
            check(g, "loaded explicit reload still resolves original first structure", reader.tocViewModel.selectedStructureID == "primary")
        }
        if kind == "opaque-empty-id" {
            check(g, "opaque empty provider identifier remains usable",
                  reader.navigationItems == items(id, alternate: true), red: true)
        }
    }

    static func stale(_ id: BackendID) async throws {
        let g = id.rawValue + ".stale"
        let seedBook = activate(id), key = BackendCoordinator.key(locator(id))
        let reader = ReaderViewModel(book: seedBook)
        var state = ReaderState(); state.currentBook = seedBook; state.currentLocator = locator(id)
        let old = try seeded(state, backend: id, key: work(id), structure: "alternate")
        let latest = try seeded(state, backend: id, key: work(id), structure: "empty")
        let source = latest.currentBook!
        backend.holdStructures.insert(key)
        guard reader.beginMacBackendRestore(from: old) != nil else { throw SetupError.failed("Original backend restore admission: old") }
        try await wait("First original restore held") { backend.heldStructures.values.filter { $0.key == key }.count == 1 }
        let firstID = backend.heldStructures.keys.max()!
        guard reader.beginMacBackendRestore(from: latest) != nil else { throw SetupError.failed("Original backend restore admission: latest") }
        try await wait("Replacement original restore held") { backend.heldStructures.values.filter { $0.key == key }.count == 2 }
        let latestID = backend.heldStructures.keys.max()!
        backend.releaseStructureRequest(latestID)
        try await wait("Latest original restore publishes") { !reader.tocViewModel.isLoading }
        check(g, "latest equal-source restore wins before old completion", reader.tocViewModel.selectedStructureID == "empty", red: true)
        check(g, "original macOS state capture saves latest selection", has(encodedState(reader), id, "empty"), red: true)
        backend.releaseStructureRequest(firstID); backend.holdStructures.remove(key); await settle()
        check(g, "late cancelled generation cannot overwrite current choice", reader.tocViewModel.selectedStructureID == "empty", red: true)
        check(g, "late old completion preserves current source and loaded state",
              reader.currentBook === source && reader.tocViewModel.loadingStatus == .loaded && !reader.tocViewModel.isLoading)
        let other = book(id, other: true); configure(id, other: true)
        reader.currentBook = other
        var next = ReaderState(); next.currentBook = other
        next = try seeded(next, backend: id, key: work(id), structure: "alternate")
        guard reader.beginMacBackendRestore(from: next) != nil else { throw SetupError.failed("Original backend restore admission: next") }
        try await wait("Changed original source resolves") { !reader.tocViewModel.isLoading }
        check(g, "prior work preference cannot select same-named foreign structure", reader.tocViewModel.selectedStructureID == "primary")
        check(g, "new source capture is bound to new work", has(encodedState(reader), id, "primary", other: true), red: true)
    }

    static func migration(_ id: BackendID) async throws {
        let g = id.rawValue + ".legacy-migration"
        let source = activate(id)
        var state = ReaderState(); state.currentBook = source; state.currentLocator = locator(id)
        state.expandedNodeIDs = [10, 30]; state.sidebarScrollPosition = CGPoint(x: 0, y: 59)
        state = try seeded(state, backend: id, key: work(id), structure: "alternate")
        let legacyBytes = try JSONEncoder().encode(state)
        let states = root.appendingPathComponent("Maktabah/States")
        try FileManager.default.createDirectory(at: states, withIntermediateDirectories: true)
        let legacy = states.appendingPathComponent("viewer_state.json")
        iOSReaderSessionManager.shared.clearSession()
        try legacyBytes.write(to: legacy)
        guard let migrated = iOSReaderSessionManager.shared.loadSession(), migrated.tabs.count == 1 else {
            throw SetupError.failed("Original legacy migration returned no tab")
        }
        check(g, "original legacy ReaderState migration carries durable choice", has(migrated.tabs[0], id, "alternate"), red: true)
        check(g, "migration preserves sidebar and provider locator",
              migrated.tabs[0].expandedNodeIDs == [10, 30] && migrated.tabs[0].backendLocator == locator(id))
        let manager = iOSNavigationManager(); manager.fixtureRestore(migrated)
        try await loaded(manager.openTabs[0].viewModel)
        check(g, "migrated original cold tab restores alternate", manager.openTabs[0].viewModel.tocViewModel.selectedStructureID == "alternate", red: true)
        let canonical = try JSONDecoder().decode(iOSReaderSession.self,
            from: Data(contentsOf: states.appendingPathComponent("ios_reader_session.json")))
        check(g, "original migration writer retained choice on disk", has(canonical.tabs[0], id, "alternate"), red: true)
        check(g, "migration did not overwrite its legacy source bytes", try Data(contentsOf: legacy) == legacyBytes)
    }

    static func sourceChanges(_ id: BackendID) async throws {
        let g = id.rawValue + ".source"
        let reader = fresh(id)
        reader.loadInitialContent(); try await loaded(reader)
        reader.tocViewModel.selectStructure(id: "alternate")
        let originalBook = reader.currentBook!
        let originalRoots = roots(reader.tocViewModel)
        let key = BackendCoordinator.key(locator(id, 1))
        let count = backend.structuresCount(key)
        reader.currentBook = book(id)
        check(g, "replacement owner is a distinct actual book", reader.currentBook !== originalBook && reader.currentBook?.id == originalBook.id)
        reader.loadBackendContent(locator(id, 2)); try await loaded(reader)
        check(g, "equal-value new book reloads the original TOC", backend.structuresCount(key) == count + 1 && roots(reader.tocViewModel) != originalRoots)
        check(g, "new book uses its first structure", reader.tocViewModel.selectedStructureID == "primary")

        reader.tocViewModel.selectStructure(id: "alternate")
        let generationRoots = roots(reader.tocViewModel)
        let generationCount = backend.structuresCount(key)
        backend.generation &+= 1
        reader.loadBackendContent(locator(id, 1)); try await loaded(reader)
        check(g, "new provider generation reloads", backend.structuresCount(key) == generationCount + 1 && roots(reader.tocViewModel) != generationRoots)
        check(g, "new generation does not retain old alternate", reader.tocViewModel.selectedStructureID == "primary")

        reader.tocViewModel.selectStructure(id: "alternate")
        let retainedCallback = reader.tocViewModel.onStructureChanged
        let savedItems = reader.navigationItems
        reader.currentBook = book(id, other: true)
        retainedCallback?([])
        check(g, "old callback cannot clear another actual book", reader.navigationItems == savedItems)
        configure(id, other: true)
        reader.loadBackendContent(locator(id, 1, other: true)); try await loaded(reader)
        check(g, "changed work publishes original destination", reader.currentDestination?.sectionLocator == locator(id, 1, other: true))
        check(g, "changed work publishes its own navigation", reader.navigationItems == items(id, other: true), red: true)
        let cleanCount = backend.structuresCount(BackendCoordinator.key(locator(id, 1, other: true)))
        reader.tocViewModel.cleanUp()
        reader.loadBackendContent(locator(id, 2, other: true)); try await loaded(reader)
        check(g, "cleanup retires TOC reuse", backend.structuresCount(BackendCoordinator.key(locator(id, 1, other: true))) == cleanCount + 1)
    }
    static func roots(_ model: BookTOCViewModel) -> [ObjectIdentifier] {
        model.tocNodes.map(ObjectIdentifier.init)
    }

    static func fresh(_ id: BackendID, root: Bool = false, other: Bool = false) -> ReaderViewModel {
        precondition(!root)
        let source = activate(id, other: other)
        return ReaderViewModel(book: source)
    }

    static func pendingSourceChanges(_ id: BackendID) async throws {
        for kind in ["book-owner", "locator", "cleanup"] {
            let g = id.rawValue + ".pending-" + kind
            _ = activate(id)
            let document = ReaderDocumentTab(backend: id, session: try sessionTab(id))
            let tab = try workspace.fixtureHydrate(document)
            let reader = tab.viewModel
            if kind == "book-owner" { reader.currentBook = book(id) }
            if kind == "locator" {
                configure(id, other: true)
                reader.currentBook!.backendLocator = locator(id, other: true)
            }
            if kind == "cleanup" { reader.tocViewModel.cleanUp() }
            reader.loadInitialContent()
            try await loaded(reader)
            check(g, "retired pending owner cannot choose an old alternate", reader.tocViewModel.selectedStructureID == "primary")
            check(g, "current provider still publishes its actual available structure",
                  reader.tocViewModel.hasCurrentNavigationStructure(for: reader.currentBook!))
            check(g, "fresh captured preference follows the accepted owner",
                  has(captured(reader, id: id), id, "primary", other: kind == "locator"), red: true)
        }
    }


    static func refusedMacRestore(_ id: BackendID, pending: Bool, kind: String) async throws {
        let g = id.rawValue + ".refusal-" + (pending ? "pending-" : "live-") + kind
        let reader = fresh(id)
        let liveBook = reader.currentBook!
        if pending {
            var initial = ReaderState(); initial.currentBook = liveBook; initial.currentLocator = locator(id)
            initial = try seeded(initial, backend: id, key: work(id), structure: "alternate")
            reader.restoreTOCStructureSelection(initial.selectedTOCStructure)
        } else {
            reader.loadInitialContent(); try await loaded(reader)
            reader.tocViewModel.selectStructure(id: "alternate")
        }
        let before = try JSONSerialization.data(withJSONObject: object(encodedState(reader)), options: [.sortedKeys])
        let oldRoots = roots(reader.tocViewModel), oldNavigation = reader.navigationItems
        let oldToken = reader.loadedBackendContentToken, oldContent = reader.contentText
        let structureCount = backend.structureRequests.count, navigationCount = backend.navigationRequests.count
        let destination = book(id, other: true)
        var rejected = ReaderState(); rejected.currentBook = destination; rejected.currentID = 10
        if kind == "no-backend" {
            destination.backendLocator = nil
            rejected.currentLocator = nil
        } else if kind == "wrong-backend" {
            let foreign: BackendID = id == .otzaria ? .sefaria : .otzaria
            rejected.currentLocator = .init(backend: foreign, workKey: work(id, other: true),
                position: .canonicalRef("foreign 1"))
        } else if kind == "wrong-work" {
            rejected.currentLocator = locator(id)
        } else { throw SetupError.failed("Unknown refusal kind") }
        rejected = try seeded(rejected, backend: id, key: work(id, other: true), structure: "empty")
        let load = reader.beginMacBackendRestore(from: rejected)
        check(g, "original pre-adoption content predicate rejects the restore", load == nil)
        check(g, "rejection preserves the actual live book and content authority",
              reader.currentBook === liveBook && reader.loadedBackendContentToken == oldToken && reader.contentText == oldContent)
        let after = try JSONSerialization.data(withJSONObject: object(encodedState(reader)), options: [.sortedKeys])
        check(g, "rejection preserves the complete exported live selection and state", before == after, red: true)
        check(g, "rejection neither republishes TOC nor schedules provider work",
              roots(reader.tocViewModel) == oldRoots && reader.navigationItems == oldNavigation
              && backend.structureRequests.count == structureCount && backend.navigationRequests.count == navigationCount)
        reader.loadInitialContent(); try await loaded(reader)
        check(g, "the prior current or pending owner still resolves and exports its alternate",
              reader.currentBook === liveBook && reader.tocViewModel.selectedStructureID == "alternate"
              && has(encodedState(reader), id, "alternate"), red: true)
        reader.tocViewModel.cleanUp()
    }

    static func main() async {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        root = URL(fileURLWithPath: CommandLine.arguments[2])
        let identity = root.appendingPathComponent("identity.sqlite")
        do {
            guard RegressionStorage.suite.hasPrefix("org.otzaria.component.toc.restore."),
                  ProcessInfo.processInfo.environment["OTZ_TOC_RESTORE_ROOT"] == root.path,
                  !FileManager.default.fileExists(atPath: identity.path) else { throw SetupError.failed("Fresh owned namespaces required") }
            try LegacyIdentityRegistry.shared.activateSharedStorage(at: identity, mayMigrate: true)
            for id in BackendID.allCases {
                for pending in [false, true] {
                    for kind in ["no-backend", "wrong-backend", "wrong-work"] {
                        try await refusedMacRestore(id, pending: pending, kind: kind)
                    }
                }
            }
            registry = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
            check("health", "original SQLite identity writer is quiescent",
                  registry?.sharedStorageActive == true && registry?.isQuiescent == true)
            check("health", "all controlled provider continuations retired", backend.heldStructures.isEmpty && backend.heldNavigation.isEmpty)
            let defaults = UserDefaults(suiteName: RegressionStorage.suite)!
            check("health", "real identity store did not fall back to defaults",
                  (defaults.persistentDomain(forName: RegressionStorage.suite) ?? [:]).isEmpty)
            defaults.removePersistentDomain(forName: RegressionStorage.suite)
        } catch { setupErrors.append(String(reflecting: error)) }
        let value = Evidence(checks: checks, setupErrors: setupErrors, structureRequests: backend.structureRequests,
            navigationRequests: backend.navigationRequests, pendingStructures: backend.heldStructures.count,
            pendingNavigation: backend.heldNavigation.count, registry: registry,
            qualification: "Actual original TOC/content/codec/session-writer/Store/persistence and source-bound original restoration declarations. Controlled transport/catalog/UI carrier and selected iOS setter arm. No app, mounted UI, live providers, native cold-launch or release acceptance.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(value).write(to: output)
        } catch { print(error); exit(2) }
        let failed = checks.filter { !$0.passed }
        print("\(checks.count - failed.count) PASS / \(failed.count) FAIL; \(setupErrors.count) setup errors")
        for value in failed { print("FAIL \(value.group): \(value.name)") }
        for value in setupErrors { print("SETUP \(value)") }
        exit(failed.isEmpty && setupErrors.isEmpty && !checks.isEmpty ? 0 : 1)
    }
}
