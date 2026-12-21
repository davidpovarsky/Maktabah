import Foundation
import SQLite3

final class OtzariaSQLiteBookTextRepository: OtzariaBookTextRepository {
    private let database: OtzariaSQLiteConnection

    init(database: OtzariaSQLiteConnection) {
        self.database = database
    }

    // Shared by the leased SDK reader and the app's active database bridge.
    // Require the source book index. An indistinguishable second label or
    // another row at the same logical address cannot authorize a read.
    static let exactHebrewReferenceSQL = """
        SELECT CASE WHEN typeof(l.lineIndex) = 'integer' AND NOT EXISTS (
            SELECT 1 FROM line AS other INDEXED BY idx_line_book_index
            WHERE other.bookId = l.bookId AND other.lineIndex = l.lineIndex AND other.id <> l.id
        ) THEN l.lineIndex ELSE -1 END
        FROM line AS l INDEXED BY idx_line_book_index
        WHERE l.bookId = ? AND l.heRef = ? COLLATE BINARY
        LIMIT 2
        """

    func exactHebrewLine(bookId: Int, reference: String) async throws -> Int? {
        try await database.read { db in
            let statement = try OtzariaSQLiteStatement(database: db, sql: Self.exactHebrewReferenceSQL)
            try statement.bind(bookId, at: 1)
            try statement.bind(reference, at: 2)
            guard try statement.step(), statement.columnType(0) == SQLITE_INTEGER else { return nil }
            let index = statement.columnInt(0)
            guard index >= 0, try !statement.step() else { return nil }
            return index
        }
    }

    func lines(bookId: Int, startingAtLineIndex: Int, limit: Int) async throws -> [OtzariaBookLine] {
        try await database.read { db in
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let content = OtzariaLineContentCompatibility.projection(capabilities: capabilities)
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)
            let statement = try OtzariaSQLiteStatement(database: db, sql: """
                SELECT l.id, l.bookId, l.lineIndex, \(content.expression), l.heRef
                FROM line l
                \(content.join)
                WHERE l.bookId = ? AND l.lineIndex >= ?
                ORDER BY l.lineIndex
                LIMIT ?
            """)
            try statement.bind(bookId, at: 1)
            try statement.bind(startingAtLineIndex, at: 2)
            try statement.bind(limit, at: 3)

            var lines: [OtzariaBookLine] = []
            while try statement.step() {
                lines.append(
                    OtzariaBookLine(
                        id: statement.columnInt(0),
                        bookId: statement.columnInt(1),
                        lineIndex: statement.columnInt(2),
                        content: try decoder.decode(statement: statement, at: 3),
                        heRef: statement.columnString(4)
                    )
                )
            }
            return lines
        }
    }

    func tableOfContents(bookId: Int) async throws -> [OtzariaTOCEntry] {
        try await database.read { db in
            let schema = try OtzariaTOCSchemaCompatibility.projection(in: db)
            let statement = try OtzariaSQLiteStatement(database: db, sql: """
                SELECT te.id,
                       te.bookId,
                       te.parentId,
                       tt.text,
                       te.level,
                       te.lineId,
                       \(schema.resolvedLineIndex) AS resolvedLineIndex,
                       te.hasChildren
                FROM tocEntry te
                JOIN tocText tt ON tt.id = te.textId
                LEFT JOIN line ln ON ln.id = te.lineId
                WHERE te.bookId = ?
                ORDER BY COALESCE(resolvedLineIndex, 0), te.level, te.id
            """)
            try statement.bind(bookId, at: 1)

            var entries: [OtzariaTOCEntry] = []
            while try statement.step() {
                let parentId: Int? = statement.columnType(2) == SQLITE_NULL ? nil : statement.columnInt(2)
                let lineId: Int? = statement.columnType(5) == SQLITE_NULL ? nil : statement.columnInt(5)
                let lineIndex: Int? = statement.columnType(6) == SQLITE_NULL ? nil : statement.columnInt(6)
                entries.append(
                    OtzariaTOCEntry(
                        id: statement.columnInt(0),
                        bookId: statement.columnInt(1),
                        parentId: parentId,
                        title: statement.columnString(3)?.otsariaPlainText ?? "",
                        level: statement.columnInt(4),
                        lineId: lineId,
                        lineIndex: lineIndex,
                        hasChildren: statement.columnBool(7)
                    )
                )
            }
            return entries
        }
    }
}
