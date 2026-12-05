import Foundation

@main
struct OtzariaBridgeNativeTests {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 4 else { fatalError("usage: otzaria-native index-directory probe|full report.json") }
        let index = URL(fileURLWithPath: args[1], isDirectory: true)
        let engine = try OtzariaSearchEngineBridge(existingIndexURL: index)
        var checks: [String: Bool] = [:]
        var pages: [[String: Any]] = []
        let build = try OtzariaSearchEngineBridge.buildInfo()
        checks["exact_upstream_d5"] = build.upstreamCommit == "d5d59d1269bdf87fb0a6901cf31941726a0c699b"
        checks["lexical_only_build_declared"] = !build.semanticEnabled
        let request = OtzariaSearchRequest(query: "בראשית", mode: .exact, limit: 50)
        checks["cancelled_search_throws_cancellation"] = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try engine.search(request)
                return false
            } catch is CancellationError { return true }
            catch { return false }
        }.value
        if args[2] == "full" {
            let count = try engine.documentCount()
            checks["full_v40_document_count"] = count == 7_925_185
            var ids = Set<String>()
            var firstIDs: [String] = []
            var total: UInt32 = 0
            for offset in [0, 50, 100] {
                var pageRequest = request
                pageRequest.offset = offset
                let page = try engine.search(pageRequest)
                if offset == 0 { firstIDs = page.results.map(\.stableHitID); total = page.totalCount }
                checks["page_\(offset)_count"] = page.results.count == 50 && page.totalCount > 150
                checks["page_\(offset)_total"] = page.totalCount == total
                checks["page_\(offset)_metadata"] = page.results.allSatisfy {
                    !$0.title.isEmpty && !$0.text.isEmpty && $0.filePath.hasPrefix("otzaria-book:")
                }
                checks["page_\(offset)_unique"] = page.results.allSatisfy { ids.insert($0.stableHitID).inserted }
                let data = try JSONEncoder().encode(page)
                pages.append(["offset": offset, "page": try JSONSerialization.jsonObject(with: data)])
            }
            checks["pagination_over_50"] = ids.count == 150
            let firstPage = try engine.search(request)
            let key = firstPage.results.first!.filePath
            let book = Int(key.dropFirst("otzaria-book:".count))!
            let filtered = try engine.search(.init(query: request.query, mode: .exact,
                                                    facets: ["/book/\(book)"], limit: 50, bookIds: [book]))
            checks["book_filter"] = !filtered.results.isEmpty && filtered.results.allSatisfy { $0.filePath == key }
            let pointed = try engine.search(.init(query: "בְּרֵאשִׁית", mode: .exact, limit: 50))
            checks["unicode_niqqud"] = pointed.results.map(\.stableHitID) == firstIDs
            for query in ["בראשית", "משה", "שלום"] {
                for mode in [OtzariaSearchMode.exact, .fuzzy, .advanced] {
                    let page = try engine.search(.init(query: query, mode: mode, limit: 25))
                    checks["query_\(query)_\(mode)"] = !page.results.isEmpty
                }
            }
            checks["concurrent_callers_stable_ids"] = try await withThrowingTaskGroup(of: [String].self) { group in
                for _ in 0..<8 { group.addTask { try engine.search(request).results.map(\.stableHitID) } }
                var valid = true
                for try await result in group { valid = valid && result == firstIDs }
                return valid
            }
            engine.close()
            do {
                _ = try engine.search(request)
                checks["closed_engine_throws"] = false
            } catch OtzariaSearchError.engineNotAvailable { checks["closed_engine_throws"] = true }
            catch { checks["closed_engine_throws"] = false }
            let missing = index.appendingPathComponent("deliberately-missing")
            do {
                _ = try OtzariaSearchEngineBridge(existingIndexURL: missing)
                checks["missing_index_throws"] = false
            } catch { checks["missing_index_throws"] = true }
            checks["missing_index_not_created"] = !FileManager.default.fileExists(atPath: missing.path)
            let reopened = try OtzariaSearchEngineBridge(existingIndexURL: index)
            let recovered = try reopened.search(request)
            checks["reopened_ids_and_total_stable"] = recovered.results.map(\.stableHitID) == firstIDs
                && recovered.totalCount == total
            reopened.close()
        }
        engine.close()
        let report: [String: Any] = [
            "kind": "original Swift bridge -> original C ABI -> pinned d5 Rust/Tantivy lexical engine",
            "mode": args[2], "checks": checks, "pages": pages,
            "passed": checks.values.allSatisfy { $0 },
            "semanticEmbedding": "excluded; original --no-default-features lexical build",
            "cancellationScope": "cooperative before and after synchronous native calls",
            "buildInfo": try JSONSerialization.jsonObject(with: JSONEncoder().encode(build))
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: args[3]))
        print("Native Otzaria bridge: \(checks.values.filter { $0 }.count)/\(checks.count) checks")
        if !checks.values.allSatisfy({ $0 }) { exit(1) }
    }
}
