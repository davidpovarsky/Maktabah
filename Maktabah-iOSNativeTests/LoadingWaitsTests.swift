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
