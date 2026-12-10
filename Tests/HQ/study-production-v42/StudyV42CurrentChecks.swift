import Foundation
import SQLite3
import TorahInspectorCore

// Explicit standalone host boundary reused from the original Study acceptance.
// No query, text or metadata is injected into the production services.
final class OtzariaMaktabahBridge: @unchecked Sendable {
    let database: SQLiteDatabase
    init(database: SQLiteDatabase) { self.database = database }
    func withDatabase<T>(_ work: (SQLiteDatabase) throws -> T) throws -> T { try work(database) }
}
struct CategoryData { let id: Int; let name: String; let level: Int; let order: Int; let parentId: Int? }
struct OtzariaPerformanceTelemetry: Sendable {
    static let shared = Self()
    struct Interval { func end(extra: String) {} }
    func begin(_ name: String) -> Interval { .init() }
}
struct OtzariaFileLogger: Sendable {
    static let shared = Self()
    func log(_ value: String) {}
}
private struct Input: Decodable, Sendable {
    let status: String
    let databaseSHA256: String
    let targets: [Target]
}
private struct Target: Decodable, Sendable {
    let bookID: Int
    let bookTitle: String
    let unitID: String
    let sourceLineIndices: [Int]
    let requestedCount: Int
    let completeRelationshipCount: Int
    let completeMembership: [[Int]]
    let anchoredRows: [[Int]]
}
private struct CheckFailure: Error, CustomStringConvertible { let description: String }
private func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
    guard value() else { throw CheckFailure(description: message) }
}
private func keys(_ values: [[Int]]) -> Set<String> {
    Set(values.map { $0.map(String.init).joined(separator: ":") })
}
private final class Trace: @unchecked Sendable {
    private let lock = NSLock()
    private var statements: [String: Int] = [:]
    func record(_ sql: String) { lock.withLock { statements[sql, default: 0] += 1 } }
    func snapshot() -> [String: Int] { lock.withLock { statements } }
}
// SQLite invokes this C callback on its actual query queue. Keep it outside
// MainActor just like the original full-v40 composition trace callback.
private let traceCallback: @convention(c) (UInt32, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Int32 = {
    _, context, raw, _ in
    if let context, let raw, let sql = sqlite3_sql(OpaquePointer(raw)) {
        Unmanaged<Trace>.fromOpaque(context).takeUnretainedValue().record(String(cString: sql))
    }
    return 0
}
@MainActor private final class Loads {
    var graph = 0
    var text = 0
    var active = 0
    var maximum = 0
    var raw: [String: String] = [:]
    var last: LibraryStudyLink?
}
private struct Hydrated: Sendable {
    let ordinal: Int
    let segments: [LibraryTextSegment]
}
@main struct StudyV42CurrentChecks {
    @MainActor static func main() async {
        do { try await run() }
        catch {
            let data = try! JSONSerialization.data(withJSONObject:
                ["status": "FAIL", "error": String(describing: error),
                 "scope": "Original current Linux component; no Apple UI, bridge or physical acceptance"],
                options: [.sortedKeys])
            print(String(decoding: data, as: UTF8.self))
            exit(1)
        }
    }
    @MainActor static func run() async throws {
        try require(CommandLine.arguments.count == 4, "Require immutable database URI, independent catalog, output")
        let uri = CommandLine.arguments[1]
        try require(uri.hasPrefix("file:") && uri.contains("mode=ro") && uri.contains("immutable=1"), "Read-only immutable URI required")
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        try require(input.status == "PASS_INDEPENDENT_CURRENT_V42_SQL_NATURAL_UNITS"
                    && input.databaseSHA256 == "a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9",
                    "Require independently admitted full current v42")
        try require(input.targets.map(\.requestedCount) == [100, 500, 2000]
                    && input.targets.map(\.completeRelationshipCount) == [100, 503, 2039],
                    "Retain all three complete current natural workloads")
        let database = try SQLiteDatabase(path: uri, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_FULLMUTEX, queryOnly: true)
        try require(sqlite3_db_readonly(database.dbPointer, "main") == 1, "Actual SQLite connection must be read-only")
        let bridge = OtzariaMaktabahBridge(database: database)
        let trace = Trace()
        let context = Unmanaged.passUnretained(trace).toOpaque()
        try require(sqlite3_trace_v2(database.dbPointer, UInt32(SQLITE_TRACE_STMT), traceCallback,
                                    context) == SQLITE_OK, "Native SQLite trace must be active")
        defer { sqlite3_trace_v2(database.dbPointer, 0, nil, nil) }
        var results: [[String: Any]] = []
        let output = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
        for target in input.targets {
            let started = Date()
            guard let unit = try await Task.detached(operation: {
                let reader = OtzariaReadingUnitService(database: database)
                return try reader.readingUnit(bookId: target.bookID, containingLineIndex: target.sourceLineIndices[0], mode: .chapter)
            }).value else { throw CheckFailure(description: "No original reading unit") }
            try require(unit.id == target.unitID && unit.sourceLineIndices == target.sourceLineIndices
                        && !unit.plainText.isEmpty, "Current original whole reading unit disagrees with independent SQL")
            let section = OtzariaInspectorDocumentMapper.section(from: unit, previousStartLineIndex: nil, nextStartLineIndex: nil)
            let beforeMetadata = trace.snapshot()
            let rows = try await Task.detached {
                try bridge.getAnchoredLinksMetadataForLineIndices(bookID: target.bookID, sourceLineIndices: target.sourceLineIndices)
            }.value
            let afterMetadata = trace.snapshot()
            let metadataTrace = afterMetadata.compactMap { sql, count -> [String: Any]? in
                let delta = count - (beforeMetadata[sql] ?? 0)
                return delta > 0 ? ["sql": sql, "count": delta] : nil
            }
            let metadataWindowQueries = afterMetadata.reduce(0) { total, pair in
                total + (pair.key.contains("WITH win(id)") ? pair.value - (beforeMetadata[pair.key] ?? 0) : 0)
            }
            try require(metadataWindowQueries == 1, "A complete <=400-line chapter must use one original window query")
            try require(metadataTrace.allSatisfy { !(($0["sql"] as? String ?? "").contains("JOIN line_content")) },
                        "Metadata must not eagerly read commentary content")
            let actualRows = rows.map { [$0.source.id, $0.source.linkedBookId, $0.source.linkedLineId, $0.anchorLineIndex] }
            try require(keys(actualRows) == keys(target.anchoredRows), "Complete actual anchored relationship membership differs from independent SQL")
            try require(rows.allSatisfy { $0.source.content.isEmpty }, "Metadata unexpectedly hydrated text")
            let aggregate = try await Task.detached {
                try bridge.getLinksMetadataForLineIndices(bookID: target.bookID, sourceLineIndices: target.sourceLineIndices)
            }.value
            try require(aggregate.count == target.completeRelationshipCount
                        && keys(aggregate.map { [$0.id, $0.linkedBookId, $0.linkedLineId] }) == keys(target.completeMembership),
                        "Original aggregate lost or added a complete relationship")
            let loads = Loads()
            let repository = LibraryStudyRepository(generation: { 1 }, graphLoader: { section in
                loads.graph += 1
                return try await Task.detached {
                    let fresh = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: target.bookID,
                        sourceLineIndices: target.sourceLineIndices)
                    return OtzariaInspectorRelationshipsProvider.studyGraph(section: section, rows: fresh)
                }.value
            }, textLoader: { link, version in
                guard version == nil, link.source.locator.backend == .otzaria,
                      link.source.locator.workKey.hasPrefix("book:"),
                      let book = Int(link.source.locator.workKey.dropFirst(5)) else {
                    throw CheckFailure(description: "Invalid original text identity")
                }
                let indices = try link.targetLocators.map { locator -> Int in
                    guard locator.backend == .otzaria, locator.workKey == link.source.locator.workKey,
                          case .legacyLine(let index) = locator.position else {
                        throw CheckFailure(description: "Cross-provider or cross-book hydration")
                    }
                    return index
                }
                loads.text += 1; loads.active += 1; loads.maximum = max(loads.maximum, loads.active)
                defer { loads.active -= 1 }
                let raw = try await Task.detached { try bridge.fetchStudyText(bookID: book, lineIndices: indices) }.value
                let segments = try raw.map { row -> LibraryTextSegment in
                    let key = "otzaria|book:\(book)|line:\(row.lineIndex)"
                    if let prior = loads.raw[key] {
                        try require(Data(prior.utf8) == Data(row.content.utf8), "Same actual target changed bytes")
                    }
                    loads.raw[key] = row.content
                    return OtzariaInspectorDocumentMapper.studySegment(bookID: book, lineIndex: row.lineIndex,
                        heRef: row.heRef, content: row.content)
                }
                loads.last = link
                return segments
            })
            let graph = try await repository.graph(for: section)
            try require(graph.links.count == target.completeRelationshipCount && graph.unanchoredSources.isEmpty,
                        "Original graph lost a complete relationship or source anchor")
            let warm = try await repository.graph(for: section)
            try require(graph == warm && loads.graph == 1, "Warm graph cache reread SQLite or changed graph")
            let hydrationStart = Date()
            let hydrated = try await withThrowingTaskGroup(of: Hydrated.self) { group in
                for (ordinal, link) in graph.links.enumerated() {
                    group.addTask { Hydrated(ordinal: ordinal, segments: try await repository.text(for: link)) }
                }
                var values: [Hydrated] = []
                for try await value in group { values.append(value) }
                return values.sorted { $0.ordinal < $1.ordinal }
            }
            let hydrationSeconds = Date().timeIntervalSince(hydrationStart)
            try require(hydrated.count == graph.links.count && loads.active == 0 && loads.maximum <= 3,
                        "Incomplete hydration or original physical loader bound exceeded")
            var linkRecords: [[String: Any]] = []
            for item in hydrated {
                let link = graph.links[item.ordinal]
                try require(item.segments.map(\.locator) == link.targetLocators, "Hydration lost, invented or reordered actual target span")
                try require(item.segments.allSatisfy { $0.locator.backend == .otzaria && $0.locator.workKey == link.source.locator.workKey },
                            "Cross-book or cross-provider hydrated segment")
                linkRecords.append(["id": link.id, "groupID": link.groupID,
                    "sourceLocators": link.sourceLocators.map(\.persistenceKey),
                    "targetLocators": link.targetLocators.map(\.persistenceKey),
                    "texts": item.segments.map { ["locator": $0.locator.persistenceKey, "text": $0.primaryText] }])
            }
            guard let probe = loads.last, let ordinal = graph.links.firstIndex(where: { $0.id == probe.id }) else {
                throw CheckFailure(description: "No actual completed target for cache probe")
            }
            let textCalls = loads.text
            let warmText = try await repository.text(for: probe)
            try require(warmText == hydrated[ordinal].segments && loads.text == textCalls, "Warm text cache did not reuse completed original value")
            repository.invalidate()
            let reloadedGraph = try await repository.graph(for: section)
            let reloadedText = try await repository.text(for: probe)
            try require(reloadedGraph == graph && loads.graph == 2 && reloadedText == warmText && loads.text == textCalls + 1,
                        "Invalidation did not reload an identical original graph and text")
            let rawRecords = loads.raw.keys.sorted().map { ["locator": $0, "text": loads.raw[$0]!] }
            let observed: [String: Any] = ["bookID": target.bookID, "unitID": unit.id, "sourceLineIndices": unit.sourceLineIndices,
                "sourceText": unit.plainText, "anchoredRows": actualRows, "links": linkRecords, "rawTargets": rawRecords,
                "metadataTrace": metadataTrace, "graphLoads": loads.graph, "textLoads": loads.text,
                "maximumActiveLoaders": loads.maximum, "metadataWindowQueries": metadataWindowQueries,
                "hydrationSeconds": hydrationSeconds, "componentSeconds": Date().timeIntervalSince(started)]
            let bytes = try JSONSerialization.data(withJSONObject: observed, options: [.sortedKeys])
            try require(bytes.count <= 64 * 1024 * 1024, "Complete observation exceeds budget; refuse truncation")
            let path = output.appendingPathComponent("book-\(target.bookID).json")
            try bytes.write(to: path, options: .withoutOverwriting)
            results.append(["bookID": target.bookID, "completeRelationships": graph.links.count,
                "anchoredRows": rows.count, "uniqueHydratedTargets": loads.raw.count,
                "maximumActiveLoaders": loads.maximum, "hydrationSeconds": hydrationSeconds,
                "outputBytes": bytes.count])
        }
        let summary: [String: Any] = ["status": "PASS_CURRENT_ORIGINAL_COMPONENT_V42",
            "databaseSHA256": input.databaseSHA256, "targets": results,
            "scope": "Current original SQLite, reading, graph and repository composition on Linux; explicit host and resource-generation ports",
            "appleUI": false, "iOSBridge": false, "physicalDevice": false, "performanceAcceptance": false]
        let data = try JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys])
        try data.write(to: output.appendingPathComponent("OBSERVATION.json"), options: .withoutOverwriting)
        print(String(decoding: data, as: UTF8.self))
    }
}
