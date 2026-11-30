import Foundation
import SQLite3

// Host lifetime, two DTOs and telemetry are explicit boundaries. The SQLite
// wrapper, query, schema projection, decoder, models and classifier are production.
final class OtzariaMaktabahBridge: @unchecked Sendable {
    let database: SQLiteDatabase
    init(database: SQLiteDatabase) { self.database = database }
    func withDatabase<T>(_ work: (SQLiteDatabase) throws -> T) throws -> T { try work(database) }
}
struct CategoryData { let id: Int; let name: String; let level: Int; let order: Int; let parentId: Int? }
struct TorahLinkedSource: Sendable { typealias ID = String; let id: ID; let sourceRef: String }
struct OtzariaPerformanceTelemetry: Sendable {
    static let shared = Self()
    struct Interval { func end(extra: String) {} }
    func begin(_ name: String) -> Interval { .init() }
}
struct OtzariaFileLogger: Sendable { static let shared = Self(); func log(_ value: String) {} }
final class StudySQLTrace: @unchecked Sendable {
    let lock = NSLock()
    private var values: [String] = []
    func append(_ sql: String) { lock.lock(); values.append(sql); lock.unlock() }
    func snapshot() -> [String] { lock.lock(); defer { lock.unlock() }; return values }
}
enum StudySQLError: Error { case failed(String) }

@main struct StudySQLiteAcceptance {
    static func expect(_ value: @autoclosure () -> Bool, _ message: String) throws {
        guard value() else { throw StudySQLError.failed(message) }
    }

    static func main() async throws {
        let db = try SQLiteDatabase(path: CommandLine.arguments[1],
            flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, queryOnly: true)
        let bridge = OtzariaMaktabahBridge(database: db)
        let trace = StudySQLTrace()
        let context = Unmanaged.passUnretained(trace).toOpaque()
        precondition(sqlite3_trace_v2(db.dbPointer, UInt32(SQLITE_TRACE_STMT), { _, context, raw, _ in
            if let context, let raw, let sql = sqlite3_sql(OpaquePointer(raw)) {
                Unmanaged<StudySQLTrace>.fromOpaque(context).takeUnretainedValue().append(String(cString: sql))
            }
            return 0
        }, context) == SQLITE_OK)
        defer { sqlite3_trace_v2(db.dbPointer, 0, nil, nil) }
        OtzariaLineSourcesService.clearCategoryCache()
        let rows = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: 1, sourceLineIndices: [4, 0, 4])
        let first = rows.filter { $0.source.id == 1 }
        try expect(first.map(\.anchorLineIndex).sorted() == [0, 4], "every real base anchor retained exactly")
        try expect(first.allSatisfy { $0.linkedLineIndices == [10, 12] }, "noncontiguous target span retained")
        try expect(first.allSatisfy { $0.source.content.isEmpty }, "metadata did not decompress commentary")
        let inverse = rows.filter { $0.source.id == 3 }
        try expect(inverse.count == 1 && inverse[0].source.matchedSide == 1 && inverse[0].anchorLineIndex == 4,
                   "inverse relationship keeps source anchor and orientation")
        try expect(inverse[0].linkedLineIndices == [20, 21], "inverse coverage uses opposite side")
        try expect(!rows.contains { $0.source.id == 2 }, "suppressed side cannot reappear")
        let sameWork = rows.filter { $0.source.id == 4 }
        try expect(sameWork.count == 1 && sameWork[0].source.matchedSide == 1, "same-book hidden-forward inverse rule")
        let legacy = try bridge.getLinksMetadataForLineIndices(bookID: 1, sourceLineIndices: [0, 4])
        try expect(Set(legacy.map(\.id)) == [1, 3, 4] && legacy.count == 3, "legacy aggregate preserves existing dedup")
        let sparse = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: 1, sourceLineIndices: [2])
        try expect(!sparse.contains { $0.source.id == 1 }, "range gaps are not invented")

        let before = trace.snapshot().count
        _ = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: 1, sourceLineIndices: (0..<401).map { $0 * 2 })
        let queries = trace.snapshot().dropFirst(before).filter { $0.contains("WITH win(id)") }
        try expect(queries.count == 2 && queries.allSatisfy { !$0.contains("linked_content") }, "401-line batching and zero eager text")
        let text = try bridge.fetchStudyText(bookID: 2, lineIndices: [12, 10, 12])
        try expect(text.map(\.lineIndex) == [10, 12] && text.map(\.content) == ["commentary ten", "commentary twelve"],
                   "exact target rows decoded, no intermediate rows")
        let formatted = OtzariaInspectorDocumentMapper.studySegment(bookID: 2, lineIndex: 12,
            heRef: "ref12", content: "<p>אָב</p><p>בֵּן &apos;שני&apos;</p>")
        try expect(formatted.primaryText == "אָב\nבֵּן 'שני'"
            && formatted.locator == TextLocator(backend: .otzaria, workKey: "book:2", position: .legacyLine(12)),
            "target paragraphs use original native plain-text conversion and real locator")

        let section = LibraryTextSection(locator: .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(0)),
            displayRef: "Base", heRef: nil, segments: [0, 2, 4].map {
                LibraryTextSegment(locator: .init(backend: .otzaria, workKey: "book:1", position: .legacyLine($0)),
                    heRef: nil, primaryText: "base", translation: nil)
            }, previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let graph = OtzariaInspectorRelationshipsProvider.studyGraph(section: section, rows: rows)
        let forward = graph.links.first { $0.id.contains("|1|0|") }!
        try expect(forward.sourceLocators.map(\.position) == [.legacyLine(0), .legacyLine(4)], "unified graph preserves anchors")
        try expect(forward.targetLocators.map(\.position) == [.legacyLine(10), .legacyLine(12)], "unified graph preserves target span")
        try expect(forward.isCommentary && forward.groupID == "otzaria|book:2", "classification and provider work identity")
        try await Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: 1, sourceLineIndices: [0])
                throw StudySQLError.failed("cancelled metadata request executed")
            } catch is CancellationError {}
        }.value
        print("PASS actual SQLite: forward/inverse/suppressed/same-book links, exact source and target coverage, sparse gaps, legacy dedup, 401-line batch, lazy target decoding, Otzaria neutral graph, cancellation")
    }
}
