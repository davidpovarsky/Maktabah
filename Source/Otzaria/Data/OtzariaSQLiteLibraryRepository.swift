import Foundation
import SQLite3

final class OtzariaSQLiteLibraryRepository: OtzariaLibraryRepository {
    private let database: OtzariaSQLiteConnection

    init(database: OtzariaSQLiteConnection) {
        self.database = database
    }

    func loadLibrary() async throws -> (nodes: [OtzariaLibraryNode], books: [OtzariaBook]) {
        try await database.read { db in
            let categories = try Self.fetchCategories(db)
            let books = try Self.fetchBooks(db)
            let nodes = Self.buildTree(categories: categories, books: books)
            return (nodes, books)
        }
    }

    private static func fetchCategories(_ db: OpaquePointer) throws -> [OtzariaLibraryCategory] {
        let statement = try OtzariaSQLiteStatement(database: db, sql: """
            SELECT id, parentId, title, level, orderIndex
            FROM category
            ORDER BY level, orderIndex, title
        """)

        var categories: [OtzariaLibraryCategory] = []
        while try statement.step() {
            let parentId: Int? = statement.columnType(1) == SQLITE_NULL ? nil : statement.columnInt(1)
            categories.append(
                OtzariaLibraryCategory(
                    id: statement.columnInt(0),
                    parentId: parentId,
                    title: statement.columnString(2) ?? "ללא שם",
                    level: statement.columnInt(3),
                    orderIndex: statement.columnInt(4)
                )
            )
        }
        return categories
    }

    // Imported catalogs can carry link hints on the book, in a summary table, or both.
    private static func linkPredicate(_ schema: OtzariaDatabaseCapabilities) -> String {
        let flags = ["hasTargumConnection", "hasReferenceConnection", "hasSourceConnection",
                     "hasCommentaryConnection", "hasOtherConnection"]
        var conditions = flags.filter { schema.hasColumn($0, in: OtzariaSchema.Table.book) }
            .map { "b.\($0) = 1" }
        let summary = OtzariaSchema.Table.bookHasLinks
        let directions = ["hasSourceLinks", "hasTargetLinks"].filter { schema.hasColumn($0, in: summary) }
        if schema.hasColumn("bookId", in: summary), !directions.isEmpty {
            let linked = directions.map { "\($0) = 1" }.joined(separator: " OR ")
            conditions.append("b.id IN (SELECT bookId FROM \(summary) WHERE \(linked))")
        }
        return conditions.isEmpty ? "0" : conditions.joined(separator: " OR ")
    }

    private static func fetchBooks(_ db: OpaquePointer) throws -> [OtzariaBook] {
        let schema = try OtzariaBookSchemaCompatibility.projection(in: db)
        let links = linkPredicate(try OtzariaDatabaseCapabilities(database: db))
        let statement = try OtzariaSQLiteStatement(database: db, sql: """
            SELECT b.id, b.title, b.categoryId, b.orderIndex, b.totalLines, b.heShortDesc,
                   \(schema.filePath), \(schema.fileType), \(schema.isBaseBook), \(schema.hasTeamim), \(schema.hasNekudot),
                   CASE WHEN \(links) THEN 1 ELSE 0 END AS hasLinks
            FROM book b
            WHERE \(schema.eligiblePredicate)
            ORDER BY b.orderIndex, b.title
        """)

        var books: [OtzariaBook] = []
        while try statement.step() {
            books.append(
                OtzariaBook(
                    id: statement.columnInt(0),
                    title: statement.columnString(1) ?? "ללא שם",
                    categoryId: statement.columnInt(2),
                    orderIndex: statement.columnInt(3),
                    totalLines: statement.columnInt(4),
                    shortDescription: statement.columnString(5),
                    filePath: statement.columnString(6),
                    fileType: statement.columnString(7),
                    isBaseBook: statement.columnBool(8),
                    hasTeamim: statement.columnBool(9),
                    hasNekudot: statement.columnBool(10),
                    hasLinks: statement.columnBool(11)
                )
            )
        }
        return books
    }

    private static func buildTree(categories: [OtzariaLibraryCategory], books: [OtzariaBook]) -> [OtzariaLibraryNode] {
        let categoriesByParent = Dictionary(grouping: categories, by: \.parentId)
        let booksByCategory = Dictionary(grouping: books, by: \.categoryId)

        func categorySort(_ lhs: OtzariaLibraryCategory, _ rhs: OtzariaLibraryCategory) -> Bool {
            if lhs.orderIndex != rhs.orderIndex { return lhs.orderIndex < rhs.orderIndex }
            return lhs.title.localizedCompare(rhs.title) == .orderedAscending
        }

        func bookSort(_ lhs: OtzariaBook, _ rhs: OtzariaBook) -> Bool {
            if lhs.orderIndex != rhs.orderIndex { return lhs.orderIndex < rhs.orderIndex }
            return lhs.title.localizedCompare(rhs.title) == .orderedAscending
        }

        func nodes(parentId: Int?) -> [OtzariaLibraryNode] {
            let categoryNodes = (categoriesByParent[parentId] ?? [])
                .sorted(by: categorySort)
                .map { category in
                    let children = nodes(parentId: category.id)
                    return OtzariaLibraryNode(
                        id: "category-\(category.id)",
                        title: category.title,
                        subtitle: nil,
                        icon: .folder,
                        book: nil,
                        children: children.isEmpty ? nil : children
                    )
                }

            let bookNodes: [OtzariaLibraryNode]
            if let parentId {
                bookNodes = (booksByCategory[parentId] ?? [])
                    .sorted(by: bookSort)
                    .map { book in
                        OtzariaLibraryNode(
                            id: "book-\(book.id)",
                            title: book.title,
                            subtitle: book.subtitle,
                            icon: book.hasLinks ? .bookLinked : .book,
                            book: book,
                            children: nil
                        )
                    }
            } else {
                bookNodes = []
            }

            return categoryNodes + bookNodes
        }

        return nodes(parentId: nil)
    }
}
