import Foundation

/// Finds the book of a note that was written with another version of the library.
///
/// A note keeps the number of its book, and between versions of the library most numbers change. The title
/// tells which book it is, so a note from another device is not listed under a book that it isn't about.
final class AnnotationBookResolver {
    struct Library: Sendable {
        var title: @Sendable (Int) -> String?
        var books: @Sendable (String) -> [Int]
        var line: @Sendable (Int, Int) -> String?
        var lines: @Sendable (Int) -> [(index: Int, text: String)]
    }

    private let library: Library
    /// Notes come many at a time for the same book.
    private var lastBook: (id: Int, lines: [(index: Int, text: String)])?

    init(library: Library) {
        self.library = library
    }

    func title(of annotation: Annotation) -> String? {
        guard Self.isInLibraryFile(annotation), let title = library.title(annotation.bkId), !title.isEmpty else { return nil }
        return title
    }

    /// Without the title, another device would put the note by the number, maybe in another book.
    func canBeSent(_ annotation: Annotation) -> Bool {
        !Self.isInLibraryFile(annotation) || title(of: annotation) != nil
    }

    /// The same note in the place it has in this library, or nil when the place is not certain.
    func resolve(_ annotation: Annotation, bookTitle: String?) -> Annotation? {
        guard let bookTitle, !bookTitle.isEmpty, Self.isInLibraryFile(annotation) else { return annotation }

        // Only the ranges of these notes are counted inside one line. For the others the first line of a
        // section can be compared, but looking for the words in other lines would find a wrong place.
        let isOfOneLine = annotation.ckRecordId?.hasPrefix("study.segment.v1.") == true
        let isSameBook = library.title(annotation.bkId) == bookTitle
        let books = isSameBook ? [annotation.bkId] : library.books(bookTitle)

        // iOS segment IDs are local registry entries. Only the locator carries the original line.
        var originalLine = annotation.contentId
        if isOfOneLine, originalLine < 0, let locator = annotation.backendLocator,
           Annotation.extractOtzariaBookId(from: locator.workKey) == annotation.bkId,
           case .legacyLine(let line) = locator.position, line >= 0 {
            originalLine = line
        }
        let sameLine = books.filter { matches(annotation, library.line($0, originalLine)) }
        if sameLine.count == 1 { return annotation.moved(to: sameLine[0], line: originalLine) }
        if isOfOneLine, sameLine.isEmpty {
            let places = books.flatMap { book in
                lines(of: book).filter { matches(annotation, $0.text) }.map { (book: book, line: $0.index) }
            }
            if places.count == 1 { return annotation.moved(to: places[0].book, line: places[0].line) }
        }
        // Only section notes lack line-local coordinates that can disprove the old place.
        return isSameBook && !isOfOneLine ? annotation : nil
    }

    private static func isInLibraryFile(_ annotation: Annotation) -> Bool {
        annotation.backendLocator.map { $0.backend == .otzaria } ?? (annotation.bkId >= 0)
    }

    private func lines(of book: Int) -> [(index: Int, text: String)] {
        if let lastBook, lastBook.id == book { return lastBook.lines }
        let lines = library.lines(book)
        lastBook = (book, lines)
        return lines
    }

    private func matches(_ annotation: Annotation, _ text: String?) -> Bool {
        guard let text, annotation.rangeDiacritics.length > 0, annotation.rangeDiacritics.location >= 0 else { return false }
        let line = text as NSString
        guard annotation.rangeDiacritics.length <= line.length - annotation.rangeDiacritics.location else { return false }
        return line.substring(with: annotation.rangeDiacritics) == annotation.context
    }
}

private extension Annotation {
    func moved(to book: Int, line: Int) -> Annotation {
        guard book != bkId || line != contentId else { return self }
        return Annotation(id: id, bkId: book, contentId: line, range: range, rangeDiacritics: rangeDiacritics,
                          colorHex: colorHex, type: type, note: note, createdAt: createdAt, context: context,
                          page: line, part: part, pageArb: String(line).convertToArabicDigits(), partArb: partArb,
                          tags: tags, ckRecordId: ckRecordId, lastModified: lastModified,
                          backendLocator: backendLocator.map { _ in
                              TextLocator(backend: .otzaria, workKey: "book:\(book)", position: .legacyLine(line))
                          })
    }
}
