import Foundation
import PDFTextModel
import Testing
@testable import TorahPDFKit

struct PDFLibraryStoreTests {
    private final class Fixture {
        let directory: URL
        let library: URL
        let store: PDFLibraryStore

        init() throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            library = directory.appendingPathComponent("Library")
            store = try PDFLibraryStore(rootURL: library)
        }

        deinit { try? FileManager.default.removeItem(at: directory) }

        func source(_ name: String = "Book.pdf", title: String = "A Title", padding: Int = 0) throws -> URL {
            let url = directory.appendingPathComponent(name)
            var text = "%PDF-1.4\n"
            var xref = "xref\n0 5\n0000000000 65535 f \n"
            let objects = [
                "<< /Type /Catalog /Pages 2 0 R >>",
                "<< /Type /Pages /Count 1 /Kids [3 0 R] >>",
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << >> >>",
                "<< /Title (\(title)) /Author (Writer) >>"
            ]
            for (index, object) in objects.enumerated() {
                xref += String(format: "%010d 00000 n \n", text.utf8.count)
                text += "\(index + 1) 0 obj\n\(object)\nendobj\n"
            }
            text += String(repeating: " ", count: padding)
            text += xref + "trailer\n<< /Size 5 /Root 1 0 R /Info 4 0 R >>\nstartxref\n\(text.utf8.count)\n%%EOF\n"
            try Data(text.utf8).write(to: url)
            return url
        }
    }

    private var annotation: PDFUserAnnotation {
        let anchor = PDFTextAnchor(segments: [.init(pageIndex: 0, start: 2, length: 1, quote: "א",
                                                    pageTextSHA256: "page", rects: [.zero])])
        return .init(anchor: anchor, colorHex: "AABBCC", note: "abc")
    }

    @Test func largeImportIsByteExactAndContentAddressed() async throws {
        let f = try Fixture()
        let source = try f.source(padding: 2_100_000)
        let bytes = try Data(contentsOf: source)
        let book = try await f.store.importBook(from: source)
        #expect(book.id == PDFDigest.hex(bytes))
        #expect(book.title == "A Title")
        #expect(book.author == "Writer")
        #expect(book.byteCount == bytes.count)
        #expect(book.pageCount == 1)
        #expect(!book.needsPassword)
        let copy = try await f.store.fileURL(for: book.id)
        #expect(copy.lastPathComponent == "book.pdf")
        #expect(copy.deletingLastPathComponent().lastPathComponent == book.id)
        try await f.store.save(annotation, for: book.id)
        #expect(try Data(contentsOf: source) == bytes)
        #expect(try Data(contentsOf: copy) == bytes)
        try await f.store.delete(book.id)
        #expect(!FileManager.default.fileExists(atPath: copy.deletingLastPathComponent().path))
        #expect(try Data(contentsOf: source) == bytes)
    }

    @Test func deduplicationPreservesRenameAndStateAcrossReopen() async throws {
        let f = try Fixture()
        let url = try f.source("Original.pdf", title: "   ")
        let book = try await f.store.importBook(from: url)
        #expect(book.title == "Original")
        let place = PDFReadingPlace(pageIndex: 0, pointX: 1, pointY: 40, scale: 1.5)
        var mark = annotation
        try await f.store.rename(book.id, to: "New")
        try await f.store.save(mark, for: book.id)
        try await f.store.setPlace(place, for: book.id)
        mark.note = "updated"
        try await f.store.save(mark, for: book.id)
        let reopened = try PDFLibraryStore(rootURL: f.library)
        let duplicate = try await reopened.importBook(from: f.source("Another.pdf", title: "   "))
        #expect(book.id == duplicate.id)
        #expect(book.addedAt == duplicate.addedAt)
        #expect(duplicate.title == "New")
        #expect(try await reopened.books() == [duplicate])
        #expect(await reopened.place(for: book.id) == place)
        #expect(try await reopened.annotations(for: book.id) == [mark])
        try await reopened.deleteAnnotation(mark.id, for: book.id)
        #expect(try await reopened.annotations(for: book.id).isEmpty)
        #expect(await reopened.place(for: book.id) == place)
    }

    @Test func newestOpenWinsAndBothListenersSeeCommittedChanges() async throws {
        let f = try Fixture()
        var first = f.store.changes().makeAsyncIterator()
        var second = f.store.changes().makeAsyncIterator()
        let a = try await f.store.importBook(from: f.source())
        let b = try await f.store.importBook(from: f.source("Next.pdf", title: "Next"))
        #expect(try await f.store.books().map(\.id) == [b.id, a.id])
        try await f.store.recordOpened(a.id)
        #expect(try await f.store.books().map(\.id) == [a.id, b.id])
        try await f.store.save(annotation, for: a.id)
        for _ in 0..<3 {
            guard case .books = await first.next(), case .books = await second.next() else {
                Issue.record("Expected a book change on both streams")
                return
            }
        }
        guard case .annotations(let id1) = await first.next(),
              case .annotations(let id2) = await second.next() else {
            Issue.record("Missing annotation event")
            return
        }
        #expect(id1 == a.id && id2 == a.id)
    }

    @Test func damagedStateIsKeptBeforeWritingFreshState() async throws {
        let f = try Fixture()
        let book = try await f.store.importBook(from: f.source())
        let directory = f.library.appendingPathComponent(book.id)
        let state = directory.appendingPathComponent("state.json")
        let bad = Data("broken".utf8)
        try bad.write(to: state)
        #expect(await f.store.place(for: book.id) == nil)
        let mark = annotation
        try await f.store.save(mark, for: book.id)
        #expect(try await f.store.annotations(for: book.id) == [mark])
        let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let backup = try #require(contents.first { $0.lastPathComponent.hasPrefix("state.corrupt-") })
        #expect(try Data(contentsOf: backup) == bad)
    }

    @Test func failedStateWritePreservesLastCommit() async throws {
        let f = try Fixture()
        let book = try await f.store.importBook(from: f.source())
        let place = PDFReadingPlace(pageIndex: 0, scale: 2)
        try await f.store.setPlace(place, for: book.id)
        await #expect(throws: EncodingError.self) {
            try await f.store.setPlace(.init(pageIndex: 0, scale: .nan), for: book.id)
        }
        #expect(await f.store.place(for: book.id) == place)
    }

    @Test func rejectsBadInputsAndIgnoresInterruptedImports() async throws {
        let f = try Fixture()
        let url = f.directory.appendingPathComponent("bad.pdf")
        await #expect(throws: PDFImportError.unreadable) { try await f.store.importBook(from: url) }
        try Data("not a document".utf8).write(to: url)
        await #expect(throws: PDFImportError.notPDF) { try await f.store.importBook(from: url) }
        try Data("%PDF-1.4\n".utf8).write(to: url)
        await #expect(throws: PDFImportError.damaged) { try await f.store.importBook(from: url) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: f.library.path).isEmpty)
        let book = try await f.store.importBook(from: f.source())
        let interrupted = f.library.appendingPathComponent(".import-interrupted")
        try FileManager.default.moveItem(at: f.library.appendingPathComponent(book.id), to: interrupted)
        #expect(try await f.store.books().isEmpty)
        await #expect(throws: CocoaError.self) { try await f.store.delete("../Library/.import-interrupted") }
        #expect(FileManager.default.fileExists(atPath: interrupted.path))
        let full = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: 1, userInfo: [NSUnderlyingErrorKey: full])
        #expect(PDFImportStaging.failure(wrapped) == .noSpace)
    }

    @Test func concurrentImportsPublishOnlyOneDirectory() async throws {
        let f = try Fixture()
        let url = try f.source()
        let store = f.store
        async let first = store.importBook(from: url)
        async let second = store.importBook(from: url)
        let pair = try await (first, second)
        #expect(pair.0 == pair.1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: f.library.path) == [pair.0.id])
    }

    @Test func cancellationBeforePublicationCleansStaging() async throws {
        let f = try Fixture()
        let source = try f.source()
        let root = f.library
        let work = Task {
            let staged = try await PDFImportStaging.prepare(from: source, under: root) { _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return .init(pageCount: 1, locked: false)
            }
            defer { staged.discard() }
            return try PDFLibraryFiles(root: root).publish(staged)
        }
        await #expect(throws: CancellationError.self) { try await work.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: f.library.path).isEmpty)
    }
}
