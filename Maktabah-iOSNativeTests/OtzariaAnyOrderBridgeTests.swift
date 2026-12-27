import Foundation
import Testing
@testable import Maayanot

struct OtzariaAnyOrderBridgeTests {
    @Test @MainActor func cancelledReadsDoNotPublishOrPoisonTheNextSearch() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let bridge = try OtzariaSearchEngineBridge(indexURL: url)
        defer {
            bridge.close()
            try? FileManager.default.removeItem(at: url)
        }
        try bridge.addTextBook(title: "ספר", topics: "/test", filePath: "fixture",
                               catalogueOrder: 0, generationOrder: 5, text: "גדול אור\nאור גדול")
        try bridge.commit()
        let request = OtzariaSearchRequest(query: "אור גדול", anyOrder: true)
        for operation in 0..<3 {
            let cancelled = await Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                do {
                    switch operation {
                    case 0: _ = try bridge.search(request)
                    case 1: _ = try bridge.bookCounts(request)
                    default: _ = try bridge.facetCounts(request, prefix: "/")
                    }
                    return false
                } catch is CancellationError {
                    return true
                } catch {
                    return false
                }
            }.value
            #expect(cancelled)
        }
        let page = try bridge.search(request)
        #expect(page.totalCount == 2)
        #expect(try bridge.bookCounts(request).counts["fixture"] == 2)
        #expect(try bridge.facetCounts(request, prefix: "/").counts.contains { $0.path == "/test" && $0.count == 2 })
        #expect(try bridge.search(OtzariaSearchRequest(query: request.query)).totalCount == 1)
    }

    @Test func onlyKnownLocalWritersCanBeReopened() throws {
        let build = try OtzariaSearchEngineBridge.buildInfo()
        let previous = "d5d59d1269bdf87fb0a6901cf31941726a0c699b"
        #expect(build.indexSchemaVersion == 4)
        #expect(OtzariaLexicalIndexReadCompatibility.acceptsLocalProducer(previous, consumer: build))
        #expect(OtzariaLexicalIndexReadCompatibility.acceptsLocalProducer(build.upstreamCommit, consumer: build))
        let unknown = String(repeating: "f", count: 40)
        #expect(!OtzariaLexicalIndexReadCompatibility.acceptsLocalProducer(unknown, consumer: build))
        let data = try JSONEncoder().encode(build)
        var fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        fields["upstreamCommit"] = unknown
        let changed = try JSONDecoder().decode(OtzariaSearchEngineBuildInfo.self,
                                               from: JSONSerialization.data(withJSONObject: fields))
        #expect(!OtzariaLexicalIndexReadCompatibility.acceptsLocalProducer(previous, consumer: changed))
    }
}
