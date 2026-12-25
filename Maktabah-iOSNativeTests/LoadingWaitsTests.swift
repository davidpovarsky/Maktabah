import os
import XCTest
@testable import Maktabah

/// What is ready must not wait for what is slow (FORK_DECISIONS: text before contents).
@MainActor
final class LoadingWaitsTests: XCTestCase {
    private let genesis = LibraryWork(
        locator: TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis")),
        title: "Genesis", heTitle: nil, categories: [], description: nil)

    private func coordinator(_ navigation: HeldNavigation) throws -> BackendCoordinator {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "LoadingWaitsTests"))
        defaults.removePersistentDomain(forName: "LoadingWaitsTests")
        let coordinator = BackendCoordinator(defaults: defaults, initialBackend: .sefaria)
        coordinator.register(LibraryBackendRegistration(id: .sefaria, sourceDescription: "held", capabilities: [],
            navigation: navigation, usesNativeMaayanotDataPath: false, invalidateTransientState: {}))
        return coordinator
    }

    func testFirstUnitIsKnownWhileTheContentsAreHeld() async throws {
        let navigation = HeldNavigation()
        let coordinator = try coordinator(navigation)
        let contents = Task { try await coordinator.navigationStructures(for: genesis) }
        let unit = try await coordinator.firstReadingUnit(for: genesis)
        XCTAssertEqual(unit.position, .canonicalRef("Genesis 1"))
        let open = await navigation.isOpen
        XCTAssertFalse(open, "the contents were still on their way")
        await navigation.release()
        let structures = try await contents.value
        XCTAssertEqual(structures.map(\.id), ["primary"])
    }

    /// Hidden tabs used to be asked for in their stored order, before the one on screen.
    func testTheTabOnScreenLoadsFirst() {
        XCTAssertEqual(ReaderSessionRestoreCoordinator.loadOrder(of: ["a", "b", "c"], active: "c"), [2, 0, 1])
        XCTAssertEqual(ReaderSessionRestoreCoordinator.loadOrder(of: ["a", "b"], active: "gone"), [0, 1])
        XCTAssertEqual(ReaderSessionRestoreCoordinator.loadOrder(of: [String](), active: nil), [])
    }

    func testOneFailingLibraryKeepsTheOthersOpeningWords() async throws {
        let answers: [String: String] = try await MaayanotTorahInspectorSession.answers(
            from: [.sefaria: ["Genesis"], .otzaria: ["Rashi"]]) { backend, values in
            if backend == .sefaria { throw URLError(.timedOut) }
            return Dictionary(uniqueKeysWithValues: values.map { ($0, "words") })
        }
        XCTAssertEqual(answers, ["Rashi": "words"])
    }

    /// The books are already on the device; only the dates for a later update
    /// check are missing, and the installation used to be thrown away for them.
    func testDownloadedBooksDoNotNeedTheUpdateDates() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RefusingProtocol.self]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let base = try XCTUnwrap(URL(string: "https://loading-waits.invalid"))
        let updates = SefariaUpdateManager(configuration: .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 5),
            client: SefariaHTTPClient(session: URLSession(configuration: configuration)),
            paths: SefariaOfflinePaths(root: folder))
        do {
            _ = try await updates.snapshot(for: ["Genesis"])
            XCTFail("the service refuses")
        } catch {}
        let dates = try await updates.snapshotIfAvailable(for: ["Genesis"])
        XCTAssertEqual(dates, [:])
    }

    /// The whole path of the app: the reader shows the first chapter while the
    /// service still holds the contents, and a book left behind changes nothing.
    func testTheReaderShowsTextWhileTheContentsAreHeld() async throws {
        let coordinator = BackendCoordinator.shared, before = coordinator.activeBackendID
        if before != .sefaria { try coordinator.commitChecked(.sefaria) }
        URLProtocol.registerClass(HeldContentsProtocol.self)
        defer {
            HeldContentsProtocol.release()
            URLProtocol.unregisterClass(HeldContentsProtocol.self)
            if before != .sefaria { coordinator.commit(before) }
        }
        func book(_ id: Int, _ title: String) -> BooksData {
            BooksData(id: id, title: title,
                      backendLocator: TextLocator(backend: .sefaria, workKey: title, position: .canonicalRef(title)))
        }
        let run = UUID().uuidString.prefix(8)
        let first = "Held Book One \(run)", second = "Held Book Two \(run)"
        let reader = ReaderViewModel(book: book(990_001, first))
        reader.recordHistory = false
        let started = Date()
        reader.loadInitialContent()
        await shown { [weak reader] in reader?.contentText.contains("text of \(first) 1") == true }
        print("MEASURE text shown after \(Date().timeIntervalSince(started)) s, contents answered: \(HeldContentsProtocol.answered)")
        XCTAssertEqual(HeldContentsProtocol.answered, 0)

        reader.currentBook = book(990_002, second)
        reader.loadInitialContent()
        await shown { [weak reader] in reader?.contentText.contains("text of \(second) 1") == true }
        HeldContentsProtocol.release()
        await shown { HeldContentsProtocol.answered > 0 }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(reader.contentText.contains("text of \(second) 1"))
        XCTAssertFalse(reader.contentText.contains(first))
    }

    // MARK: Shelves, downloaded marks and the source switch

    /// The scan opens every downloaded archive. It marks books; it is not the shelves.
    func testTheShelvesDoNotWaitForTheScanOfDownloadedBooks() async throws {
        let source = StandInSource()
        try await standIn([.sefaria: source]) { coordinator in
            source.hold(.scan)
            let model = LibraryViewModel()
            try coordinator.commitChecked(.sefaria)
            await self.shown { if case .loaded = model.state { return model.loadedBackendID == .sefaria }; return false }
            XCTAssertFalse(model.rootCategories.isEmpty)
            XCTAssertTrue(model.managesOfflineWorks, "download buttons and the selection stay before the scan ends")
            let book = try XCTUnwrap(LibraryCatalogStore.shared.booksById.values.first)
            XCTAssertFalse(model.isBookDownloaded(book))
            source.release(.scan)
            await self.shown { model.isBookDownloaded(book) }
        }
    }

    func testAFailedCatalogueStillShowsItsError() async throws {
        let source = StandInSource()
        try await standIn([.sefaria: source]) { coordinator in
            source.fail(.catalog)
            let model = LibraryViewModel()
            try coordinator.commitChecked(.sefaria)
            await self.shown { if case .error = model.state { return true }; return false }
        }
    }

    /// The library being left used to be loaded again before the switch.
    func testASourceSwitchDoesNotWaitForTheLibraryItLeaves() async throws {
        let leaving = StandInSource(), next = StandInSource(.sefariaEmbedded)
        try await standIn([.sefaria: leaving, .sefariaEmbedded: next]) { coordinator in
            try coordinator.commitChecked(.sefaria)
            let model = LibraryViewModel()
            Task { await model.loadLibrary() }
            await self.shown { LibraryCatalogStore.shared.loadedBackendID == .sefaria }
            leaving.hold(.catalog)
            let asked = leaving.count(.catalog)
            let manager = iOSNavigationManager()
            coordinator.addSwitchParticipant(manager)
            defer { coordinator.removeSwitchParticipant(manager) }
            let left = self.expectation(description: "the switch ended without the library it leaves")
            var refusal: Error?
            Task {
                do { try await coordinator.commitCheckedAsync(.sefariaEmbedded) } catch { refusal = error }
                left.fulfill()
            }
            await self.fulfillment(of: [left], timeout: 30)
            XCTAssertNil(refusal)
            XCTAssertEqual(coordinator.activeBackendID, .sefariaEmbedded)
            XCTAssertEqual(leaving.count(.catalog), asked)
            await self.shown { LibraryCatalogStore.shared.loadedBackendID == .sefariaEmbedded }
        }
    }

    // MARK: Offline packages

    /// Before the online list arrives nothing on the screen is marked, and
    /// "Apply" would have deleted every downloaded package.
    func testApplyBeforeTheListArrivesDeletesNothing() async throws {
        let source = StandInSource()
        try await standIn([.sefaria: source]) { coordinator in
            source.hold(.packages)
            try coordinator.commitChecked(.sefaria)
            let model = OfflineLibraryManagementViewModel()
            model.load()
            await self.shown { model.installed == ["Talmud"] }
            XCTAssertTrue(model.isLoadingList)
            model.apply()
            XCTAssertFalse(model.isWorking)
            // A check for updates must not end the loading of the list either.
            model.checkForUpdates()
            source.release(.packages)
            await self.shown { model.packages.map(\.id) == ["Talmud"] }
            XCTAssertEqual(source.removed, [])
            XCTAssertNil(model.errorMessage)
            XCTAssertEqual(model.selected, ["Talmud"])
            // A real choice of the user still removes.
            model.toggle("Talmud")
            model.apply()
            await self.shown { source.removed == ["Talmud"] }
        }
    }

    func testAPackageTheListNoLongerNamesIsKept() {
        let listed = OfflinePackage(id: "Tanakh", title: "Tanakh", heTitle: nil, parentID: nil,
                                    compressedSize: 1, indexTitles: nil, isCompleteLibrary: false)
        XCTAssertEqual(OfflineLibraryManagementViewModel.removals(
            installed: ["Tanakh", "Old"], selected: [], packages: [listed]), ["Tanakh"])
    }

    // MARK: Downloads

    private func downloads(_ answers: [String: (Int, String)]) -> (SefariaHTTPClient, SefariaNetworkConfiguration, SefariaOfflinePaths) {
        ScriptedProtocol.answers.withLock { $0 = answers }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedProtocol.self]
        let base = URL(string: "https://loading-waits.invalid")!
        return (SefariaHTTPClient(session: URLSession(configuration: configuration)),
                .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 5),
                SefariaOfflinePaths(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }

    /// The service may answer "still preparing" for ever.
    func testABundleThatIsNeverReadyEndsInAnError() async {
        let (client, configuration, paths) = downloads(["/makeBundle": (202, "{}")])
        let service = SefariaBundleDownloadService(configuration: configuration, client: client, paths: paths,
            pollInterval: .milliseconds(10), longestPreparation: .milliseconds(200))
        do {
            _ = try await service.download(workKeys: ["Genesis"]) { _ in }
            XCTFail("nothing was prepared")
        } catch { XCTAssertEqual(error as? LibraryBackendError, .httpStatus(503)) }
    }

    func testUpdatesOfSingleBooksDoNotNeedThePackageList() async throws {
        let (client, configuration, paths) = downloads([
            "last_updated.json": (200, #"{"schema_version": "7", "titles": {"Genesis": "2", "Berakhot": "2"}}"#),
            "packages.json": (404, "")])
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: paths.root) }
        var state = SefariaInstalledState(standaloneWorks: ["Genesis": .init(
            title: "Genesis", installedAt: Date(), lastUpdated: "1", archiveFilename: "Genesis.zip")])
        try JSONEncoder().encode(state).write(to: paths.state)
        let updates = SefariaUpdateManager(configuration: configuration, client: client, paths: paths)
        let single = try await updates.availableUpdates()
        XCTAssertEqual(single.changedWorkCount, 1)

        // With a package, the kept copy of the list stands in for the missing one.
        state.packages["Talmud"] = .init(id: "Talmud", installedAt: Date(), schemaVersion: "7", bundlePaths: [],
                                         titleUpdates: ["Berakhot": "1"])
        try JSONEncoder().encode(state).write(to: paths.state)
        do { _ = try await updates.availableUpdates(); XCTFail("no list at all") } catch {}
        try Data(#"[{"en": "Talmud", "size": 1, "indexes": ["Berakhot"]}]"#.utf8).write(to: paths.manifestCache)
        let both = try await updates.availableUpdates()
        XCTAssertEqual(both.changedWorkCount, 2)
        XCTAssertEqual(both.affectedPackageIDs, ["Talmud"])
    }

    /// Runs with invented libraries in place of the app's, then puts those back.
    private func standIn(_ sources: [BackendID: StandInSource],
                         _ body: (BackendCoordinator) async throws -> Void) async throws {
        let coordinator = BackendCoordinator.shared, before = coordinator.activeBackendID
        if before != .otzaria { try coordinator.commitChecked(.otzaria) }
        for (id, source) in sources {
            coordinator.register(.init(id: id, sourceDescription: "stand-in", capabilities: [.catalog, .offlineLibrary],
                catalog: source, offline: source, offlineWorks: source,
                usesNativeMaayanotDataPath: false, invalidateTransientState: {}))
        }
        var failure: Error?
        do { try await body(coordinator) } catch { failure = error }
        sources.values.forEach { $0.releaseAll() }
        coordinator.commit(.otzaria)
        BackendComposition.registerAll(with: coordinator)
        if before != .otzaria { coordinator.commit(before) }
        if let failure { throw failure }
    }

    /// XCTest may drop the predicate off the main thread, where a reader must not end.
    private func shown(_ condition: @escaping @MainActor () -> Bool) async {
        let predicate = NSPredicate { _, _ in MainActor.assumeIsolated { condition() } }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 30)
    }

    /// Answers for the invented books only; everything else goes to the network as usual.
    private final class HeldContentsProtocol: URLProtocol {
        private struct State { var open = false; var answered = 0; var waiting: [HeldContentsProtocol] = [] }
        private static let state = OSAllocatedUnfairLock(uncheckedState: State())
        static var answered: Int { state.withLock { $0.answered } }

        static func release() {
            let waiting = state.withLockUnchecked { state in
                state.open = true
                defer { state.waiting = [] }
                return state.waiting
            }
            waiting.forEach { $0.answerContents() }
        }

        override class func canInit(with request: URLRequest) -> Bool {
            request.url?.path.contains("Held Book") == true
        }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            let path = request.url!.path, name = request.url!.lastPathComponent
            if path.hasPrefix("/api/shape/") {
                let isHeld = Self.state.withLockUnchecked { state in
                    if !state.open { state.waiting.append(self) }
                    return !state.open
                }
                if !isHeld { answerContents() }
            } else if path.hasPrefix("/api/v2/raw/index/") {
                reply(["title": name, "categories": [String](), "schema": ["nodeType": "JaggedArrayNode",
                    "depth": 2, "addressTypes": ["Perek", "Pasuk"], "key": name] as [String: Any]] as [String: Any])
            } else if path.hasPrefix("/api/v3/texts/") {
                reply(["ref": name, "sectionRef": name, "indexTitle": String(name.dropLast(2)), "versions": [
                    ["title": name, "versionTitle": "v", "language": "he", "isSource": true,
                     "text": ["text of " + name]] as [String: Any]]] as [String: Any])
            } else {
                reply([String: Any](), status: 404)
            }
        }
        private func answerContents() {
            Self.state.withLock { $0.answered += 1 }
            reply([["title": request.url!.lastPathComponent, "isComplex": false, "chapters": [3, 2]] as [String: Any]])
        }
        private func reply(_ body: Any, status: Int = 200) {
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: body)) ?? Data())
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    private actor HeldNavigation: LibraryNavigationProviding {
        private(set) var isOpen = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        func release() {
            isOpen = true
            waiting.forEach { $0.resume() }
            waiting = []
        }
        func normalizedLocator(for input: String) async throws -> TextLocator {
            TextLocator(backend: .sefaria, workKey: input, position: .canonicalRef(input))
        }
        func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] { [] }
        func firstReadingUnit(for work: LibraryWork) async throws -> TextLocator {
            TextLocator(backend: .sefaria, workKey: work.locator.workKey, position: .canonicalRef(work.title + " 1"))
        }
        func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
            if !isOpen { await withCheckedContinuation { waiting.append($0) } }
            return [LibraryNavigationStructure(id: "primary", title: "Chapters", nodes: [])]
        }
    }

    /// One invented library; each of its answers can be held or made to fail.
    private final class StandInSource: LibraryCatalogProviding, OfflineLibraryProviding, OfflineWorkProviding {
        enum Part: Hashable { case catalog, scan, packages }
        private struct State {
            var held: Set<Part> = [], failing: Set<Part> = [], counts: [Part: Int] = [:], removed: Set<String> = []
            var waiting: [(Part, CheckedContinuation<Void, Never>)] = []
        }
        private let state = OSAllocatedUnfairLock(uncheckedState: State())
        private let id: BackendID
        init(_ id: BackendID = .sefaria) { self.id = id }
        var removed: Set<String> { state.withLockUnchecked { $0.removed } }
        func count(_ part: Part) -> Int { state.withLockUnchecked { $0.counts[part] ?? 0 } }
        func hold(_ part: Part) { state.withLockUnchecked { _ = $0.held.insert(part) } }
        func fail(_ part: Part) { state.withLockUnchecked { _ = $0.failing.insert(part) } }
        func release(_ part: Part) {
            let ready = state.withLockUnchecked { state in
                state.held.remove(part)
                defer { state.waiting.removeAll { $0.0 == part } }
                return state.waiting.filter { $0.0 == part }.map(\.1)
            }
            ready.forEach { $0.resume() }
        }
        func releaseAll() { [Part.catalog, .scan, .packages].forEach(release) }
        private func answer(_ part: Part) async throws {
            await withCheckedContinuation { continuation in
                let isHeld = state.withLockUnchecked { state in
                    state.counts[part, default: 0] += 1
                    if state.held.contains(part) { state.waiting.append((part, continuation)); return true }
                    return false
                }
                if !isHeld { continuation.resume() }
            }
            if state.withLockUnchecked({ $0.failing.contains(part) }) { throw URLError(.cannotConnectToHost) }
        }

        func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode] {
            try await answer(.catalog)
            let work = LibraryWork(locator: TextLocator(backend: id, workKey: "Stand In Book", position: .canonicalRef("Stand In Book")),
                                   title: "Stand In Book", heTitle: nil, categories: ["Shelf"], description: nil)
            return [LibraryCatalogNode(id: "shelf", kind: .category, title: "Shelf", heTitle: nil, work: nil, children: [
                LibraryCatalogNode(id: "book", kind: .work, title: work.title, heTitle: nil, work: work, children: [])])]
        }
        func installedWorkKeys() async -> Set<String> { try? await answer(.scan); return ["Stand In Book"] }
        func install(workKeys: Set<String>, progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws {}
        func remove(workKeys: Set<String>) async throws {}
        func packages(forceRefresh: Bool) async throws -> [OfflinePackage] {
            try await answer(.packages)
            return [OfflinePackage(id: "Talmud", title: "Talmud", heTitle: nil, parentID: nil,
                                   compressedSize: 1, indexTitles: nil, isCompleteLibrary: false)]
        }
        func installedPackageIDs() async -> Set<String> { Set(["Talmud"]).subtracting(removed) }
        func install(packageIDs: Set<String>, progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws {}
        func remove(packageIDs: Set<String>) async throws { state.withLockUnchecked { $0.removed.formUnion(packageIDs) } }
        func availableUpdates() async throws -> OfflineUpdateSummary { .init(changedWorkCount: 0, affectedPackageIDs: []) }
        func update(progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws {}
        func cancelInstall() async {}
    }

    /// Answers by the end of the path.
    private final class ScriptedProtocol: URLProtocol {
        static let answers = OSAllocatedUnfairLock(initialState: [String: (Int, String)]())
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            let path = request.url!.path
            let (status, body) = Self.answers.withLock { $0.first { path.hasSuffix($0.key) }?.value } ?? (404, "")
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    private final class RefusingProtocol: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.cancelled)) }
        override func stopLoading() {}
    }
}
