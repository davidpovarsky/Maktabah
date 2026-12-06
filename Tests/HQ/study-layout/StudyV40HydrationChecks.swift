import Foundation
import SQLite3
import CryptoKit

// Portable composition observation only. Production services, mapper, repository,
// decoder and original host boundary are compiled unchanged by the driver.
// This does not execute the iOS singleton/generation bridge or any native UI.
private struct StudyV40Failure: Error, CustomStringConvertible {
    let description: String
}
private func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try value() else { throw StudyV40Failure(description: message) }
}
private func sha(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
private func jsonData(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}
private func writeNew(_ value: Any, _ path: URL) throws {
    let data = try jsonData(value)
    try require(data.count <= 16 * 1_024 * 1_024, "Complete evidence exceeds the bound; never truncate")
    try data.write(to: path, options: .withoutOverwriting)
}
private struct Catalog: Decodable, Sendable {
    let schemaVersion: Int
    let targets: [Target]
}
private struct Target: Decodable, Sendable {
    let bookID: Int
    let unitID: String
    let sourceLineIndices: [Int]
    let requestedCount: Int
    let completeRelationshipCount: Int
    let anchoredOccurrenceCount: Int
    let selectableWorkCount: Int
    let distinctCompleteSpanTargetCount: Int
    let orderedCompleteTriples: [[Int]]
    let anchoredOccurrences: [Occurrence]
    let sectionLocator: String
}
private struct Occurrence: Codable, Equatable, Sendable {
    let ordinal: Int
    let linkID: Int
    let rawConnectionType: String
    let matchedSide: Int
    let sourceBookID: Int
    let targetBookID: Int
    let linkedLineID: Int
    let linkedBookID: Int
    let linkedLineIndex: Int
    let linkedBookTitle: String
    let linkedCategoryID: Int?
    let linkedBookOrderIndex: Int?
    let linkedBookIsBaseBook: Bool
    let linkedBookDependenceType: String?
    let heRef: String?
    let anchorLineIndex: Int
    let anchorLocator: String
    let groupID: String
    let targetLocator: String
    let completeTargetLineIndices: [Int]

    var identity: String { "otzaria|\(linkID)|\(matchedSide)|\(linkedBookID)|\(linkedLineID)" }
    init(row: OtzariaAnchoredLinkedSource, ordinal: Int, sourceBook: Int) {
        let source = row.source
        self.ordinal = ordinal
        linkID = source.id; rawConnectionType = source.rawConnectionType
        matchedSide = source.matchedSide; sourceBookID = source.sourceBookId; targetBookID = source.targetBookId
        linkedLineID = source.linkedLineId; linkedBookID = source.linkedBookId
        linkedLineIndex = source.linkedLineIndex; linkedBookTitle = source.bookTitle
        linkedCategoryID = source.linkedCategoryId; linkedBookOrderIndex = source.linkedBookOrderIndex
        linkedBookIsBaseBook = source.linkedBookIsBaseBook; linkedBookDependenceType = source.linkedBookDependenceType
        heRef = source.heRef; anchorLineIndex = row.anchorLineIndex
        anchorLocator = "otzaria|book:\(sourceBook)|line:\(row.anchorLineIndex)"
        groupID = "otzaria|book:\(source.linkedBookId)"
        targetLocator = "otzaria|book:\(source.linkedBookId)|line:\(source.linkedLineIndex)"
        completeTargetLineIndices = row.linkedLineIndices
    }
}
private struct LongCatalog: Decodable, Sendable {
    let databaseSHA256: String
    let decodedTargetCount: Int
    let targets: [LongTarget]
}
private struct LongTarget: Decodable, Sendable {
    let lineID: Int
    let bookID: Int
    let lineIndex: Int
    let canonicalUTF16: Int
    let canonicalSHA256: String
    let nonemptyParagraphCount: Int
    var locator: String { "otzaria|book:\(bookID)|line:\(lineIndex)" }
}
private final class SQLTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var statements: [String: Int] = [:]
    func record(_ sql: String) { lock.withLock { statements[sql, default: 0] += 1 } }
    func snapshot() -> [String: Int] { lock.withLock { statements } }
}
private let traceCallback: @convention(c) (UInt32, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Int32 = {
    kind, context, statement, _ in
    if kind == UInt32(SQLITE_TRACE_STMT), let context, let statement,
       let sql = sqlite3_sql(OpaquePointer(statement)) {
        Unmanaged<SQLTrace>.fromOpaque(context).takeUnretainedValue().record(String(cString: sql))
    }
    return 0
}
@MainActor private final class Loads {
    var graphCalls = 0
    var textCalls = 0
    var active = 0
    var maximumActive = 0
    var rows: [OtzariaAnchoredLinkedSource] = []
    var lastCompleted: LibraryStudyLink?
}
private struct Hydrated: Sendable {
    let ordinal: Int
    let segments: [LibraryTextSegment]
}

@main struct StudyV40HydrationChecks {
    @MainActor static func main() async {
        do { try await run() }
        catch {
            let result: [String: Any] = ["status": "FAIL", "error": String(describing: error),
                "scope": "portable original Study composition, no iOS bridge/UI acceptance"]
            if let data = try? jsonData(result), let text = String(data: data, encoding: .utf8) { print(text) }
            exit(1)
        }
    }

    @MainActor private static func run() async throws {
        try require(CommandLine.arguments.count == 5, "Require immutable SQLite URI, pinned workload, long-text receipt and fresh output")
        let uri = CommandLine.arguments[1]
        try require(uri.hasPrefix("file:") && uri.contains("mode=ro") && uri.contains("immutable=1"), "Immutable database admission is required")
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        let longs = try JSONDecoder().decode(LongCatalog.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3])))
        try require(catalog.schemaVersion == 1 && catalog.targets.map(\.requestedCount) == [100, 500, 2000], "Retain original full natural units")
        try require(catalog.targets.map(\.completeRelationshipCount) == [100, 500, 2006], "Never trim 2006 relationships to the requested 2000")
        try require(longs.decodedTargetCount == 24 && longs.targets.count == 24, "Keep all original independently decoded targets")
        try require(longs.databaseSHA256 == "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01", "Long-text corpus identity differs")
        let out = URL(fileURLWithPath: CommandLine.arguments[4], isDirectory: true)
        let database = try SQLiteDatabase(path: uri, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_FULLMUTEX, queryOnly: true)
        try require(sqlite3_db_readonly(database.dbPointer, "main") == 1, "Real SQLite handle must be read-only")
        let bridge = OtzariaMaktabahBridge(database: database)
        let reader = OtzariaReadingUnitService(database: database)
        let trace = SQLTrace()
        let context = Unmanaged.passUnretained(trace).toOpaque()
        try require(sqlite3_trace_v2(database.dbPointer, UInt32(SQLITE_TRACE_STMT), traceCallback, context) == SQLITE_OK, "Actual SQLite trace could not be attached")
        defer { sqlite3_trace_v2(database.dbPointer, 0, nil, nil) }
        let longByLocator = Dictionary(uniqueKeysWithValues: longs.targets.map { ($0.locator, $0) })
        var verifiedLongs = Set<String>()
        var summary: [[String: Any]] = []
        var checks: [String] = []
        let started = Date()

        for target in catalog.targets {
            let targetStart = Date()
            guard let unit = try reader.readingUnit(bookId: target.bookID,
                containingLineIndex: target.sourceLineIndices[0], mode: .chapter) else {
                throw StudyV40Failure(description: "Original reader could not load actual source chapter")
            }
            try require(unit.id == target.unitID && unit.sourceLineIndices == target.sourceLineIndices, "Original source chapter changed")
            let section = OtzariaInspectorDocumentMapper.section(from: unit, previousStartLineIndex: nil, nextStartLineIndex: nil)
            try require(section.locator.persistenceKey == target.sectionLocator, "Source section identity changed")
            let loads = Loads()
            let repository = LibraryStudyRepository(generation: { 1 }, graphLoader: { section in
                loads.graphCalls += 1
                let loaded = try await Task.detached {
                    let rows = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: target.bookID,
                        sourceLineIndices: target.sourceLineIndices)
                    return (OtzariaInspectorRelationshipsProvider.studyGraph(section: section, rows: rows), rows)
                }.value
                loads.rows = loaded.1
                return loaded.0
            }, textLoader: { link, version in
                // Explicit portable composition boundary, not the iOS provider wrapper.
                guard version == nil, link.source.locator.backend == .otzaria,
                      link.source.locator.workKey.hasPrefix("book:"),
                      let book = Int(link.source.locator.workKey.dropFirst(5)) else {
                    throw StudyV40Failure(description: "Unexpected original Otzaria text identity")
                }
                let indices = try link.targetLocators.map { locator -> Int in
                    guard locator.backend == .otzaria, locator.workKey == link.source.locator.workKey,
                          case .legacyLine(let index) = locator.position else {
                        throw StudyV40Failure(description: "Linked target changed backend/work identity")
                    }
                    return index
                }
                loads.textCalls += 1; loads.active += 1
                loads.maximumActive = max(loads.maximumActive, loads.active)
                defer { loads.active -= 1 }
                let result = try await Task.detached {
                    try bridge.fetchStudyText(bookID: book, lineIndices: indices).map { row in
                        OtzariaInspectorDocumentMapper.studySegment(bookID: book, lineIndex: row.lineIndex,
                            heRef: row.heRef, content: row.content)
                    }
                }.value
                loads.lastCompleted = link
                return result
            })
            let graphStart = Date()
            let graph = try await repository.graph(for: section)
            let graphSeconds = Date().timeIntervalSince(graphStart)
            let rows = loads.rows.enumerated().map { Occurrence(row: $0.element, ordinal: $0.offset, sourceBook: target.bookID) }
            try require(rows == target.anchoredOccurrences, "Complete original anchored occurrence sequence differs from retained independent SQL")
            try require(rows.count == target.anchoredOccurrenceCount && loads.rows.allSatisfy { $0.source.content.isEmpty }, "Metadata must retain all anchors without loading bodies")
            try require(graph.sectionLocator == section.locator && graph.unanchoredSources.isEmpty, "Graph source scope changed")
            try require(graph.links.count == target.completeRelationshipCount, "Complete graph relationship count changed")
            let expectedRows = Dictionary(grouping: target.anchoredOccurrences, by: \.identity)
            var wholeSpans = Set<String>()
            var observedLinks: [[String: Any]] = []
            for (index, link) in graph.links.enumerated() {
                let triple = target.orderedCompleteTriples[index]
                guard let members = expectedRows[link.id], let first = members.first else {
                    throw StudyV40Failure(description: "Graph emitted a relationship absent from independent SQL")
                }
                try require([first.linkID, first.linkedBookID, first.linkedLineID] == triple, "Original relationship order changed")
                let expectedAnchors = target.sourceLineIndices.filter { sourceIndex in members.contains { $0.anchorLineIndex == sourceIndex } }
                    .map { "otzaria|book:\(target.bookID)|line:\($0)" }
                let expectedTargets = Array(Set(members.flatMap(\.completeTargetLineIndices))).sorted()
                    .map { "otzaria|book:\(first.linkedBookID)|line:\($0)" }
                try require(link.sourceLocators.map(\.persistenceKey) == expectedAnchors, "A semantic source anchor is missing, reordered or invented")
                try require(link.targetLocators.map(\.persistenceKey) == expectedTargets, "Complete target span was truncated, reordered or replaced")
                try require(link.source.locator.persistenceKey == first.targetLocator && link.groupID == first.groupID, "Graph source/work identity changed")
                try require(link.source.primaryText?.isEmpty != false, "Graph metadata must remain lazy")
                wholeSpans.formUnion(expectedTargets)
                let source = try JSONSerialization.jsonObject(with: JSONEncoder().encode(link.source))
                observedLinks.append(["ordinal": index, "id": link.id, "sourceLocators": expectedAnchors,
                    "targetLocators": expectedTargets, "source": source])
            }
            try require(wholeSpans.count == target.distinctCompleteSpanTargetCount, "Unique complete-span membership changed")
            try require(Set(graph.links.map(\.groupID)).count == target.selectableWorkCount, "A complete work was lost")
            let warmGraph = try await repository.graph(for: section)
            try require(warmGraph == graph && loads.graphCalls == 1, "Warm graph cache changed data or reread SQLite")
            checks.append("\(target.bookID): complete original anchored SQL, graph order, full span and warm graph cache")

            let textStart = Date()
            let hydrated = try await withThrowingTaskGroup(of: Hydrated.self) { group in
                for (ordinal, link) in graph.links.enumerated() {
                    group.addTask { Hydrated(ordinal: ordinal, segments: try await repository.text(for: link)) }
                }
                var values: [Hydrated] = []
                for try await value in group { values.append(value) }
                return values.sorted { $0.ordinal < $1.ordinal }
            }
            let textSeconds = Date().timeIntervalSince(textStart)
            try require(hydrated.count == graph.links.count && loads.active == 0 && loads.maximumActive <= 3,
                "Every request must finish within the original repository physical loader bound")
            var observedTexts: [[String: Any]] = []
            var actualSpans = Set<String>()
            var totalUTF16 = 0
            for value in hydrated {
                let link = graph.links[value.ordinal]
                try require(value.segments.map(\.locator) == link.targetLocators, "Hydration lost, invented or reordered a complete target")
                let records = try value.segments.map { segment -> [String: Any] in
                    let locator = segment.locator.persistenceKey
                    actualSpans.insert(locator)
                    totalUTF16 += segment.primaryText.utf16.count
                    let canonical = segment.primaryText.readerPlainText
                    if let expected = longByLocator[locator] {
                        try require(sha(Data(canonical.utf8)) == expected.canonicalSHA256
                            && canonical.utf16.count == expected.canonicalUTF16
                            && canonical.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count == expected.nonemptyParagraphCount,
                            "Original independently decoded long target text changed or was truncated")
                        verifiedLongs.insert(locator)
                    }
                    return ["locator": locator, "heRef": segment.heRef as Any? ?? NSNull(),
                        "primaryUTF8Bytes": segment.primaryText.utf8.count, "primaryUTF16": segment.primaryText.utf16.count,
                        "primarySHA256": sha(Data(segment.primaryText.utf8)),
                        "canonicalSHA256": sha(Data(canonical.utf8))]
                }
                observedTexts.append(["ordinal": value.ordinal, "linkID": link.id, "segments": records])
            }
            try require(actualSpans == wholeSpans, "Hydrated distinct target membership differs from the complete graph")
            guard let probe = loads.lastCompleted,
                  let probeIndex = graph.links.firstIndex(where: { $0.id == probe.id }) else {
                throw StudyV40Failure(description: "No actual completed request exists for cache observation")
            }
            let callsBeforeWarm = loads.textCalls
            let warmText = try await repository.text(for: probe)
            try require(warmText == hydrated[probeIndex].segments && loads.textCalls == callsBeforeWarm, "Immediate completed text cache did not reuse actual content")
            repository.invalidate()
            let reloadedGraph = try await repository.graph(for: section)
            let reloadedText = try await repository.text(for: probe)
            try require(reloadedGraph == graph && loads.graphCalls == 2, "Invalidation must reload an identical whole original graph")
            try require(reloadedText == warmText && loads.textCalls == callsBeforeWarm + 1, "Invalidation must reload identical actual target text")
            checks.append("\(target.bookID): every complete target hydrated, physical loaders <=3, warm reuse and invalidation")

            let graphData: [String: Any] = ["sectionLocator": graph.sectionLocator.persistenceKey, "links": observedLinks]
            try writeNew(graphData, out.appendingPathComponent("book-\(target.bookID)-graph.json"))
            try writeNew(observedTexts, out.appendingPathComponent("book-\(target.bookID)-texts.json"))
            summary.append(["bookID": target.bookID, "unitID": target.unitID, "requested": target.requestedCount,
                "completeRelationships": graph.links.count, "anchoredOccurrences": rows.count,
                "selectableWorks": Set(graph.links.map(\.groupID)).count, "distinctCompleteTargets": actualSpans.count,
                "hydratedRequests": hydrated.count, "textLoaderCallsBeforeInvalidation": callsBeforeWarm,
                "maximumConcurrentOriginalTextLoaders": loads.maximumActive,
                "allRequestPrimaryUTF16": totalUTF16, "graphSeconds": graphSeconds,
                "allHydrationSeconds": textSeconds, "totalSeconds": Date().timeIntervalSince(targetStart)])
        }
        try require(verifiedLongs == Set(longs.targets.map(\.locator)), "All 24 original long-text witnesses must be observed")
        checks.append("All 24 retained independently decoded complete text witnesses match native original decoder/mapping output")
        let statements = trace.snapshot()
        try writeNew(statements, out.appendingPathComponent("SQL-TRACE.json"))
        let result: [String: Any] = ["status": "PASS", "checks": checks, "targets": summary,
            "retainedLongTargetsMatched": verifiedLongs.count,
            "actualSQLStatementExecutions": statements.values.reduce(0, +),
            "distinctActualSQLStatements": statements.count,
            "seconds": Date().timeIntervalSince(started),
            "scope": "portable original SQLite anchored metadata, static Study mapper and repository composition",
            "originalIOSBridgeExecuted": false, "nativeUIExecuted": false,
            "physicalDeviceExecuted": false, "performanceAcceptance": false]
        try writeNew(result, out.appendingPathComponent("OBSERVATION.json"))
        print(String(decoding: try jsonData(result), as: UTF8.self))
    }
}
