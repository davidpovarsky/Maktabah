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
}
