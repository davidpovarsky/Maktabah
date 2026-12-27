import Foundation

package struct PDFImportStaging: Sendable {
    package struct Metadata: Sendable {
        let title: String?
        let author: String?
        let pageCount: Int
        let locked: Bool

        package init(title: String? = nil, author: String? = nil, pageCount: Int, locked: Bool) {
            self.title = title
            self.author = author
            self.pageCount = pageCount
            self.locked = locked
        }
    }

    package let directory: URL
    package let book: PDFBook

    /// Hash the bytes we actually commit, including when another app changes the picked file.
    package static func prepare(from source: URL, under root: URL,
                                inspect: @Sendable (URL) throws -> Metadata) async throws -> Self {
        guard source.isFileURL else { throw PDFImportError.unreadable }
        try Task.checkCancellation()
        #if canImport(Darwin)
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        #endif
        let folder = root.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            let file = folder.appendingPathComponent("book.pdf")
            let (id, size) = try copy(from: source, to: file)
            try Task.checkCancellation()
            let metadata = try inspect(file)
            guard metadata.locked || metadata.pageCount > 0 else { throw PDFImportError.damaged }
            let title = clean(metadata.title) ?? source.deletingPathExtension().lastPathComponent
            let book = PDFBook(id: id, title: title, author: clean(metadata.author),
                               pageCount: metadata.locked ? 0 : metadata.pageCount,
                               byteCount: size, needsPassword: metadata.locked)
            return Self(directory: folder, book: book)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    package func discard() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func clean(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text.count <= 512, text.lowercased() != "untitled",
              text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return text
    }

    private static func copy(from source: URL, to destination: URL) throws -> (String, Int64) {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        try Data().write(to: destination)
        let output = try FileHandle(forWritingTo: destination)
        var digest = PDFDigest()
        var size: Int64 = 0
        do {
            func transfer() throws -> Bool {
                try Task.checkCancellation()
                guard let data = try input.read(upToCount: 1024 * 1024), !data.isEmpty else { return false }
                if size == 0, data.prefix(1024).range(of: Data("%PDF-".utf8)) == nil {
                    throw PDFImportError.notPDF
                }
                try output.write(contentsOf: data)
                digest.update(data)
                size += Int64(data.count)
                return true
            }
            #if canImport(ObjectiveC)
            while try autoreleasepool(invoking: transfer) {}
            #else
            while try transfer() {}
            #endif
            try output.close()
        } catch {
            try? output.close()
            throw error
        }
        guard size > 0 else { throw PDFImportError.notPDF }
        return (digest.finalize(), size)
    }

    package static func failure(_ error: Error) -> PDFImportError {
        if let known = error as? PDFImportError { return known }
        var current: NSError? = error as NSError
        while let cause = current {
            if cause.domain == NSPOSIXErrorDomain && cause.code == Int(ENOSPC)
                || cause.domain == NSCocoaErrorDomain && cause.code == CocoaError.fileWriteOutOfSpace.rawValue {
                return .noSpace
            }
            current = cause.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return .unreadable
    }
}
