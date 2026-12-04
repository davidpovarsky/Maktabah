// Explicit read-only metadata boundary for the extracted original producer members.
// Full original BooksData, StringInterner, normalization and digit conversion are compiled.
import Foundation

final class LibraryDataManager: Sendable {
    static let shared = LibraryDataManager()
    private let books: [Int: BooksData] = [
        41: BooksData(id: 41, title: "Shared title"),
        42: BooksData(id: 42, title: "Shared title"),
        43: BooksData(id: 43, title: "Other title"),
        44: BooksData(id: 44, title: "أَلِف"),
    ]
    private init() {}
    func getBook(_ ids: [Int]) -> [BooksData] {
        ids.compactMap { books[$0] }
    }
}
