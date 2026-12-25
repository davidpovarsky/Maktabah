import XCTest
@testable import Maayanot

/// A saved tab whose book is gone used to refuse its whole library, or its whole study group, at every try
/// (FORK_DECISIONS: "A missing book takes its own tab, not the library"). The catalogue here is made up.
@MainActor
final class MissingBookSwitchTests: XCTestCase {
    private static let target = BackendID.sefariaEmbedded
    private var manager: iOSNavigationManager!
    private var savedSnapshot: Data?
    private var folder: URL!

    override func setUp() async throws {
        savedSnapshot = BackendNavigationAdapter.shared.retrieveBackendSessionSnapshot(backend: Self.target)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("missing-book-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        manager = iOSNavigationManager()
        manager.temporaryLibrarySession = true // nothing of these tests may reach the saved session
    }

    /// Leftovers of made-up books in a library's saved session have already failed another test.
    override func tearDown() async throws {
        manager.clearAllTabs(persistActiveState: false)
        BackendCoordinator.shared.removeSwitchParticipant(manager)
        manager = nil
        BackendNavigationAdapter.shared.resetTransition()
        if let savedSnapshot {
            try BackendNavigationAdapter.shared.saveBackendSessionSnapshot(backend: Self.target, sessionData: savedSnapshot)
        } else {
            _ = try BackendNavigationAdapter.shared.clearBackendSessionSnapshot(backend: Self.target)
        }
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: The decision

    func testOnlyAWholeIndexCallsABookMissing() {
        func standing(_ key: String?, _ keys: Set<String>, whole: Bool, onDevice: Bool = false) -> SavedBookStanding {
            .ofUnresolved(workKey: key, index: .init(workKeys: keys, isComplete: whole), isOnDevice: onDevice)
        }
        XCTAssertEqual(standing("Exodus", ["Genesis"], whole: true), .missing)
        XCTAssertEqual(standing("Exodus", ["Genesis"], whole: false), .unconfirmed, "Offline: only downloaded books are listed")
        XCTAssertEqual(SavedBookStanding.ofUnresolved(workKey: "Exodus", index: nil), .unconfirmed, "Still loading")
        XCTAssertEqual(standing("Exodus", [], whole: true), .unconfirmed, "An empty list is a failed read")
        XCTAssertEqual(standing("Exodus", ["Exodus"], whole: true), .unconfirmed, "There, under another number")
        XCTAssertEqual(standing("Exodus", ["Genesis"], whole: true, onDevice: true), .unconfirmed)
        XCTAssertEqual(standing(nil, ["Genesis"], whole: true), .unconfirmed)
    }

    // MARK: Switching to a library

    func testOneMissingBookKeepsTheOrderTheSelectedTabAndEveryPlace() async throws {
        let saved = ["Test Book A", "Test Book Gone", "Test Book C"].enumerated().map { tab($1, number: $0 + 1) }
        try await enter(saved, active: saved[1].id, listed: [saved[0], saved[2]], whole: true)

        XCTAssertEqual(manager.openTabs.map(\.id), saved.map(\.id))
        XCTAssertEqual(manager.activeTabId, saved[1].id)
        XCTAssertEqual(manager.openTabs.map(\.viewModel.savedBookIsMissing), [false, true, false])
        XCTAssertEqual(manager.openTabs[1].book.title, saved[1].bookTitle)
        XCTAssertEqual(phase(1), .missingBook)

        // The empty page reports the top of the page; that must not become the saved place.
        manager.openTabs[1].viewModel.fetchScrollPosition = { .zero }
        let written = try savedAgain()
        XCTAssertEqual(written.map(\.id), saved.map(\.id))
        XCTAssertEqual(written[1], saved[1], "The missing book's tab is saved word for word")
        XCTAssertEqual(written.map(\.scrollPosition), saved.map(\.scrollPosition))
        XCTAssertEqual(written.map(\.locator), saved.map(\.locator))
    }

    /// The selected tab loads first, picked by its place in the row: a missing book must keep its place there too.
    func testTabsBehindAMissingBookLoadTheirOwnBooks() async throws {
        let saved = ["Test Book Gone", "Test Book A", "Test Book C"].enumerated().map { tab($1, number: $0 + 1) }
        try await enter(saved, active: saved[2].id, listed: [saved[1], saved[2]], whole: true)

        let readers = manager.openTabs.map(\.viewModel)
        XCTAssertEqual(readers.map(\.savedBookIsMissing), [true, false, false])
        XCTAssertEqual(readers.map { $0.currentBook?.title }, saved.map(\.bookTitle))
        XCTAssertEqual(readers.map { $0.currentDestination?.sectionLocator.workKey }, [nil, "Test Book A", "Test Book C"])
        XCTAssertEqual(manager.selectedBook?.title, "Test Book C")
    }

    func testAnIncompleteIndexNeverCallsABookMissing() async throws {
        let saved = [tab("Test Book A", number: 1), tab("Test Book Online", number: 2)]
        try await enter(saved, active: saved[1].id, listed: [saved[0]], whole: false)

        XCTAssertEqual(manager.openTabs.map(\.id), saved.map(\.id), "The library opens, with every tab")
        XCTAssertFalse(manager.openTabs[1].viewModel.savedBookIsMissing)
        XCTAssertNotEqual(phase(1), .missingBook)
        XCTAssertEqual(try savedAgain()[1], saved[1])
    }

    func testABookThatCameBackOpensAtItsPlace() async throws {
        let saved = [tab("Test Book Gone", number: 1)]
        try await enter(saved, active: saved[0].id, listed: [tab("Test Book A", number: 2)], whole: true)
        XCTAssertTrue(manager.openTabs[0].viewModel.savedBookIsMissing)
        let kept = try savedAgain()

        try await enter(kept, active: kept[0].id, listed: saved, whole: true)
        let reader = manager.openTabs[0].viewModel
        XCTAssertNil(reader.unopenedTab)
        XCTAssertEqual(reader.readerState.scrollPosition, saved[0].scrollPosition)
        XCTAssertEqual(reader.readerState.currentLocator, saved[0].locator)
    }

    // MARK: A study group

    func testAStudyGroupOpensWithOneMissingBookAndKeepsIt() async throws {
        let saved = ["Test Book A", "Test Book Gone", "Test Book C"].enumerated().map { tab($1, number: $0 + 1) }
        try await withOpenLibrary(catalogue([saved[0], saved[2]], whole: true)) {
            let store = StudyWorkspaceStore(persistence: .init(url: folder.appendingPathComponent("workspace.json")),
                                            canonicalSessionURL: folder.appendingPathComponent("session.json"))
            try store.attach(scene: "test", legacyTabs: saved.map { .init(backend: Self.target, session: $0) }, activeID: saved[2].id)
            let group = try XCTUnwrap(store.snapshot?.groups.first)
            let other = try store.addGroup(profileID: group.profileID, name: "other")
            let adapter = StudyWorkspaceNavigationAdapter(sceneID: "test", store: store)

            try await adapter.switchGroup(to: group.id, manager: manager)
            XCTAssertEqual(manager.openTabs.map(\.id), saved.map(\.id))
            XCTAssertEqual(manager.activeTabId, saved[2].id)
            XCTAssertEqual(manager.openTabs.map(\.viewModel.savedBookIsMissing), [false, true, false])
            try await adapter.switchGroup(to: other, manager: manager)

            let kept = try XCTUnwrap(store.snapshot?.groups.first { $0.id == group.id })
            XCTAssertEqual(kept.tabs.map(\.id), saved.map(\.id))
            XCTAssertEqual(kept.tabs[1].session, saved[1])
            XCTAssertEqual(kept.tabs.map(\.session.scrollPosition), saved.map(\.scrollPosition))
        }
    }

    // MARK: Helpers

    private func tab(_ key: String, number: Int) -> iOSReaderTabSession {
        .init(bookId: -9000 - number, bookTitle: key,
              backendLocator: .init(backend: Self.target, workKey: key, position: .canonicalRef(key)),
              locator: .init(backend: Self.target, workKey: key, position: .canonicalRef("\(key) \(number)")),
              scrollPosition: CGPoint(x: 0, y: 100 * number))
    }

    private func catalogue(_ tabs: [iOSReaderTabSession], whole: Bool) -> LibraryCatalogSnapshot {
        let nodes = tabs.compactMap { tab -> LibraryCatalogNode? in
            guard let locator = tab.backendLocator else { return nil }
            let work = LibraryWork(locator: locator, title: locator.workKey, heTitle: nil, categories: [], description: nil)
            CrossBackendBookIdentityIndex.shared.register(work, canonicalID: tab.bookId)
            return .init(id: locator.workKey, kind: .work, title: locator.workKey, heTitle: nil, work: work, children: [])
        }
        return .init(nodes: nodes, origin: whole ? .sourceCatalog : .installedSubset)
    }

    private struct InventedLibrary: LibraryCatalogSnapshotProviding {
        let snapshot: LibraryCatalogSnapshot
        func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] { snapshot.nodes }
        func catalogSnapshot(forceRefresh: Bool) async throws -> LibraryCatalogSnapshot { snapshot }
    }

    /// A group follows the open library and reads its catalogue itself; one prepared around it is refused, as
    /// another window's would be. So the invented library is the open one, and the app's own is put back.
    private func withOpenLibrary(_ snapshot: LibraryCatalogSnapshot, _ body: () async throws -> Void) async throws {
        let coordinator = BackendCoordinator.shared, before = coordinator.activeBackendID
        coordinator.register(.init(id: Self.target, sourceDescription: "invented", capabilities: [.catalog],
            catalog: InventedLibrary(snapshot: snapshot), usesNativeMaayanotDataPath: false, invalidateTransientState: {}))
        var failure: Error?
        do {
            try coordinator.commitChecked(Self.target)
            try await body()
        } catch { failure = error }
        BackendComposition.registerAll(with: coordinator)
        coordinator.commit(before)
        if let failure { throw failure }
    }

    /// The two steps of the real switch, without changing the test host's own library.
    private func enter(_ tabs: [iOSReaderTabSession], active: UUID, listed: [iOSReaderTabSession], whole: Bool) async throws {
        manager.clearAllTabs(persistActiveState: false)
        let session = iOSReaderSession(activeTabId: active, tabs: tabs, backend: Self.target.rawValue)
        try BackendNavigationAdapter.shared.saveBackendSessionSnapshot(
            backend: Self.target, sessionData: JSONEncoder().encode(session))
        try await ChavrusaTextTargetBackendBookResolver.shared.withPreparedCatalog(
            catalogue(listed, whole: whole), in: Self.target) {
            let transition = try manager.prepareTransition(from: .otzaria, to: Self.target, token: 1)
            manager.publishTransition(to: Self.target, transition: transition)
        }
    }

    /// What leaving the library writes. Entering the other one is not under test and may refuse.
    private func savedAgain() throws -> [iOSReaderTabSession] {
        _ = try? manager.prepareTransition(from: Self.target, to: .otzaria, token: 2)
        let data = try XCTUnwrap(BackendNavigationAdapter.shared.retrieveBackendSessionSnapshot(backend: Self.target))
        return try JSONDecoder().decode(iOSReaderSession.self, from: data).tabs
    }

    private func phase(_ index: Int) -> ReaderLoadingPhase {
        let reader = manager.openTabs[index].viewModel
        return .of(contentIsEmpty: reader.contentText.isEmpty, state: reader.state, bookIsMissing: reader.savedBookIsMissing)
    }
}
