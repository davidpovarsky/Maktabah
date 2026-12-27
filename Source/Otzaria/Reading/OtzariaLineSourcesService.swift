import Foundation
import SQLite3
#if !OTZARIA_INSPECTOR_MAPPING_TESTS
import TorahInspectorCore
#endif

/// A relationship occurrence retains the precise side and source row that
/// matched the displayed unit. The Inspector's historical aggregate is unchanged.
struct OtzariaAnchoredLinkedSource: Sendable {
    let anchorLineIndex: Int
    let linkedLineIndices: [Int]
    let currentBookIsBaseBook: Bool
    let source: OtzariaLinkedSource
}

#if !OTZARIA_INSPECTOR_MAPPING_TESTS
/// A capability snapshot belongs to one live SQLite connection with read-only main.
/// Values retain no database handle/lease and no mutable ZSTD decoder. Version
/// reads and reconstruction stay outside this short metadata-cache lock.
private final class OtzariaStudyTextCapabilitiesCache: @unchecked Sendable {
    static let shared = OtzariaStudyTextCapabilitiesCache()

    private struct Cookie: Equatable {
        let schemaVersion: Int
        let dataVersion: Int
        let temporarySchemaVersion: Int
        let connectionChanges: Int64
    }
    private final class Entry {
        weak var database: SQLiteDatabase?
        let connection: OpaquePointer
        let cookie: Cookie
        var value: OtzariaDatabaseCapabilities?
        var cost = 0

        init(database: SQLiteDatabase, cookie: Cookie) {
            self.database = database
            connection = database.dbPointer
            self.cookie = cookie
        }

        func matches(_ database: SQLiteDatabase, cookie: Cookie) -> Bool {
            self.database === database && connection == database.dbPointer && self.cookie == cookie
        }
    }

    private let lock = NSLock()
    private var entries: [ObjectIdentifier: Entry] = [:]
    private var order: [ObjectIdentifier] = []
    private var totalCost = 0
    private let maximumEntries = 4
    private let maximumCost = 1_024 * 1_024

    func value(for database: SQLiteDatabase) throws -> OtzariaDatabaseCapabilities {
        try Task.checkCancellation()
        // Mutable connection owners keep their existing uncached behavior.
        guard sqlite3_db_readonly(database.dbPointer, "main") == 1 else {
            return try OtzariaDatabaseCapabilities(database: database)
        }
        let key = ObjectIdentifier(database)
        for _ in 0..<2 {
            try Task.checkCancellation()
            let before = try cookie(in: database)
            let (entry, cached) = lock.withLock {
                for expired in Array(entries.keys) where entries[expired]?.database == nil {
                    remove(expired)
                }
                let entry: Entry
                if let existing = entries[key], existing.matches(database, cookie: before) {
                    entry = existing
                } else {
                    remove(key)
                    entry = Entry(database: database, cookie: before)
                    entries[key] = entry
                }
                order.removeAll { $0 == key }
                order.append(key)
                trim()
                return (entry, entry.value)
            }
            do {
                try Task.checkCancellation()
                if let cached {
                    let after = try cookie(in: database)
                    try Task.checkCancellation()
                    guard before == after else {
                        discard(entry, key: key, onlyIfEmpty: false)
                        continue
                    }
                    return cached
                }
                let value = try OtzariaDatabaseCapabilities(database: database)
                try Task.checkCancellation()
                let after = try cookie(in: database)
                guard before == after else {
                    discard(entry, key: key, onlyIfEmpty: false)
                    continue
                }
                let cost = Self.retainedCost(value)
                let published = try lock.withLock { () throws -> OtzariaDatabaseCapabilities? in
                    try Task.checkCancellation()
                    guard let current = entries[key] else { return value }
                    // A later connection snapshot owns its own entry. A cold
                    // concurrent builder cannot publish over that snapshot.
                    guard current === entry else {
                        return current.matches(database, cookie: before) ? (current.value ?? value) : nil
                    }
                    guard current.matches(database, cookie: after) else { return nil }
                    if let cached = current.value { return cached }
                    guard cost <= maximumCost else {
                        remove(key)
                        return value
                    }
                    current.value = value
                    current.cost = cost
                    totalCost += cost
                    trim()
                    return value
                }
                if let published { return published }
            } catch {
                discard(entry, key: key, onlyIfEmpty: true)
                throw error
            }
        }
        // Match the original bridge policy for a source changed during a read.
        throw CancellationError()
    }

    private func cookie(in database: SQLiteDatabase) throws -> Cookie {
        try Task.checkCancellation()
        let schemaRows = try database.fetch(query: "PRAGMA main.schema_version") { $0.int(at: 0) }
        let dataRows = try database.fetch(query: "PRAGMA main.data_version") { $0.int(at: 0) }
        // The original initializer uses unqualified table_xinfo and metadata
        // reads. A read-only main database can still have writable TEMP tables.
        let temporaryRows = try database.fetch(query: "PRAGMA temp.schema_version") { $0.int(at: 0) }
        try Task.checkCancellation()
        guard let schema = schemaRows.first, let data = dataRows.first,
              let temporary = temporaryRows.first else {
            throw SQLiteError.executionFailed("Could not read the original SQLite connection version.")
        }
        return Cookie(schemaVersion: schema, dataVersion: data,
            temporarySchemaVersion: temporary, connectionChanges: sqlite3_total_changes64(database.dbPointer))
    }

    private func discard(_ entry: Entry, key: ObjectIdentifier, onlyIfEmpty: Bool) {
        lock.withLock {
            guard entries[key] === entry, !onlyIfEmpty || entry.value == nil else { return }
            remove(key)
        }
    }

    /// These helpers are called only while holding the metadata-cache lock.
    private func remove(_ key: ObjectIdentifier) {
        if let removed = entries.removeValue(forKey: key) { totalCost -= removed.cost }
        order.removeAll { $0 == key }
    }

    private func trim() {
        while (entries.count > maximumEntries || totalCost > maximumCost), let first = order.first {
            remove(first)
        }
    }

    private static func retainedCost(_ value: OtzariaDatabaseCapabilities) -> Int {
        func strings(_ values: Set<String>) -> Int {
            values.reduce(0) { $0 + $1.utf8.count + 64 }
        }
        func metadata(_ values: [String: String]) -> Int {
            values.reduce(0) { $0 + $1.key.utf8.count + $1.value.utf8.count + 96 }
        }
        return strings(value.tables) + strings(value.indexes)
            + value.columns.reduce(0) { $0 + $1.key.utf8.count + strings($1.value) + 96 }
            + metadata(value.schemaMetadata) + metadata(value.databaseMetadata)
    }
}

extension OtzariaMaayanotBridge {
    func fetchLinksForLine(_ line: OtzariaLineAnchor) throws -> [OtzariaLinkedSource] {
        try getLinks(
            bookID: line.bookId,
            sourceLineIndices: [line.lineIndex],
            includeContent: true
        )
    }

    func getLinksForLine(_ line: OtzariaLineAnchor) -> [OtzariaLinkedSource] {
        do {
            return try fetchLinksForLine(line)
        } catch {
            OtzariaFileLogger.shared.log("[OtzariaLineSourcesService] getLinksForLine error lineId=\(line.id) bookId=\(line.bookId) lineIndex=\(line.lineIndex) error=\(error.localizedDescription)")
            return []
        }
    }

    func getLinksForReadingUnit(_ unit: OtzariaReadingUnit) throws -> [OtzariaLinkedSource] {
        try getLinks(
            bookID: unit.bookId,
            sourceLineIndices: unit.sourceLineIndices,
            includeContent: true
        )
    }

    func getLinksMetadataForLineIndices(bookID: Int, sourceLineIndices: [Int], includeContent: Bool = false) throws -> [OtzariaLinkedSource] {
        let interval = OtzariaPerformanceTelemetry.shared.begin("Bridge.getLinksMetadataForLineIndices")
        defer { interval.end(extra: "bookID=\(bookID) lines=\(sourceLineIndices.count)") }
        return try getLinks(
            bookID: bookID,
            sourceLineIndices: sourceLineIndices,
            includeContent: includeContent
        )
    }

    func getLinksMetadataForReadingUnit(_ unit: OtzariaReadingUnit, includeContent: Bool = false) throws -> [OtzariaLinkedSource] {
        let interval = OtzariaPerformanceTelemetry.shared.begin("Bridge.getLinksMetadataForReadingUnit")
        defer { interval.end(extra: "unitId=\(unit.id) lines=\(unit.sourceLineIndices.count)") }
        return try getLinks(
            bookID: unit.bookId,
            sourceLineIndices: unit.sourceLineIndices,
            includeContent: includeContent
        )
    }

    /// Otzaria parity path for a displayed unit. The query is bounded by the
    /// unit's exact line indexes (not MIN...MAX), includes forward and inverse
    /// relationships, range coverage, and per-side suppression, and never opens
    /// one SQLite connection per line.
    private func getLinks(bookID: Int, sourceLineIndices: [Int], includeContent: Bool = false) throws -> [OtzariaLinkedSource] {
        try getLinkRows(bookID: bookID, sourceLineIndices: sourceLineIndices,
                        includeContent: includeContent, preserveAnchors: false).map(\.source)
    }

    func getAnchoredLinksMetadataForLineIndices(bookID: Int, sourceLineIndices: [Int]) throws -> [OtzariaAnchoredLinkedSource] {
        try getLinkRows(bookID: bookID, sourceLineIndices: sourceLineIndices,
                        includeContent: false, preserveAnchors: true)
    }

    /// `automaticOnly` reads just the machine-detected citations of these lines
    /// in other books. They are one-way by design in the database and can be
    /// very many, so the ordinary query leaves them out.
    private func getLinkRows(bookID: Int, sourceLineIndices: [Int], includeContent: Bool,
                             preserveAnchors: Bool, automaticOnly: Bool = false) throws -> [OtzariaAnchoredLinkedSource] {
        try Task.checkCancellation()
        let uniqueIndexes = Array(Set(sourceLineIndices)).sorted()
        guard !uniqueIndexes.isEmpty else { return [] }

        do {
            return try withDatabase { db in
                try Task.checkCancellation()
                let categories = try categoryMap(in: db)
                let resolver = OtzariaCategoryPathResolver(categoriesById: categories)
                let schema = try OtzariaBookSchemaCompatibility.projection(in: db, alias: "linked_book")
                let currentBookSchema = try OtzariaBookSchemaCompatibility.projection(in: db, alias: "book")
                let capabilities = try OtzariaDatabaseCapabilities(database: db)
                let relation = Self.relationExpression(capabilities: capabilities)
                let shelfOrder = Self.shelfOrder(of: categories)
                let content = includeContent ? OtzariaLineContentCompatibility.projection(
                    capabilities: capabilities,
                    lineAlias: "linked_line",
                    contentAlias: "linked_content"
                ) : nil
                let decoder = includeContent ? try OtzariaLineContentDecoder(database: db, capabilities: capabilities) : nil
                var byIdentity: [String: OtzariaAnchoredLinkedSource] = [:]

                let currentBookIsBaseBook = try db.fetch(query: "SELECT \(currentBookSchema.isBaseBook) FROM book WHERE id = ?", parameters: [bookID]) { row in
                    row.int(at: 0) == 1
                }.first ?? true

                // Each index appears in the forward and inverse arms. 400 keeps
                // the statement below SQLite's common 999-variable limit.
                for start in stride(from: 0, to: uniqueIndexes.count, by: 400) {
                    try Task.checkCancellation()
                    let indexes = Array(uniqueIndexes[start..<min(start + 400, uniqueIndexes.count)])
                    let placeholders = Array(repeating: "?", count: indexes.count).joined(separator: ",")
                    let forwardCoverage = capabilities.hasLinkRanges
                        ? "UNION SELECT link.id, 0, coverage.lineId FROM link_coverage coverage JOIN link ON link.id = coverage.linkId WHERE coverage.side = 0 AND link.sourceBookId = \(bookID) AND coverage.lineId IN (SELECT id FROM win)"
                        : ""
                    let inverseCoverage = capabilities.hasLinkRanges
                        ? "UNION SELECT link.id, 1, coverage.lineId FROM link_coverage coverage JOIN link ON link.id = coverage.linkId WHERE coverage.side = 1 AND link.targetBookId = \(bookID) AND coverage.lineId IN (SELECT id FROM win)"
                        : ""
                    let forwardSuppression = capabilities.hasSuppressedLinkSides
                        ? "AND NOT EXISTS (SELECT 1 FROM link_suppressed_side hidden WHERE hidden.linkId = link.id AND hidden.side = 0)"
                        : ""
                    let inverseSuppression = capabilities.hasSuppressedLinkSides
                        ? "AND NOT EXISTS (SELECT 1 FROM link_suppressed_side hidden WHERE hidden.linkId = link.id AND hidden.side = 1)"
                        : ""

                    // Metadata only: decode no commentary content until selected.
                    // The opposite side's real coverage supplies the complete target
                    // span, including non-contiguous ranges, without inventing indexes.
                    let targetCoverage = preserveAnchors && capabilities.hasLinkRanges
                        ? """
                          (SELECT GROUP_CONCAT(target_line.lineIndex)
                           FROM link_coverage target_coverage
                           JOIN line target_line ON target_line.id = target_coverage.lineId
                           WHERE target_coverage.linkId = resolved.linkId
                             AND target_coverage.side = 1 - resolved.matchedSide
                             AND target_line.bookId = resolved.linkedBookId)
                          """
                        : "NULL"

                    let dependentTypes = Self.sqlList([
                        "COMMENTARY", "SUPER_COMMENTARY", "TARGUM", "MIDRASH",
                        "PARSHANUT", "DIBUR_HAMATCHIL", "ELUCIDATION",
                        "EXPLICATION", "FOOTNOTES",
                    ])
                    let referenceTypes = Self.sqlList([
                        "REFERENCE", "QUOTATION", "MESORAT_HASHAS", "EIN_MISHPAT",
                        "MISHNAH_IN_TALMUD", "RELATED", "OTHER", "SIFREI_MITZVOT",
                        "ESSAY", "ALLUSION", "LITURGY", "LAW", "SUMMARY",
                    ])
                    let inverseTypes = automaticOnly ? "'LINKER'" : capabilities.hasSuppressedLinkSides
                        ? "\(dependentTypes), \(referenceTypes)"
                        : dependentTypes
                    let inverseSameBook = capabilities.hasSuppressedLinkSides
                        ? """
                          AND (link.sourceBookId != link.targetBookId OR (
                            connection_type.name IN (\(referenceTypes))
                            AND (
                              EXISTS (
                                SELECT 1 FROM link_suppressed_side source_hidden
                                WHERE source_hidden.linkId = link.id AND source_hidden.side = 0
                              )
                              OR (
                                matched.anchorLineId != link.sourceLineId
                                \(capabilities.hasLinkRanges ? "AND NOT EXISTS (SELECT 1 FROM link_coverage source_coverage WHERE source_coverage.linkId = link.id AND source_coverage.side = 0 AND source_coverage.lineId = matched.anchorLineId)" : "")
                              )
                            )
                          ))
                          """
                        : "AND link.sourceBookId != link.targetBookId"

                    var parameters: [Any] = [bookID]
                    parameters.append(contentsOf: indexes)

                    let values = try db.fetch(query: """
                        WITH win(id) AS (
                            SELECT id FROM line
                            WHERE bookId = ? AND lineIndex IN (\(placeholders))
                        ), matched(linkId, matchedSide, anchorLineId) AS (
                            SELECT link.id, 0, link.sourceLineId
                            FROM link
                            WHERE link.sourceBookId = \(bookID)
                              AND link.sourceLineId IN (SELECT id FROM win)
                            \(forwardCoverage)
                            UNION
                            SELECT link.id, 1, link.targetLineId
                            FROM link
                            WHERE link.targetBookId = \(bookID)
                              AND link.targetLineId IN (SELECT id FROM win)
                            \(inverseCoverage)
                        ), resolved AS (
                            SELECT DISTINCT
                                link.id AS linkId,
                                COALESCE(connection_type.name, 'OTHER') AS rawConnectionType,
                                matched.matchedSide AS matchedSide,
                                \(preserveAnchors ? "matched.anchorLineId" : "NULL") AS anchorLineId,
                                link.sourceBookId AS sourceBookId,
                                link.targetBookId AS targetBookId,
                                CASE matched.matchedSide
                                    WHEN 0 THEN link.targetLineId ELSE link.sourceLineId
                                END AS linkedLineId,
                                CASE matched.matchedSide
                                    WHEN 0 THEN link.targetBookId ELSE link.sourceBookId
                                END AS linkedBookId
                            FROM matched
                            JOIN link ON link.id = matched.linkId
                            LEFT JOIN connection_type ON connection_type.id = link.connectionTypeId
                            WHERE (
                                matched.matchedSide = \(automaticOnly ? "-1" : "0")
                                \(forwardSuppression)
                            ) OR (
                                matched.matchedSide = 1
                                AND connection_type.name IN (\(inverseTypes))
                                \(inverseSuppression)
                                \(inverseSameBook)
                            )
                        )
                        SELECT resolved.linkId,
                               resolved.rawConnectionType,
                               resolved.matchedSide,
                               resolved.sourceBookId,
                               resolved.targetBookId,
                               resolved.linkedLineId,
                               resolved.linkedBookId,
                               linked_line.lineIndex,
                               linked_book.title,
                               \(schema.filePath),
                               linked_book.categoryId,
                               linked_book.orderIndex,
                               \(schema.isBaseBook),
                               \(schema.dependenceType),
                               linked_line.heRef\(includeContent ? ", \(content?.expression ?? "")" : ""),
                               anchor_line.lineIndex,
                               \(targetCoverage),
                               \(relation)
                        FROM resolved
                        JOIN link relation_link ON relation_link.id = resolved.linkId
                        JOIN book current_book ON current_book.id = \(bookID)
                        JOIN line linked_line ON linked_line.id = resolved.linkedLineId
                        \(includeContent ? (content?.join ?? "") : "")
                        JOIN book linked_book ON linked_book.id = resolved.linkedBookId
                        LEFT JOIN line anchor_line ON anchor_line.id = resolved.anchorLineId
                        ORDER BY linked_book.orderIndex, linked_line.lineIndex, resolved.linkId
                    """, parameters: parameters) { row in
                        try Task.checkCancellation()
                        let linkId = row.int(at: 0)
                        let rawConnectionType = row.string(at: 1) ?? "OTHER"
                        let matchedSide = row.int(at: 2)
                        let sourceBookId = row.int(at: 3)
                        let targetBookId = row.int(at: 4)
                        let linkedLineId = row.int(at: 5)
                        let linkedBookId = row.int(at: 6)
                        let linkedLineIndex = row.int(at: 7)
                        let bookTitle = row.string(at: 8) ?? "ללא שם"
                        let bookPath = row.string(at: 9)
                        let linkedCategoryID = row.isNull(at: 10) ? nil : row.int(at: 10)
                        let linkedBookOrderIndex = row.isNull(at: 11) ? nil : row.int(at: 11)
                        let linkedBookIsBaseBook = row.int(at: 12) == 1
                        let linkedBookDependenceType = row.string(at: 13)
                        let heRef = row.string(at: 14)
                        let rawText = includeContent ? (try decoder?.decode(row: row, at: 15) ?? "") : ""
                        let contentText = MishnahEditionPolicy.otzariaLine(title: bookTitle, heRef: heRef, original: rawText)?.text ?? rawText
                        let categoryPath = resolver.path(for: linkedCategoryID)
                        let relation = OtzariaBookRelation(rawValue: row.int(at: includeContent ? 18 : 17)) ?? .unknown

                        let classification = OtzariaRelationshipClassifier.classify(
                            rawConnectionType: rawConnectionType,
                            matchedSide: matchedSide,
                            currentBookId: bookID,
                            currentBookIsBaseBook: currentBookIsBaseBook,
                            linkedBookId: linkedBookId,
                            linkedBookTitle: bookTitle,
                            linkedBookIsBaseBook: linkedBookIsBaseBook,
                            linkedBookDependenceType: linkedBookDependenceType,
                            linkedCategoryPath: categoryPath,
                            relation: relation
                        )

                        var source = OtzariaLinkedSource(
                            id: linkId,
                            connectionType: classification.displayType,
                            linkedLineId: linkedLineId,
                            linkedBookId: linkedBookId,
                            linkedLineIndex: linkedLineIndex,
                            bookTitle: bookTitle,
                            bookPath: bookPath,
                            linkedCategoryId: linkedCategoryID,
                            linkedCategoryPath: categoryPath,
                            linkedBookOrderIndex: linkedBookOrderIndex,
                            heRef: heRef,
                            content: contentText,
                            rawConnectionType: rawConnectionType,
                            matchedSide: matchedSide,
                            sourceBookId: sourceBookId,
                            targetBookId: targetBookId,
                            linkedBookIsBaseBook: linkedBookIsBaseBook,
                            linkedBookDependenceType: linkedBookDependenceType
                        )
                        source.relation = relation
                        let anchorColumn: Int32 = includeContent ? 16 : 15
                        let covered = (row.string(at: anchorColumn + 1) ?? "")
                            .split(separator: ",").compactMap { Int($0) }
                        return OtzariaAnchoredLinkedSource(
                            anchorLineIndex: preserveAnchors ? row.int(at: anchorColumn) : -1,
                            linkedLineIndices: Array(Set(covered + [linkedLineIndex])).sorted(),
                            currentBookIsBaseBook: currentBookIsBaseBook,
                            source: source
                        )
                    }

                    for value in values {
                        let source = value.source
                        let base = "\(source.id):\(source.linkedBookId):\(source.linkedLineId)"
                        let key = preserveAnchors ? "\(base):\(source.matchedSide):\(value.anchorLineIndex)" : base
                        byIdentity[key] = value
                    }
                }

                try Task.checkCancellation()
                // A book's own number restarts on every shelf, so the shelves decide first.
                return byIdentity.values.sorted {
                    let leftShelf = $0.source.linkedCategoryId.flatMap { shelfOrder[$0] } ?? [Int.max]
                    let rightShelf = $1.source.linkedCategoryId.flatMap { shelfOrder[$0] } ?? [Int.max]
                    if leftShelf != rightShelf { return leftShelf.lexicographicallyPrecedes(rightShelf) }
                    let left = ($0.source.linkedBookOrderIndex ?? Int.max, $0.source.linkedLineIndex, $0.source.id, $0.anchorLineIndex)
                    let right = ($1.source.linkedBookOrderIndex ?? Int.max, $1.source.linkedLineIndex, $1.source.id, $1.anchorLineIndex)
                    return left < right
                }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            OtzariaFileLogger.shared.log(
                "[OtzariaMaayanotBridge] getLinks error bookId=\(bookID) "
                    + "lineCount=\(uniqueIndexes.count) error=\(error.localizedDescription)"
            )
            throw error
        }
    }

    /// 1 = the linked book comments on the open one, 2 = the open book comments on
    /// it, 3 = it comments on another book. The link's own orientation decides,
    /// then the declared base texts, then a title such as "אבן עזרא על שמות".
    private static func relationExpression(capabilities: OtzariaDatabaseCapabilities) -> String {
        var cases: [String] = []
        if capabilities.hasColumn("baseProvenance", in: OtzariaSchema.Table.link) {
            cases.append("WHEN relation_link.baseProvenance > 0 THEN CASE resolved.matchedSide WHEN 0 THEN 1 ELSE 2 END")
        }
        if capabilities.hasTable(OtzariaSchema.Table.bookBaseText) {
            cases += [
                "WHEN EXISTS (SELECT 1 FROM book_base_text bt WHERE bt.bookId = linked_book.id AND bt.baseBookId = current_book.id) THEN 1",
                "WHEN EXISTS (SELECT 1 FROM book_base_text bt WHERE bt.bookId = current_book.id AND bt.baseBookId = linked_book.id) THEN 2",
                "WHEN EXISTS (SELECT 1 FROM book_base_text bt WHERE bt.bookId = linked_book.id) THEN 3",
            ]
        }
        cases.append("""
            WHEN instr(linked_book.title, ' על ') > 0 AND EXISTS (
                SELECT 1 FROM book subject
                WHERE subject.title = substr(linked_book.title, instr(linked_book.title, ' על ') + 4)
                  AND subject.title <> current_book.title) THEN 3
            """)
        return "CASE \(cases.joined(separator: " ")) ELSE 0 END"
    }

    /// Every category's place in the library, from its top shelf down. The
    /// catalogue marks "after the others" with a negative number.
    private static func shelfOrder(of categories: [Int: CategoryData]) -> [Int: [Int]] {
        categories.mapValues { category in
            var chain: [Int] = [], current: CategoryData? = category, visited = Set<Int>()
            while let step = current, visited.insert(step.id).inserted {
                chain += [step.id, step.order >= 0 ? step.order : 1_000 - step.order]
                current = step.parentId.flatMap { categories[$0] }
            }
            return chain.reversed()
        }
    }

    /// Citations of these lines that the database's automatic linker found in
    /// other books, one row per citing line.
    func getAutomaticLinks(bookID: Int, sourceLineIndices: [Int]) throws -> [OtzariaLinkedSource] {
        var seen = Set<Int>()
        return try getLinkRows(bookID: bookID, sourceLineIndices: sourceLineIndices, includeContent: false,
                               preserveAnchors: false, automaticOnly: true)
            .map(\.source).filter { seen.insert($0.linkedLineId).inserted }
    }

    /// The number of rows `getAutomaticLinks` would return, from indexes only.
    func countAutomaticLinks(bookID: Int, sourceLineIndices: [Int]) throws -> Int {
        let indexes = Array(Set(sourceLineIndices)).sorted()
        guard !indexes.isEmpty else { return 0 }
        return try withDatabase { db in
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let coverage = capabilities.hasLinkRanges ? """
                UNION SELECT coverage.linkId FROM win CROSS JOIN link_coverage coverage
                ON coverage.lineId = win.id AND coverage.side = 1
                """ : ""
            let suppression = capabilities.hasSuppressedLinkSides
                ? "AND NOT EXISTS (SELECT 1 FROM link_suppressed_side hidden WHERE hidden.linkId = link.id AND hidden.side = 1)" : ""
            var lines = Set<Int>()
            for start in stride(from: 0, to: indexes.count, by: 400) {
                try Task.checkCancellation()
                let chunk = Array(indexes[start..<min(start + 400, indexes.count)])
                let rows = try db.fetch(query: """
                    WITH win(id) AS (
                        SELECT id FROM line WHERE bookId = ?
                        AND lineIndex IN (\(Array(repeating: "?", count: chunk.count).joined(separator: ",")))
                    ), hit(id) AS (
                        SELECT link.id FROM win CROSS JOIN link ON link.targetLineId = win.id
                        \(coverage)
                    )
                    SELECT DISTINCT link.sourceLineId FROM hit CROSS JOIN link ON link.id = hit.id
                    WHERE link.connectionTypeId = (SELECT id FROM connection_type WHERE name = 'LINKER')
                      AND link.targetBookId = \(bookID) AND link.sourceBookId <> \(bookID) \(suppression)
                    """, parameters: [bookID] + chunk) { $0.int(at: 0) }
                lines.formUnion(rows)
            }
            return lines.count
        }
    }

    func authorNames(forBookIds bookIds: [Int]) -> [Int: String] {
        let uniqueBookIds = Array(Set(bookIds)).filter { $0 > 0 }
        guard !uniqueBookIds.isEmpty else { return [:] }
        var result: [Int: String] = [:]

        do {
            try withDatabase { db in
                for start in stride(from: 0, to: uniqueBookIds.count, by: 400) {
                    let chunk = Array(uniqueBookIds[start..<min(start + 400, uniqueBookIds.count)])
                    let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
                    let query = """
                        SELECT ba.bookId, a.name
                        FROM book_author ba
                        JOIN author a ON a.id = ba.authorId
                        WHERE ba.bookId IN (\(placeholders))
                        ORDER BY ba.bookId, a.name
                    """
                    let rows = try db.fetch(query: query, parameters: chunk) { row in
                        (bookId: row.int(at: 0), name: row.string(at: 1) ?? "")
                    }
                    for row in rows {
                        if result[row.bookId] == nil {
                            result[row.bookId] = row.name
                        }
                    }
                }
            }
        } catch {
            OtzariaFileLogger.shared.log("[OtzariaLineSourcesService] batch authorNames error: \(error.localizedDescription)")
        }
        return result
    }

    /// Selected commentary spans use the existing content decoder in bounded
    /// batches. Loading a single commentary does not load its whole chapter.
    func fetchStudyText(bookID: Int, lineIndices: [Int]) throws -> [(lineIndex: Int, content: String, heRef: String?, credit: LibraryTextCredit?)] {
        try Task.checkCancellation()
        let indexes = Array(Set(lineIndices)).sorted()
        guard !indexes.isEmpty else { return [] }
        return try withDatabase { db in
            let capabilities = try OtzariaStudyTextCapabilitiesCache.shared.value(for: db)
            let projection = OtzariaLineContentCompatibility.projection(capabilities: capabilities,
                lineAlias: "l", contentAlias: "lc")
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)
            var result: [(lineIndex: Int, content: String, heRef: String?, credit: LibraryTextCredit?)] = []
            for start in stride(from: 0, to: indexes.count, by: 400) {
                try Task.checkCancellation()
                let chunk = Array(indexes[start..<min(start + 400, indexes.count)])
                let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
                var parameters: [Any] = [bookID]
                parameters.append(contentsOf: chunk)
                result += try db.fetch(query: """
                    SELECT l.lineIndex, l.heRef, \(projection.expression), (SELECT title FROM book WHERE id = l.bookId)
                    FROM line l \(projection.join)
                    WHERE l.bookId = ? AND l.lineIndex IN (\(placeholders))
                    ORDER BY l.lineIndex
                    """, parameters: parameters) { row in
                        try Task.checkCancellation()
                        let raw = try decoder.decode(row: row, at: 2)
                        let line = MishnahEditionPolicy.otzariaLine(title: row.string(at: 3) ?? "", heRef: row.string(at: 1), original: raw)
                        return (row.int(at: 0), line?.text ?? raw, row.string(at: 1), line?.credit)
                    }
            }
            try Task.checkCancellation()
            return result
        }
    }

    func fetchLineContent(lineId: Int) throws -> String {
        try Task.checkCancellation()
        return try withDatabase { db in
            try Task.checkCancellation()
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let content = OtzariaLineContentCompatibility.projection(
                capabilities: capabilities,
                lineAlias: "l",
                contentAlias: "lc"
            )
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)
            let query = """
                SELECT l.id, l.lineIndex, \(content.expression), l.heRef, (SELECT title FROM book WHERE id = l.bookId)
                FROM line l
                \(content.join)
                WHERE l.id = ?
                LIMIT 1
            """
            let rows = try db.fetch(query: query, parameters: [lineId]) { row in
                try Task.checkCancellation()
                let raw = try decoder.decode(row: row, at: 2)
                return MishnahEditionPolicy.otzariaLine(title: row.string(at: 4) ?? "", heRef: row.string(at: 3), original: raw)?.text ?? raw
            }
            return rows.first ?? ""
        }
    }

    func fetchLineContent(bookId: Int, lineIndex: Int) throws -> (content: String, heRef: String?, credit: LibraryTextCredit?)? {
        try Task.checkCancellation()
        let interval = OtzariaPerformanceTelemetry.shared.begin("LineSources.fetchLineContent")
        defer { interval.end(extra: "bookId=\(bookId) lineIndex=\(lineIndex)") }
        return try withDatabase { db in
            try Task.checkCancellation()
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let content = OtzariaLineContentCompatibility.projection(
                capabilities: capabilities,
                lineAlias: "l",
                contentAlias: "lc"
            )
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)
            let query = """
                SELECT l.id, l.lineIndex, \(content.expression), l.heRef, (SELECT title FROM book WHERE id = l.bookId)
                FROM line l
                \(content.join)
                WHERE l.bookId = ? AND l.lineIndex = ?
                LIMIT 1
            """
            let rows = try db.fetch(query: query, parameters: [bookId, lineIndex]) { row in
                try Task.checkCancellation()
                let decoded = try decoder.decode(row: row, at: 2)
                let heRef = row.string(at: 3)
                let line = MishnahEditionPolicy.otzariaLine(title: row.string(at: 4) ?? "", heRef: heRef, original: decoded)
                return (line?.text ?? decoded, heRef, line?.credit)
            }
            return rows.first
        }
    }

    func fetchSnippets(for sources: [TorahLinkedSource]) throws -> [TorahLinkedSource.ID: String] {
        try Task.checkCancellation()
        guard !sources.isEmpty else { return [:] }
        let interval = OtzariaPerformanceTelemetry.shared.begin("Bridge.fetchSnippets")
        defer { interval.end(extra: "sources=\(sources.count)") }

        var lineLookup: [String: [(id: TorahLinkedSource.ID, bookId: Int, lineIndex: Int)]] = [:]
        for source in sources {
            let ref = source.sourceRef
            guard ref.hasPrefix("otzaria:v1:") else { continue }
            let parts = ref.split(separator: ":")
            guard parts.count >= 4,
                  let bookId = Int(parts[2]),
                  let lineIndex = Int(parts[3]) else { continue }
            let key = "\(bookId):\(lineIndex)"
            lineLookup[key, default: []].append((id: source.id, bookId: bookId, lineIndex: lineIndex))
        }
        guard !lineLookup.isEmpty else { return [:] }

        var results: [TorahLinkedSource.ID: String] = [:]
        var linesByBookId: [Int: Set<Int>] = [:]
        for items in lineLookup.values {
            for item in items {
                linesByBookId[item.bookId, default: []].insert(item.lineIndex)
            }
        }

        try withDatabase { db in
            try Task.checkCancellation()
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let content = OtzariaLineContentCompatibility.projection(
                capabilities: capabilities,
                lineAlias: "l",
                contentAlias: "lc"
            )
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)

            for (bookId, lineIndices) in linesByBookId {
                let sortedIndices = Array(lineIndices).sorted()
                for start in stride(from: 0, to: sortedIndices.count, by: 400) {
                    try Task.checkCancellation()
                    let chunk = Array(sortedIndices[start..<min(start + 400, sortedIndices.count)])
                    let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
                    var params: [Any] = [bookId]
                    params.append(contentsOf: chunk)

                    let query = """
                        SELECT l.bookId, l.lineIndex, \(content.expression), l.heRef, (SELECT title FROM book WHERE id = l.bookId)
                        FROM line l
                        \(content.join)
                        WHERE l.bookId = ? AND l.lineIndex IN (\(placeholders))
                    """
                    let rows = try db.fetch(query: query, parameters: params) { row in
                        try Task.checkCancellation()
                        let bId = row.int(at: 0)
                        let lIdx = row.int(at: 1)
                        let decoded = try decoder.decode(row: row, at: 2)
                        let line = MishnahEditionPolicy.otzariaLine(title: row.string(at: 4) ?? "", heRef: row.string(at: 3), original: decoded)
                        return (bookId: bId, lineIndex: lIdx, content: line?.text ?? decoded)
                    }

                    for row in rows {
                        let key = "\(row.bookId):\(row.lineIndex)"
                        let plain = row.content.otsariaPlainText
                        if let items = lineLookup[key] {
                            for item in items {
                                results[item.id] = plain
                            }
                        }
                    }
                }
            }
        }

        try Task.checkCancellation()
        return results
    }

    nonisolated(unsafe) private static var cachedCategoryMap: [Int: CategoryData]?
    private static let categoryCacheLock = NSLock()

    static func clearCategoryCache() {
        categoryCacheLock.lock()
        cachedCategoryMap = nil
        categoryCacheLock.unlock()
    }

    private func categoryMap(in db: SQLiteDatabase) throws -> [Int: CategoryData] {
        Self.categoryCacheLock.lock()
        if let cached = Self.cachedCategoryMap {
            Self.categoryCacheLock.unlock()
            return cached
        }
        Self.categoryCacheLock.unlock()

        let categories = try db.fetch(query: """
            SELECT id, parentId, title, level, orderIndex
            FROM category
        """) { row in
            CategoryData(
                id: row.int(at: 0),
                name: row.string(at: 2) ?? "Untitled",
                level: row.int(at: 3),
                order: row.int(at: 4),
                parentId: row.isNull(at: 1) ? nil : row.int(at: 1)
            )
        }

        var result: [Int: CategoryData] = [:]
        for category in categories { result[category.id] = category }

        Self.categoryCacheLock.lock()
        Self.cachedCategoryMap = result
        Self.categoryCacheLock.unlock()
        return result
    }

    private static func sqlList(_ values: [String]) -> String {
        values.map { "'\($0.replacingOccurrences(of: "'", with: "''"))'" }
            .joined(separator: ", ")
    }
}

public enum OtzariaLineSourcesService {
    public static func clearCategoryCache() {
        OtzariaMaayanotBridge.clearCategoryCache()
    }
}
#endif
