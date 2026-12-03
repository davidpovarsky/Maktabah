import Foundation
import Testing
@testable import OriginalSefariaEngine

/// Constructed transport responses exercise the real original actor/client.
/// These controls provide no live-Sefaria, device, corpus or latency evidence.
struct SefariaExactSourceTests {
    @Test func exactSegmentUsesOnlyTheVerifiedNamedEdition() async throws {
        let fixture = ExactFixture()
        defer { fixture.finish() }
        let result = try await fixture.store.exactText(reference: "Genesis 1:3", edition: ExactFixture.edition)
        #expect(result.source.canonicalRef == "Genesis 1:3")
        #expect(result.source.sectionRef == "Genesis 1")
        #expect(result.source.bookTitle == "Genesis")
        #expect(result.source.edition.language == "en")
        #expect(result.source.edition.family == "French")
        #expect(result.source.actualLanguage == "fr")
        #expect(result.segments.map(\.text) == ["Trois & précis"])
        #expect(result.segments.map(\.ordinal) == [3])
        #expect(result.nextSectionRef == "Genesis 2")
        let textRequest = try #require(fixture.requests.first { $0.path.hasPrefix("/api/v3/texts/") })
        #expect(textRequest.versions == ["French|Édition / précise"])
        #expect(textRequest.fill == ["0"])
        #expect(fixture.requests.count == 3)
        let decodedPayload = try JSONSerialization.jsonObject(with: Data(result.rawProviderPayload.utf8))
        let payload = try #require(decodedPayload as? [String: Any])
        #expect(payload["ref"] as? String == "Genesis 1:3")
    }

    enum Mismatch: CaseIterable, Equatable, Sendable {
        case metadataReference, textReference, indexTitle, family, bucket
        case duplicateMetadata, duplicateBody, missingActualLanguage, warnings, canonicalUnicode
    }

    @Test(arguments: Mismatch.allCases)
    func strictReadRejectsUnprovenReferenceOrEdition(_ mismatch: Mismatch) async throws {
        let fixture = ExactFixture(mismatch: mismatch)
        defer { fixture.finish() }
        var rejected = false
        do {
            _ = try await fixture.store.exactText(reference: "Genesis 1:3", edition: ExactFixture.edition)
        } catch LibraryBackendError.invalidResponse { rejected = true }
        #expect(rejected)
    }

    @Test func sectionFollowsActualAddressesAndRetainsVersionHoles() async throws {
        let fixture = ExactFixture(section: true)
        defer { fixture.finish() }
        let result = try await fixture.store.exactText(reference: "Genesis 1", edition: ExactFixture.edition)
        #expect(result.source.canonicalRef == "Genesis 1")
        #expect(result.segments.map(\.canonicalRef) == ["Genesis 1:1", "Genesis 1:3"])
        #expect(result.segments.map(\.ordinal) == [1, 3])
        #expect(result.segments.map(\.text) == ["Un", "Trois"])
        let refs = fixture.requests.filter { $0.path.hasPrefix("/api/ref/") }.map(\.path)
        #expect(Set(refs) == Set(["/api/ref/Genesis 1", "/api/ref/Genesis 1:1", "/api/ref/Genesis 1:3"]))
        #expect(!fixture.requests.contains { $0.path.hasSuffix("Genesis 1:2") })
    }

    enum BadNavigation: CaseIterable, Equatable, Sendable { case missing, cycle, wrongSection, tooManyCells }

    @Test(arguments: BadNavigation.allCases)
    func incompleteSectionIsRefusedWithoutPartialPublication(_ navigation: BadNavigation) async throws {
        let fixture = ExactFixture(section: true, navigation: navigation)
        defer { fixture.finish() }
        var rejected = false
        do { _ = try await fixture.store.exactText(reference: "Genesis 1", edition: ExactFixture.edition) }
        catch LibraryBackendError.invalidResponse { rejected = true }
        #expect(rejected)
        #expect(fixture.requests.count <= 5)
    }

    @Test func searchUsesMetadataOnlyAndAdvancesByRawRows() async throws {
        let fixture = ExactFixture()
        defer { fixture.finish() }
        let page = try await fixture.store.exactSearch(.init(query: "shared", offset: 0, limit: 3))
        #expect(page.rawHitCount == 3)
        #expect(page.hits.count == 2)
        #expect(page.nextOffset == 3)
        #expect(page.totalRelation == "eq")
        #expect(page.hits.map(\.source.canonicalRef) == ["Genesis 1:1", "Genesis 1:3"])
        #expect(page.hits.allSatisfy { $0.source.edition.family == "French" && $0.source.actualLanguage == "fr" })
        #expect(!fixture.requests.contains { $0.path.hasPrefix("/api/v3/texts/") })
        #expect(fixture.requests.filter { $0.path.hasPrefix("/api/ref/") }.count == 2)
        #expect(fixture.requests.filter { $0.path.hasPrefix("/api/texts/versions/") }.count == 2)
    }

    @Test func exactPagePreservesOriginalBooleanContinuation() async throws {
        let fixture = ExactFixture()
        defer { fixture.finish() }
        var options = LibrarySearchOptions()
        options.searchMode = .or
        let first = try await fixture.store.search(.init(query: "alpha beta", offset: 0, limit: 1, options: options))
        #expect(first.hits.count == 1)
        _ = try await fixture.store.exactSearch(.init(query: "shared", offset: 0, limit: 3))
        let second = try await fixture.store.search(.init(query: "alpha beta", offset: 1, limit: 1, options: options))
        #expect(second.hits.count == 1)
        #expect(first.hits.first?.locator != second.hits.first?.locator)
        let queries = fixture.requests.compactMap(\.query)
        #expect(queries.filter { $0 == "alpha" }.count == 1)
        #expect(queries.filter { $0 == "beta" }.count == 1)
        #expect(queries.filter { $0 == "shared" }.count == 1)
        await fixture.store.clearTransientState()
    }

    enum BadSearch: CaseIterable, Equatable, Sendable { case timeout, shardFailure, missingEdition, emptyPositiveTotal }

    @Test(arguments: BadSearch.allCases)
    func partialServiceResponseCannotBecomeExactHits(_ failure: BadSearch) async throws {
        let relations = failure == .emptyPositiveTotal ? ["eq", "gte"] : ["eq"]
        for relation in relations {
            let fixture = ExactFixture(searchFailure: failure, searchTotalRelation: relation)
            defer { fixture.finish() }
            var rejected = false
            do { _ = try await fixture.store.exactSearch(.init(query: "shared", offset: 0, limit: 3)) }
            catch LibraryBackendError.invalidResponse { rejected = true }
            #expect(rejected)
            #expect(!fixture.requests.contains { $0.path.hasPrefix("/api/v3/texts/") })
        }
    }

    @Test func originalCancellationStopsHeldTransportAndPublishesNothing() async throws {
        let fixture = ExactFixture(holdVersions: true)
        defer { fixture.finish() }
        let operation = Task { try await fixture.store.exactText(reference: "Genesis 1:3", edition: ExactFixture.edition) }
        await fixture.waitUntilHeld()
        operation.cancel()
        var cancelled = false
        do { _ = try await operation.value }
        catch is CancellationError { cancelled = true }
        catch let error as URLError where error.code == .cancelled { cancelled = true }
        await fixture.waitUntilStopped()
        #expect(cancelled)
    }

    @Test func originalTransientInvalidationRefusesLateMetadata() async throws {
        let fixture = ExactFixture(holdVersions: true)
        defer { fixture.finish() }
        let operation = Task { try await fixture.store.exactSearch(.init(query: "shared", offset: 0, limit: 3)) }
        await fixture.waitUntilHeld()
        await fixture.store.clearTransientState()
        fixture.releaseHeld()
        var stale = false
        do { _ = try await operation.value }
        catch LibraryBackendError.staleRequest { stale = true }
        #expect(stale)
    }

    @Test func postReceiptCapsAndRequestCapsRefuseResults() async throws {
        let fixture = ExactFixture(oversizedMetadata: true)
        defer { fixture.finish() }
        var rejected = false
        do { _ = try await fixture.store.exactText(reference: "Genesis 1:3", edition: ExactFixture.edition) }
        catch LibraryBackendError.invalidResponse { rejected = true }
        #expect(rejected)
        let before = fixture.requests.count
        var denied = false
        do { _ = try await fixture.store.exactSearch(.init(query: "shared", offset: 9_999, limit: 2)) }
        catch LibraryBackendError.capabilityUnavailable { denied = true }
        #expect(denied)
        #expect(fixture.requests.count == before)
    }
}

private final class ExactFixture: @unchecked Sendable {
    static let edition = SefariaExactEdition(language: "en", title: "Édition / précise", family: "French")
    struct Request: Sendable {
        let path: String
        let query: String?
        let versions: [String]
        let fill: [String]
    }
    private let lock = NSLock()
    private var recorded: [Request] = []
    private var pending: [(ExactURLProtocol, Data)] = []
    private var held = false
    private var stopped = false
    private var released = false
    private var heldWaiters: [CheckedContinuation<Void, Never>] = []
    private var stoppedWaiters: [CheckedContinuation<Void, Never>] = []
    private let host: String
    private let session: URLSession
    let store: SefariaRemoteStore
    private let mismatch: SefariaExactSourceTests.Mismatch?
    private let section: Bool
    private let navigation: SefariaExactSourceTests.BadNavigation?
    private let searchFailure: SefariaExactSourceTests.BadSearch?
    private let searchTotalRelation: String
    private let holdVersions: Bool
    private let oversizedMetadata: Bool

    init(mismatch: SefariaExactSourceTests.Mismatch? = nil, section: Bool = false,
         navigation: SefariaExactSourceTests.BadNavigation? = nil,
         searchFailure: SefariaExactSourceTests.BadSearch? = nil,
         searchTotalRelation: String = "eq",
         holdVersions: Bool = false, oversizedMetadata: Bool = false) {
        self.mismatch = mismatch; self.section = section; self.navigation = navigation
        self.searchFailure = searchFailure; self.holdVersions = holdVersions
        self.searchTotalRelation = searchTotalRelation
        self.oversizedMetadata = oversizedMetadata
        host = UUID().uuidString.lowercased() + ".invalid"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ExactURLProtocol.self]
        session = URLSession(configuration: configuration)
        let base = URL(string: "https://" + host)!
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("sefaria-exact-" + host)
        store = SefariaRemoteStore(configuration: .init(apiBaseURL: base, readonlyBaseURL: base, requestTimeout: 30),
            client: SefariaHTTPClient(session: session), cache: SefariaDiskCache(directory: cache))
        ExactURLProtocol.register(self, host: host)
    }

    var requests: [Request] { lock.lock(); defer { lock.unlock() }; return recorded }

    func finish() {
        session.invalidateAndCancel()
        ExactURLProtocol.unregister(host: host)
    }

    func handle(_ protocolInstance: ExactURLProtocol) throws {
        let request = protocolInstance.request
        guard let url = request.url else { throw URLError(.badURL) }
        let path = url.path.removingPercentEncoding ?? url.path
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var body: [String: Any] = [:]
        if let data = request.httpBody { body = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:] }
        else if let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var data = Data(); var buffer = [UInt8](repeating: 0, count: 1_024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                data.append(contentsOf: buffer.prefix(count))
                guard data.count <= 16_384 else { throw URLError(.dataLengthExceedsMaximum) }
            }
            body = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        }
        let log = Request(path: path, query: body["query"] as? String,
            versions: queryItems.filter { $0.name == "version" }.compactMap(\.value),
            fill: queryItems.filter { $0.name == "fill_in_missing_segments" }.compactMap(\.value))
        lock.lock(); recorded.append(log); lock.unlock()
        let value: Any
        if path == "/api/index" { value = [] as [String] }
        else if path == "/api/search-wrapper" { value = search(body) }
        else if path.hasPrefix("/api/ref/") { value = reference(String(path.dropFirst("/api/ref/".count))) }
        else if path.hasPrefix("/api/texts/versions/") { value = versions() }
        else if path.hasPrefix("/api/v3/texts/") { value = text() }
        else { throw URLError(.badURL) }
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        lock.lock()
        if holdVersions && !released && path.hasPrefix("/api/texts/versions/") {
            pending.append((protocolInstance, data)); held = true
            let waiters = heldWaiters; heldWaiters.removeAll(); lock.unlock()
            waiters.forEach { $0.resume() }
        } else { lock.unlock(); protocolInstance.deliver(data) }
    }

    func didStop(_ protocolInstance: ExactURLProtocol) {
        lock.lock()
        guard pending.contains(where: { $0.0 === protocolInstance }) else { lock.unlock(); return }
        stopped = true
        let waiters = stoppedWaiters; stoppedWaiters.removeAll(); lock.unlock()
        waiters.forEach { $0.resume() }
    }

    func waitUntilHeld() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if held { lock.unlock(); continuation.resume() }
            else { heldWaiters.append(continuation); lock.unlock() }
        }
    }

    func waitUntilStopped() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if stopped { lock.unlock(); continuation.resume() }
            else { stoppedWaiters.append(continuation); lock.unlock() }
        }
    }

    func releaseHeld() {
        lock.lock(); released = true; let waiting = pending; pending.removeAll(); lock.unlock()
        waiting.forEach { $0.0.deliver($0.1) }
    }

    private func version() -> [String: Any] {
        var value: [String: Any] = ["title": "Genesis", "versionTitle": Self.edition.title,
            "language": "en", "actualLanguage": "fr", "languageFamilyName": "French",
            "direction": "ltr", "license": "CC-BY", "isPrimary": false, "isSource": false]
        if mismatch == .missingActualLanguage { value.removeValue(forKey: "actualLanguage") }
        return value
    }

    private func versions() -> [[String: Any]] {
        let value = version()
        return mismatch == .duplicateMetadata ? [value, value] : [value]
    }

    private func reference(_ ref: String) -> [String: Any] {
        let isSection = ref == "Genesis 1"
        let isFirst = ref == "Genesis 1:1"
        var navigationRefs: [String: Any] = [
            "shortest_path_to_root": isSection ? ["Genesis"] : ["Genesis", "Genesis 1"],
            "prev_section_ref": NSNull(), "next_section_ref": "Genesis 2"
        ]
        if isSection {
            navigationRefs["first_subref"] = "Genesis 1:1"
            navigationRefs["last_subref"] = "Genesis 1:3"
        } else {
            navigationRefs["next_segment_ref"] = isFirst ? "Genesis 1:3" : "Genesis 2:1"
            if isFirst && navigation == .missing { navigationRefs["next_segment_ref"] = NSNull() }
            if isFirst && navigation == .cycle { navigationRefs["next_segment_ref"] = "Genesis 1:1" }
            if !isFirst && navigation == .wrongSection { navigationRefs["shortest_path_to_root"] = ["Genesis", "Genesis 2"] }
        }
        var value: [String: Any] = ["is_ref": true, "normalized": ref, "hebrew": "בראשית",
            "url_ref": ref.replacingOccurrences(of: " ", with: "."), "index_title": "Genesis",
            "node_type": "JaggedArrayNode", "depth": 2,
            "start_indexes": isSection ? [1] : [1, isFirst ? 1 : 3],
            "end_indexes": isSection ? [1] : [1, isFirst ? 1 : 3], "navigation_refs": navigationRefs]
        if mismatch == .metadataReference { value["normalized"] = "Genesis 1:2" }
        if mismatch == .indexTitle { value["index_title"] = "Exodus" }
        if oversizedMetadata { value["padding"] = String(repeating: "x", count: 262_145) }
        return value
    }

    private func text() -> [String: Any] {
        var selected = version()
        if section { selected["text"] = ["<b>Un</b>", NSNull(), "Trois"] as [Any] }
        else { selected["text"] = "<i>Trois</i> &amp; précis" }
        if navigation == .tooManyCells { selected["text"] = Array(repeating: "Texte", count: 101) }
        if mismatch == .family { selected["languageFamilyName"] = "English" }
        if mismatch == .bucket { selected["language"] = "he" }
        if mismatch == .canonicalUnicode { selected["versionTitle"] = "E\u{301}dition / précise" }
        return ["ref": mismatch == .textReference ? "Genesis 1:2" : (section ? "Genesis 1" : "Genesis 1:3"),
            "heRef": "בראשית", "sectionRef": "Genesis 1", "indexTitle": "Genesis",
            "next": "Genesis 2", "prev": NSNull(),
            "versions": mismatch == .duplicateBody ? [selected, selected] : [selected],
            "warnings": mismatch == .warnings ? ["Requested edition missing"] : []]
    }

    private func search(_ request: [String: Any]) -> [String: Any] {
        let query = request["query"] as? String ?? ""
        let isBoolean = query == "alpha" || query == "beta"
        let refs = isBoolean ? [query == "alpha" ? "Genesis 1:1" : "Genesis 1:3"]
            : ["Genesis 1:1", "Genesis 1:1", "Genesis 1:3"]
        let hits: [[String: Any]] = (searchFailure == .emptyPositiveTotal ? [] : refs).map { ref in
            var source: [String: Any] = ["ref": ref, "index_title": "Genesis",
                "version": Self.edition.title, "lang": "en", "content": "<b>Original</b> &amp; exact"]
            if searchFailure == .missingEdition { source.removeValue(forKey: "version") }
            return ["_score": ref == "Genesis 1:1" ? 2.0 : 1.0, "_source": source,
                    "highlight": ["exact": ["<b>Original</b> &amp; exact"]]]
        }
        return ["timed_out": searchFailure == .timeout,
            "_shards": ["failed": searchFailure == .shardFailure ? 1 : 0],
            "hits": ["total": ["value": isBoolean ? 1 : 10, "relation": searchTotalRelation], "hits": hits]]
    }
}

private final class ExactURLProtocol: URLProtocol, @unchecked Sendable {
    private static let registry = Registry()
    private final class Registry: @unchecked Sendable {
        let lock = NSLock()
        var fixtures: [String: ExactFixture] = [:]
    }
    private let completionLock = NSLock()
    private var finished = false

    static func register(_ fixture: ExactFixture, host: String) {
        registry.lock.lock(); registry.fixtures[host] = fixture; registry.lock.unlock()
    }
    static func unregister(host: String) {
        registry.lock.lock(); registry.fixtures.removeValue(forKey: host); registry.lock.unlock()
    }
    private var fixture: ExactFixture? {
        Self.registry.lock.lock(); defer { Self.registry.lock.unlock() }
        return request.url?.host.flatMap { Self.registry.fixtures[$0] }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            guard let fixture else { throw URLError(.badURL) }
            try fixture.handle(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {
        completionLock.lock(); finished = true; completionLock.unlock()
        fixture?.didStop(self)
    }
    func deliver(_ data: Data) {
        completionLock.lock()
        guard !finished else { completionLock.unlock(); return }
        finished = true; completionLock.unlock()
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 200,
            httpVersion: nil, headerFields: ["Content-Type": "application/json"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
