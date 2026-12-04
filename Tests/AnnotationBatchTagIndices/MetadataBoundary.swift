import Foundation
import Combine

// Explicit test-only boundary. The original builder owns its real queue,
// subscriptions, full tree code and diffs. No repository/store I/O exists here.
final class AnnotationStore: @unchecked Sendable {
    static let shared = AnnotationStore()
    let events = PassthroughSubject<AnnotationEvent, Never>()
    private let lock = NSLock()
    private var values: [Annotation] = []

    func fixture(_ values: [Annotation]) {
        lock.lock()
        self.values = values
        lock.unlock()
    }

    func loadAnnotations() -> [Annotation] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

final class LibraryDataManager: @unchecked Sendable {
    static let shared = LibraryDataManager()
    private let values: [Int: BooksData] = [
        71: BooksData(id: 71, book: "בראשית مصدر😀", archive: 0, muallif: 0, bithoqoh: "", info: ""),
        72: BooksData(id: 72, book: "שמות מקור", archive: 0, muallif: 0, bithoqoh: "", info: "")
    ]

    func getBook(_ ids: [Int]) -> [BooksData] {
        ids.compactMap { values[$0] }
    }
}
