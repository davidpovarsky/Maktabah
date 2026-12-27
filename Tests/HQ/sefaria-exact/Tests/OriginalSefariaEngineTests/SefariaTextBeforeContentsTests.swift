import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import OriginalSefariaEngine

/// A book's text must not wait for its table of contents. The service here
/// answers at once except for the paths a test holds.
final class SefariaTextBeforeContentsTests: XCTestCase {
    private var service: HeldSefaria!

    override func setUp() { service = HeldSefaria() }
    override func tearDown() { service.finish() }

    private func work(_ title: String) -> LibraryWork {
        LibraryWork(locator: .init(backend: .sefaria, workKey: title, position: .canonicalRef(title)),
                    title: title, heTitle: nil, categories: [], description: nil)
    }

    private func ref(_ locator: TextLocator) -> String {
        if case .canonicalRef(let ref) = locator.position { return ref }
        return ""
    }

    func testWholeBookOpensWhileItsShapeIsHeld() async throws {
        service.hold("/api/shape/")
        let store = service.makeStore()
        let contents = Task { try await store.navigationStructures(for: self.work("Genesis")) }
        let started = Date()
        let section = try await store.section(at: work("Genesis").locator)
        XCTAssertEqual(section.displayRef, "Genesis 1")
        XCTAssertEqual(section.segments.first?.primaryText, "text of Genesis 1")
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        XCTAssertFalse(service.finished("/api/shape/"), "the contents were still on their way")
        service.release("/api/shape/")
        let structures = try await contents.value
        XCTAssertEqual(structures.first?.nodes.count, 3)
        XCTAssertEqual(service.count("/api/v2/raw/index/"), 1, "the text and the contents share one request")
    }

    func testFirstUnitFollowsTheSchema() async throws {
        let store = service.makeStore()
        for (title, first) in [("Genesis", "Genesis 1"), ("Berakhot", "Berakhot 2a"),
                               ("Rashi on Genesis", "Rashi on Genesis 1:1"), ("Kuzari", "Kuzari, Introduction 1")] {
            let unit = try await store.firstReadingUnit(for: work(title))
            XCTAssertEqual(ref(unit), first)
        }
        XCTAssertEqual(service.count("/api/shape/"), 0)
    }

    /// The schema says chapter 1, the service has nothing there: only then the
    /// complete contents decide.
    func testMissingFirstChapterFallsBackToTheContents() async throws {
        let store = service.makeStore()
        let unit = try await store.firstReadingUnit(for: work("Late Book"))
        XCTAssertEqual(ref(unit), "Late Book, Part 1")
        XCTAssertEqual(service.count("/api/shape/"), 1)
    }

    func testFailedShapeStillGivesTextAndIsNotRepeated() async throws {
        service.fail("/api/shape/", status: 503)
        let store = service.makeStore()
        _ = try await store.navigationStructures(for: work("Genesis"))
        XCTAssertEqual(service.count("/api/shape/"), 1)
        let section = try await store.section(at: work("Genesis").locator)
        XCTAssertEqual(section.displayRef, "Genesis 1")
    }

    func testKeptContentsAreUsedWhileTheServiceIsSilent() async throws {
        _ = try await service.makeStore().navigationStructures(for: work("Genesis"))
        _ = try await service.makeStore().section(at: work("Genesis").locator)
        service.hold("/api/")
        let later = service.makeStore()
        let structures = try await later.navigationStructures(for: work("Genesis"))
        XCTAssertEqual(structures.first?.nodes.count, 3)
        let section = try await later.section(at: work("Genesis").locator)
        XCTAssertEqual(section.segments.first?.primaryText, "text of Genesis 1")
    }

    func testReceivedTextIsShownWhenItCannotBeKept() async throws {
        let blocked = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("a file, not a folder".utf8).write(to: blocked)
        defer { try? FileManager.default.removeItem(at: blocked) }
        let store = service.makeStore(cache: blocked)
        let section = try await store.section(at: .init(backend: .sefaria, workKey: "Genesis",
                                                        position: .canonicalRef("Genesis 1")))
        XCTAssertEqual(section.segments.first?.primaryText, "text of Genesis 1")
    }

    func testSourceNameDoesNotWaitForTheCatalogue() async throws {
        service.hold("/api/index")
        let locator = try await service.makeStore().normalizedLocator(for: "Kuzari, Introduction 1")
        XCTAssertEqual(locator.workKey, "Kuzari")
        XCTAssertEqual(service.count("/api/index"), 0)
    }

    /// A silent service was waited for in full three times: a minute and a half
    /// of spinner before "try again". A refusal is quick and keeps its retries.
    func testSilentServiceIsAskedOnlyOnceMore() async throws {
        service.failSilently("/api/v3/texts/")
        let chapter = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1"))
        do {
            _ = try await service.makeStore().section(at: chapter)
            XCTFail("there was no answer to show")
        } catch {}
        XCTAssertEqual(service.count("/api/v3/texts/"), 2)
        service.fail("/api/v3/texts/", status: 503)
        do {
            _ = try await service.makeStore().section(at: chapter)
            XCTFail("there was no answer to show")
        } catch {}
        XCTAssertEqual(service.count("/api/v3/texts/"), 2 + 3)
    }

    /// The reader went on to another book while the first one's contents were
    /// held; when they arrive they change nothing of what is shown.
    func testLateContentsDoNotReplaceTheNextBook() async throws {
        service.hold("/api/shape/Genesis")
        let store = service.makeStore()
        let late = Task { try await store.navigationStructures(for: self.work("Genesis")) }
        _ = try await store.section(at: work("Genesis").locator)
        let next = try await store.section(at: work("Berakhot").locator)
        let nextContents = try await store.navigationStructures(for: work("Berakhot"))
        service.release("/api/shape/Genesis")
        _ = try await late.value
        XCTAssertEqual(next.displayRef, "Berakhot 2a")
        let again = try await store.navigationStructures(for: work("Berakhot"))
        XCTAssertEqual(again, nextContents)
        let shown = try await store.section(at: work("Berakhot").locator)
        XCTAssertEqual(shown.segments, next.segments)
    }

    /// "All the words" and "any word" ask for each word in parts. What the first
    /// part found used to be thrown away when a later one failed.
    func testFoundResultsStayWhenALaterPartFails() async throws {
        for mode in [LibrarySearchMode.contains, .or] {
            let store = service.makeStore()
            let page = try await store.search(LibrarySearchRequest(query: "alpha beta", offset: 0, limit: 25,
                filters: [], scopeWorkKeys: [], options: .init(searchMode: mode)))
            XCTAssertEqual(page.hits.map(\.displayRef), ["Genesis 1:1"], "\(mode)")
            XCTAssertEqual(page.nextOffset, 1, "the rest can still be asked for")
        }
    }

    /// "All the words" is one question for the whole passage, not every result
    /// of each word. A quoted phrase still has to be asked for by itself.
    func testAllTheWordsAreOneQuestion() async throws {
        let options = LibrarySearchOptions(searchMode: .contains)
        _ = try await service.makeStore().search(LibrarySearchRequest(query: "alpha beta", offset: 0, limit: 25,
            filters: [], scopeWorkKeys: [], options: options))
        XCTAssertEqual(service.count("/api/search-wrapper"), 1)
        XCTAssertEqual(service.lastSearch?["query"] as? String, "alpha beta")
        XCTAssertEqual(service.lastSearch?["slop"] as? Int, SefariaRemoteStore.wholePassage)
        _ = try await service.makeStore().search(LibrarySearchRequest(query: "\"alpha beta\" gamma", offset: 0, limit: 25,
            filters: [], scopeWorkKeys: [], options: options))
        XCTAssertGreaterThan(service.count("/api/search-wrapper"), 2)
    }

    func testBooleanPagesKeepAlreadyShownHitsAndTheirEdition() async throws {
        for mode in [LibrarySearchMode.contains, .or] {
            let store = service.makeStore()
            let request = LibrarySearchRequest(query: #""page one" two"#, offset: 0, limit: 25,
                                               options: .init(searchMode: mode))
            let first = try await store.search(request)
            XCTAssertEqual(first.nextOffset, 25)
            let next = LibrarySearchRequest(query: request.query, offset: 25, limit: 25, options: request.options)
            let second = try await store.search(next)
            let retry = try await store.search(next)
            XCTAssertEqual(retry.hits, second.hits)
            let restarted = try await store.search(request)
            XCTAssertEqual(restarted.hits, first.hits)
            let hits = first.hits + second.hits
            XCTAssertEqual(Set(hits.map(\.id)).count, 50, "\(mode)")
            XCTAssertTrue(hits.allSatisfy { $0.versionTitle == "Edition" && $0.language == "he" }, "\(mode)")
            XCTAssertNil(second.nextOffset)
        }
    }

    func testBooleanPagesRetainBufferedHitsWhenTheNextBatchFails() async throws {
        for mode in [LibrarySearchMode.contains, .or] {
            let store = service.makeStore()
            func request(_ offset: Int) -> LibrarySearchRequest {
                .init(query: #""page one" partial"#, offset: offset, limit: 10, options: .init(searchMode: mode))
            }
            let first = try await store.search(request(0))
            let second = try await store.search(request(10))
            let partial = try await store.search(request(20))
            XCTAssertEqual([first.hits.count, second.hits.count, partial.hits.count], [10, 10, 5])
            XCTAssertEqual(Set((first.hits + second.hits + partial.hits).map(\.id)).count, 25)
            XCTAssertEqual(partial.nextOffset, 25)
        }
    }

    func testBooleanReverseRelevance() async throws {
        for mode in [LibrarySearchMode.contains, .or] {
            let page = try await service.makeStore().search(.init(query: #""page one" two"#, offset: 0, limit: 25,
                options: .init(searchMode: mode, reverseSort: true)))
            XCTAssertEqual(page.hits.first?.score, 1)
            XCTAssertEqual(page.hits.last?.score, 25)
        }
    }

    func testTheWorkOfAResultIsItsLongestTitle() {
        let titles = ["Rashi", "Rashi on Genesis", "Genesis", "Shulchan Arukh, Yoreh De'ah"]
        for ref in ["Rashi on Genesis 1:1:1", "Genesis 1:1", "Genesis", "Genesis Rabbah 1", "Shulchan Arukh, Yoreh De'ah 96:5", "Exodus 1", ""] {
            XCTAssertEqual(SefariaRef.workKey(from: ref, among: Set(titles)),
                           SefariaRef.workKey(from: ref, knownTitles: titles), ref)
        }
    }
}

/// A Sefaria of a few books, each path of which can be held or made to fail.
private final class HeldSefaria: @unchecked Sendable {
    private let lock = NSLock()
    private var held: Set<String> = []
    private var failing: [String: Int] = [:]
    private var silent: String?
    private var waiting: [(path: String, answer: () -> Void)] = []
    private var started: [String] = []
    private var answered: [String] = []
    private var searched: Data?
    private let host = UUID().uuidString.lowercased() + ".invalid"
    private let directory: URL
    private let session: URLSession

    init() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("held-sefaria-" + host)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HeldURLProtocol.self]
        session = URLSession(configuration: configuration)
        HeldURLProtocol.services.withLock { $0[host] = self }
    }

    func makeStore(cache: URL? = nil) -> SefariaRemoteStore {
        let base = URL(string: "https://" + host)!
        return SefariaRemoteStore(configuration: .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 30),
            client: SefariaHTTPClient(session: session), cache: SefariaDiskCache(directory: cache ?? directory))
    }

    func hold(_ prefix: String) { lock.withLock { _ = held.insert(prefix) } }
    func fail(_ prefix: String, status: Int) { lock.withLock { failing[prefix] = status; silent = nil } }
    /// Ends as a request whose time ran out, without waiting that time.
    func failSilently(_ prefix: String) { lock.withLock { silent = prefix } }
    func count(_ prefix: String) -> Int { lock.withLock { started.filter { $0.hasPrefix(prefix) }.count } }
    var lastSearch: [String: Any]? {
        lock.withLock { searched }.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }
    func finished(_ prefix: String) -> Bool { lock.withLock { answered.contains { $0.hasPrefix(prefix) } } }

    func release(_ prefix: String) {
        let ready = lock.withLock { () -> [() -> Void] in
            held.remove(prefix)
            let ready = waiting.filter { $0.path.hasPrefix(prefix) }.map(\.answer)
            waiting.removeAll { $0.path.hasPrefix(prefix) }
            return ready
        }
        ready.forEach { $0() }
    }

    func finish() {
        session.invalidateAndCancel()
        HeldURLProtocol.services.withLock { $0[host] = nil }
        try? FileManager.default.removeItem(at: directory)
    }

    func handle(_ request: HeldURLProtocol) {
        let path = request.request.url!.path
        let answer = { [self] in
            let (status, body) = lock.withLock { () -> (Int, Any) in
                answered.append(path)
                if let failure = failing.first(where: { path.hasPrefix($0.key) }) { return (failure.value, [:]) }
                if path == "/api/search-wrapper" {
                    let body = Self.body(of: request.request)
                    searched = body
                    return Self.searchAnswer(body)
                }
                return Self.answer(path)
            }
            request.reply(status: status, body: body)
        }
        if lock.withLock({ silent.map(path.hasPrefix) ?? false }) {
            lock.withLock { started.append(path) }
            request.client?.urlProtocol(request, didFailWithError: URLError(.timedOut))
            return
        }
        let isHeld = lock.withLock { () -> Bool in
            started.append(path)
            guard held.contains(where: { path.hasPrefix($0) }) else { return false }
            waiting.append((path, answer))
            return true
        }
        if !isHeld { answer() }
    }

    private static func jagged(_ depth: Int, _ types: [String]) -> [String: Any] {
        ["nodeType": "JaggedArrayNode", "depth": depth, "addressTypes": types, "key": "x"]
    }

    private static func body(of request: URLRequest) -> Data {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 4096)
            while case let read = stream.read(&bytes, maxLength: bytes.count), read > 0 { body.append(contentsOf: bytes[..<read]) }
        }
        return body
    }

    /// One result in the first part of a hundred; every later part fails.
    private static func searchAnswer(_ body: Data) -> (Int, Any) {
        let sent = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        if let query = sent?["query"] as? String, ["page one", "two", "partial"].contains(query) {
            if query == "partial", sent?["start"] as? Int != 0 { return (503, [:]) }
            // The next batch ties the first in score but sorts before it by reference.
            let chapter = sent?["start"] as? Int == 0 ? 2 : 1
            let hits: [[String: Any]] = (1...25).map { n in
                ["_score": sent?["sort_reverse"] as? Bool == true ? n : 1,
                 "_source": ["ref": "Genesis \(chapter):\(n)", "index_title": "Genesis",
                             "version": "Edition", "lang": "he", "content": "page one two"]]
            }
            return (200, ["hits": ["total": 50, "hits": hits]])
        }
        guard sent?["start"] as? Int == 0 else { return (503, [:]) }
        return (200, ["hits": ["total": 100, "hits": [["_score": 1, "_source":
            ["ref": "Genesis 1:1", "index_title": "Genesis", "content": "alpha beta"]]]]])
    }

    private static func answer(_ path: String) -> (Int, Any) {
        let name = String(path.split(separator: "/").last ?? "")
        if path.hasPrefix("/api/v2/raw/index/") {
            let schema: [String: Any]
            switch name {
            case "Berakhot": schema = jagged(2, ["Talmud", "Integer"])
            case "Rashi on Genesis": schema = jagged(3, ["Perek", "Pasuk", "Integer"])
            case "Kuzari":
                var part = jagged(1, ["Integer"]); part["key"] = "Introduction"
                schema = ["key": "Kuzari", "nodes": [part]]
            default: schema = jagged(2, ["Perek", "Pasuk"])
            }
            return (200, ["title": name, "categories": [String](), "schema": schema])
        }
        if path.hasPrefix("/api/shape/") {
            let title = name == "Late Book" ? "Late Book, Part" : name
            return (200, [["title": title, "isComplex": false, "chapters": [31, 25, 24]]])
        }
        if path.hasPrefix("/api/name/") {
            return (200, ["is_ref": true, "ref": name, "index": "Kuzari"])
        }
        if path.hasPrefix("/api/v3/texts/") {
            guard name != "Late Book 1" else { return (404, ["error": "no text"]) }
            return (200, ["ref": name, "sectionRef": name, "indexTitle": name, "versions": [
                ["title": name, "versionTitle": "v", "language": "he", "isSource": true, "text": ["text of " + name]]]])
        }
        return (404, [:])
    }
}

private final class HeldURLProtocol: URLProtocol, @unchecked Sendable {
    final class Services: @unchecked Sendable {
        private let lock = NSLock()
        private var value: [String: HeldSefaria] = [:]
        func withLock<T>(_ body: (inout [String: HeldSefaria]) -> T) -> T { lock.withLock { body(&value) } }
    }
    static let services = Services()

    override class func canInit(with request: URLRequest) -> Bool {
        services.withLock { $0[request.url?.host ?? ""] != nil }
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.services.withLock { $0[request.url?.host ?? ""] }?.handle(self)
    }
    override func stopLoading() {}

    func reply(status: Int, body: Any) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: body))
        client?.urlProtocolDidFinishLoading(self)
    }
}
