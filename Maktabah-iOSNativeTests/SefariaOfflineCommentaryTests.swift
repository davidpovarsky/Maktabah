import XCTest
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import Maayanot

final class SefariaOfflineCommentaryTests: XCTestCase {
    @MainActor
    func testReaderPublishesOnlyTheRequestedGroupAndSelectsItsContentsRow() async throws {
        let work = "Rashi on Berakhot"
        func place(_ address: String) -> TextLocator {
            .init(backend: .sefaria, workKey: work, position: .canonicalRef(work + " " + address))
        }
        let book = BooksData(id: -92119, book: work, archive: 0, muallif: 1)
        book.backendLocator = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(work))
        let reader = ReaderViewModel(book: book)
        defer { BookPageCache.shared.remove(bookId: book.id) }
        let hit = place("15b:21:2")
        let page = place("15b")
        let group = place("15b:21")
        reader.currentDestination = LibraryReaderDestination(sectionLocator: page, focusLocator: hit)
        reader.navigationItems = [page, place("15b:1"), group].enumerated().map {
            LibraryNavigationItem(locator: $0.element, title: "group", index: $0.offset)
        }
        let token = reader.contentLoadCoordinator.beginRequest(backend: .sefaria, workKey: work, sectionLocator: page)
        func publish(_ unit: TextLocator, id: Int) {
            let section = LibraryTextSection(locator: unit, displayRef: unit.position.description, heRef: nil,
                segments: [LibraryTextSegment(locator: hit, heRef: nil, primaryText: "הזרע ומוציא הולד", translation: nil)],
                previous: nil, next: nil, versions: [], links: [], origin: .diskCache)
            let model = LibraryReaderRenderModel(section: section, preferredMode: .source)
            let content = BookContent(id: id, nash: model.text, backendLocator: unit)
            reader.backendSection = section
            reader.backendRenderModel = model
            reader.contentText = model.text
            reader.currentContentId = content.id
            XCTAssertTrue(reader.retainBackendContent(content, version: nil, token: token))
            reader.state = .loaded
        }
        publish(group, id: -92120)
        XCTAssertTrue(reader.hasCurrentBackendContent)
        reader.currentDestination = LibraryReaderDestination(sectionLocator: page, focusLocator: place("15b:21:3"))
        XCTAssertFalse(reader.hasCurrentBackendContent)
        reader.currentDestination = LibraryReaderDestination(sectionLocator: page, focusLocator: hit)
        publish(page, id: -92121)
        XCTAssertEqual(reader.currentNavigationIndex, 2)
        reader.contentLoadCoordinator.invalidate()
        XCTAssertFalse(reader.hasCurrentBackendContent)
    }

    @MainActor
    func testCommentaryFallbackCountsTransportAttempts() async throws {
        let work = "Rashi on Genesis"
        let group = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(work + " 1:2"))
        let hit = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(work + " 1:2:1"))
        let destination = ReaderDestinationResolver.resolve(locator: hit).destination
        let edition = LibraryTextVersionSelection(title: "Source", language: "he")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CommentaryCountingProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for (scenario, expected) in [("cached", 0), ("edition", 3), ("offline", 3), ("retry", 2)] {
            let base = try XCTUnwrap(URL(string: "https://\(scenario).invalid"))
            let cache = SefariaDiskCache(directory: root.appendingPathComponent(scenario))
            let remote = SefariaRemoteStore(configuration: .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 5),
                client: SefariaHTTPClient(session: session), cache: cache)
            if scenario == "cached" {
                let key = Data(group.position.description.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
                let dto = try JSONDecoder().decode(SefariaTextsV3DTO.self, from: Data(CommentaryCountingProtocol.body.utf8))
                try await cache.encode(dto, as: "section-b-" + key)
            }
            CommentaryCountingProtocol.count.withLock { $0 = 0 }
            do {
                let result = try await ReaderDestinationResolver.loadSection(for: destination) { locator in
                    if scenario == "edition" || scenario == "offline" {
                        return try await remote.section(at: locator, version: edition)
                    }
                    return try await remote.section(at: locator)
                }
                XCTAssertNotEqual(scenario, "offline")
                XCTAssertEqual(result.locator, group)
            } catch LibraryBackendError.unavailableOffline {
                XCTAssertEqual(scenario, "offline")
            }
            XCTAssertEqual(CommentaryCountingProtocol.count.withLock { $0 }, expected, scenario)
        }
    }

    func testOnePageReadAlsoServesAnOfflineReopen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CommentaryPageProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let base = try XCTUnwrap(URL(string: "https://commentary.invalid"))
        let remote = SefariaRemoteStore(configuration: .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 5),
            client: SefariaHTTPClient(session: session), cache: SefariaDiskCache(directory: root))
        let store = SefariaHybridStore(offline: SefariaOfflineStore(paths: .init(root: root)),
            remote: remote, navigation: remote)
        let page = TextLocator(backend: .sefaria, workKey: "Rashi on Berakhot", position: .canonicalRef("Rashi on Berakhot 15b"))
        let original = try await store.section(at: page)
        XCTAssertEqual(original.origin, .remote)
        // A recursive prefetch used to keep asking for the next group after this read.
        try await Task.sleep(for: .milliseconds(300))
        await store.clearTransientState()
        let hit = TextLocator(backend: .sefaria, workKey: page.workKey, position: .canonicalRef("Rashi on Berakhot 15b:3:1"))
        let destination = ReaderDestinationResolver.resolve(locator: hit).destination
        let reopened = try await ReaderDestinationResolver.loadSection(for: destination) { target in
            try await store.section(at: target)
        }
        let model = LibraryReaderRenderModel(section: reopened, preferredMode: .source)
        XCTAssertEqual(model.renderedSegment(for: destination.focusLocator)?.locator, hit)
        XCTAssertEqual(reopened.origin, .diskCache)
        XCTAssertEqual(reopened.segments, original.segments)
        XCTAssertEqual(reopened.next?.position, .canonicalRef("Rashi on Berakhot 16a"))

        let empty = TextLocator(backend: .sefaria, workKey: page.workKey, position: .canonicalRef("Rashi on Berakhot 17a"))
        let blank = try await store.section(at: empty)
        XCTAssertTrue(blank.segments.isEmpty)
        // The transport fails the test if this empty page starts a prefetch chain.
        try await Task.sleep(for: .milliseconds(300))
    }

    func testPageFromOneDownloadedVersionFileKeepsCommentLocators() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = SefariaOfflinePaths(root: root)
        let work = "Rashi on Berakhot"
        let directory = paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(work))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func write(_ file: String, _ json: String) throws {
            try Data(json.utf8).write(to: directory.appendingPathComponent(file))
        }
        try write("Rashi on Berakhot_index.json", #"{"title":"Rashi on Berakhot"}"#)
        try write("Rashi on Berakhot 15b.metadata.json", #"""
        {"ref":"Rashi on Berakhot 15b","sections":{
          "Rashi on Berakhot 15b:21":{"ref":"Rashi on Berakhot 15b:21","indexTitle":"Rashi on Berakhot",
            "prev":"Rashi on Berakhot 15b:3","next":"Rashi on Berakhot 16a:1",
            "versions":[{"versionTitle":"Source","language":"he"}]},
          "Rashi on Berakhot 15b:3":{"ref":"Rashi on Berakhot 15b:3","indexTitle":"Rashi on Berakhot",
            "prev":"Rashi on Berakhot 15a:25","next":"Rashi on Berakhot 15b:21",
            "versions":[{"versionTitle":"Source","language":"he"}]}}}
        """#)
        // The export filename contains the first eight MD5 digits of "Source".
        try write("Rashi on Berakhot 15b.f31bbdd1.he.json", #"""
        {"ref":"Rashi on Berakhot 15b","sections":{
          "Rashi on Berakhot 15b:21":["א","הזרע ומוציא הולד","ג"],"Rashi on Berakhot 15b:3":["לפני"]}}
        """#)
        func place(_ address: String) -> TextLocator {
            .init(backend: .sefaria, workKey: work, position: .canonicalRef(work + " " + address))
        }
        let store = SefariaOfflineStore(paths: paths)
        let before = try await store.section(at: place("15b:21"))
        let page = try await store.section(at: place("15b"))
        XCTAssertEqual(page.origin, .offline)
        XCTAssertEqual(page.locator, place("15b"))
        XCTAssertEqual(page.segments.map(\.locator), [place("15b:3:1")] + before.segments.map(\.locator))
        XCTAssertEqual(page.segments.map(\.primaryText), ["לפני", "א", "הזרע ומוציא הולד", "ג"])
        XCTAssertEqual(page.previous, place("15a"))
        XCTAssertEqual(page.next, place("16a"))
    }

    func testDownloadedMishnahAndDefaultBranchUseTheIndexSchema() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = SefariaOfflinePaths(root: root)
        let store = SefariaOfflineStore(paths: paths)
        for (work, schema) in [
            ("Bartenura on Mishnah Berakhot", #"""
            {"depth":3,"sectionNames":["Chapter","Mishnah","Comment"],"addressTypes":["Perek","Mishnah","Integer"]}
            """#),
            ("Ramban on Genesis", #"""
            {"nodes":[{"key":"Foreword","depth":1},{"default":true,"depth":3,"sectionNames":["Chapter","Verse","Comment"]}]}
            """#)
        ] {
            let directory = paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(work))
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            func write(_ file: String, _ body: String) throws {
                try Data(body.utf8).write(to: directory.appendingPathComponent(work + file))
            }
            try write("_index.json", """
                {"title":"\(work)","schema":\(schema)}
                """)
            try write(" 1.metadata.json", """
                {"ref":"\(work) 1","sections":{
                  "\(work) 1:1":{"ref":"\(work) 1:1","indexTitle":"\(work)","versions":[{"versionTitle":"Source","language":"he"}]},
                  "\(work) 1:2":{"ref":"\(work) 1:2","indexTitle":"\(work)","versions":[{"versionTitle":"Source","language":"he"}]}}}
                """)
            try write(" 1.f31bbdd1.he.json", """
                {"sections":{"\(work) 1:1":["א"],"\(work) 1:2":["ב","ג"]}}
                """)
            let hit = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef(work + " 1:2:2"))
            let destination = ReaderDestinationResolver.resolve(locator: hit).destination
            let section = try await ReaderDestinationResolver.loadSection(for: destination) { try await store.section(at: $0) }
            XCTAssertEqual(section.locator.position, .canonicalRef(work + " 1"))
            XCTAssertEqual(section.segments.map(\.primaryText), ["א", "ב", "ג"])
            XCTAssertEqual(section.segments.last?.locator, hit)
        }
    }

    func testPartialDownloadRetainsPageHeadingAndAnchoredLinks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = SefariaOfflinePaths(root: root)
        let work = "Rashi on Genesis"
        let directory = paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(work))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func write(_ file: String, _ json: String) throws {
            try Data(json.utf8).write(to: directory.appendingPathComponent(file))
        }
        try write("Rashi on Genesis_index.json", #"{"title":"Rashi on Genesis"}"#)
        let metadata = #"""
        {"ref":"Rashi on Genesis 1","sections":{
          "Rashi on Genesis 1:1":{"ref":"Rashi on Genesis 1:1","heRef":"רש״י בראשית א","indexTitle":"Rashi on Genesis",
            "links":[[{"ref":"Genesis 1:1"}]],"versions":[{"versionTitle":"Source","language":"he"}]},
          "Rashi on Genesis 1:3":{"ref":"Rashi on Genesis 1:3","indexTitle":"Rashi on Genesis",
            "next":"Rashi on Genesis 1:4","links":[[{"ref":"Genesis 1:3","anchorRef":"Rashi on Genesis 1:3:1"}]],
            "versions":[{"versionTitle":"Source","language":"he"}]}}}
        """#
        try write("Rashi on Genesis 1.metadata.json", metadata)
        try write("Rashi on Genesis 1.f31bbdd1.he.json", #"""
        {"sections":{"Rashi on Genesis 1:1":["א"],"Rashi on Genesis 1:3":["ג"]}}
        """#)
        let store = SefariaOfflineStore(paths: paths)
        let page = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef("Rashi on Genesis 1"))
        let complete = try await store.section(at: page)
        XCTAssertEqual(complete.heRef, "רש״י בראשית א")
        XCTAssertNil(complete.next)
        do {
            let line = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef("Rashi on Genesis 1:3:1"))
            guard case .available(let one) = try await store.relationshipAvailability(at: line),
                  case .available(let links) = try await store.relationshipAvailability(at: page) else {
                return XCTFail("Missing downloaded links")
            }
            XCTAssertEqual(links.map(\.displayRef), ["Genesis 1:1", "Genesis 1:3"])
            XCTAssertEqual(links.flatMap(\.anchorRefs), ["Rashi on Genesis 1:1:1", "Rashi on Genesis 1:3:1"])
            XCTAssertEqual(links.last, one.first)
        } catch { XCTFail("Page relationships: \(error)") }
        // Even superficially identical leaves cannot override an explicit deeper schema.
        try write("Rashi on Genesis_index.json", #"{"title":"Rashi on Genesis","schema":{"depth":4}}"#)
        do {
            _ = try await store.section(at: page)
            XCTFail("Volume treated as a chapter")
        } catch LibraryBackendError.unavailableOffline {}
        try write("Rashi on Genesis_index.json", #"""
        {"title":"Rashi on Genesis","schema":{"depth":3,"sectionNames":["Chapter","Verse","Comment"]}}
        """#)
        try write("Rashi on Genesis 1.metadata.json", metadata.replacingOccurrences(
            of: #""sections":"#, with: #""heRef":"בראשית פרק ראשון","sections":"#))
        try write("Rashi on Genesis 1.f31bbdd1.he.json", #"{"sections":{"Rashi on Genesis 1:3":["ג"]}}"#)
        await store.clearTransientState()
        let partial = try await store.section(at: page)
        XCTAssertEqual(partial.segments.map(\.locator.position), [.canonicalRef("Rashi on Genesis 1:3:1")])
        XCTAssertEqual(partial.heRef, "בראשית פרק ראשון")
        XCTAssertNil(partial.next)
    }
}

private final class CommentaryPageProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url, ["/api/v3/texts/Rashi on Berakhot 15b", "/api/v3/texts/Rashi on Berakhot 17a"].contains(url.path),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            XCTFail("Unexpected commentary read: " + (request.url?.path ?? ""))
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let json = url.path.hasSuffix("17a") ? #"""
        {"indexTitle":"Rashi on Berakhot","ref":"Rashi on Berakhot 17a","sectionRef":"Rashi on Berakhot 17a",
         "next":"Rashi on Berakhot 17b:1","versions":[{"versionTitle":"Source","language":"he","text":[[],[]]}]}
        """# : #"""
        {"indexTitle":"Rashi on Berakhot","ref":"Rashi on Berakhot 15b","sectionRef":"Rashi on Berakhot 15b",
         "next":"Rashi on Berakhot 16a:1","prev":"Rashi on Berakhot 15a:25",
         "versions":[{"versionTitle":"Source","language":"he","text":[["א"],[],["ב","ג"]]}]}
        """#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private final class CommentaryCountingProtocol: URLProtocol {
    static let count = Mutex(0)
    static let body = #"""
    {"indexTitle":"Rashi on Genesis","ref":"Rashi on Genesis 1:2","sectionRef":"Rashi on Genesis 1:2",
     "versions":[{"versionTitle":"Source","language":"he","text":["א"]}]}
    """#
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url else { return }
        Self.count.withLock { $0 += 1 }
        if url.host == "offline.invalid" || (url.host == "retry.invalid" && url.path.hasSuffix(" 1")) {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let body = url.path.contains("/versions/") ?
            #"[{"versionTitle":"Source","language":"he","languageFamilyName":"hebrew","isSource":true}]"# : Self.body
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
