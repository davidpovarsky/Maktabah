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
            navigation: navigation, usesNativeMaktabahDataPath: false, invalidateTransientState: {}))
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
        let answers: [String: String] = try await MaktabahTorahInspectorSession.answers(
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

    private final class RefusingProtocol: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.cancelled)) }
        override func stopLoading() {}
    }
}
