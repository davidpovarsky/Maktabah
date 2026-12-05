import Foundation

struct NativeServiceFailure: Error {}

@main
struct ZayitRepositoryNativeTests {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 6 else {
            fatalError("usage: native-service-test seforim.db lexical.db index-dir fixture|corpus report.json")
        }
        let paths = ZayitSearchDataPaths(seforimDb: args[1], lexicalDb: args[2], indexDir: args[3])
        let fixture = args[4] == "fixture"
        let query = fixture ? "מבחןעימוד" : "בראשית"
        let repository = ZayitSearchRepository()
        var checks: [String: Bool] = [:]
        var pages: [[String: Any]] = []
        try await repository.configure(paths: paths)
        checks["configured_after_open"] = await repository.configured
        var ids = Set<Int64>()
        var firstIDs: [Int64] = []
        var firstBook: Int64 = 0
        for offset in [0, 50, 100] {
            let page = try await repository.search(query: query, near: 0, offset: offset, limit: 50, filters: .init())
            if offset == 0 {
                firstIDs = page.hits.map(\.lineId)
                firstBook = page.hits.first!.bookId
            }
            checks["page_\(offset)_count"] = page.hits.count == (fixture && offset == 100 ? 25 : 50)
            checks["page_\(offset)_metadata"] = page.hits.allSatisfy {
                !$0.stableBookKey.isEmpty && !$0.bookTitle.isEmpty && !$0.reference.isEmpty
                    && !$0.snippetHtml.isEmpty && !$0.matchedTerms.isEmpty
            }
            checks["page_\(offset)_unique"] = page.hits.allSatisfy { ids.insert($0.lineId).inserted }
            let encoded = try JSONEncoder().encode(page)
            pages.append(["offset": offset, "page": try JSONSerialization.jsonObject(with: encoded)])
        }
        checks["pagination_over_50"] = ids.count > 100
        let filtered = try await repository.search(query: query, near: 0, offset: 0, limit: 50,
                                                    filters: .init(bookIds: [firstBook]))
        checks["book_filter"] = !filtered.hits.isEmpty && filtered.hits.allSatisfy { $0.bookId == firstBook }
        let plain = try await repository.search(query: "שלום", near: 0, offset: 0, limit: 50, filters: .init())
        let pointed = try await repository.search(query: "שָׁלוֹם", near: 0, offset: 0, limit: 50, filters: .init())
        checks["unicode_niqqud"] = !plain.hits.isEmpty && plain.hits.map(\.lineId) == pointed.hits.map(\.lineId)

        let invalid = ZayitSearchDataPaths(seforimDb: paths.seforimDb, lexicalDb: paths.lexicalDb,
                                           indexDir: paths.indexDir + "/deliberately-missing")
        do {
            try await repository.configure(paths: invalid)
            checks["invalid_open_throws"] = false
        } catch {
            checks["invalid_open_throws"] = true
        }
        checks["failed_open_clears_configured"] = !(await repository.configured)
        do {
            _ = try await repository.search(query: query, near: 0, offset: 0, limit: 50, filters: .init())
            checks["failed_open_has_no_handle"] = false
        } catch ZayitSearchEngineBridge.BridgeError.notOpen {
            checks["failed_open_has_no_handle"] = true
        } catch {
            checks["failed_open_has_no_handle"] = false
        }
        try await repository.configure(paths: paths)
        let recovered = try await repository.search(query: query, near: 0, offset: 0, limit: 50, filters: .init())
        checks["recovery_preserves_ids"] = recovered.hits.map(\.lineId) == firstIDs

        checks["cancelled_search_throws_cancellation"] = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await repository.search(query: query, near: 0, offset: 0, limit: 50, filters: .init())
                return false
            } catch is CancellationError {
                return true
            } catch {
                return false
            }
        }.value
        checks["cancelled_configure_throws_cancellation"] = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                try await repository.configure(paths: invalid)
                return false
            } catch is CancellationError {
                return true
            } catch {
                return false
            }
        }.value
        do {
            let page = try await repository.search(query: query, near: 0, offset: 0, limit: 50, filters: .init())
            checks["cancelled_configure_preserves_live_handle"] = page.hits.map(\.lineId) == firstIDs
        } catch {
            checks["cancelled_configure_preserves_live_handle"] = false
        }
        try await repository.configure(paths: paths)
        checks["concurrent_callers_stable_ids"] = try await withThrowingTaskGroup(of: [Int64].self) { group in
            for _ in 0..<8 {
                group.addTask {
                    try await repository.search(query: query, near: 0, offset: 0, limit: 50,
                                                filters: .init()).hits.map(\.lineId)
                }
            }
            var valid = true
            for try await result in group { valid = valid && result == firstIDs }
            return valid
        }
        try await repository.validateReadOnly(paths: paths)
        checks["readonly_validate_closes_handle"] = !(await repository.configured)
        let leased = try await repository.searchReadOnly(paths: paths, query: query, near: 0,
                                                          offset: 0, limit: 50, filters: .init())
        checks["readonly_search_preserves_ids"] = leased.hits.map(\.lineId) == firstIDs
        checks["readonly_search_closes_handle"] = !(await repository.configured)
        do {
            _ = try await repository.searchReadOnly(paths: invalid, query: query, near: 0,
                                                     offset: 0, limit: 50, filters: .init())
            checks["readonly_failure_throws"] = false
        } catch {
            checks["readonly_failure_throws"] = true
        }
        checks["readonly_failure_closes_handle"] = !(await repository.configured)
        let report: [String: Any] = [
            "kind": "original Swift repository -> original C ABI -> original Rust/Tantivy",
            "mode": args[4], "query": query, "checks": checks, "pages": pages,
            "passed": checks.values.allSatisfy { $0 }, "uniqueHitIDs": ids.count,
            "cancellationScope": "cooperative before and after synchronous native calls"
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: args[5]))
        print("Native Zayit repository: \(checks.values.filter { $0 }.count)/\(checks.count) checks; report \(args[5])")
        if !checks.values.allSatisfy({ $0 }) { exit(1) }
    }
}
