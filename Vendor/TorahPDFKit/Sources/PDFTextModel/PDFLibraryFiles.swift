import Foundation

/// Reads and commits run serially on the library actor. Only staging touches an unpublished directory.
package struct PDFLibraryFiles: Sendable {
    private struct State: Codable {
        var place: PDFReadingPlace?
        var annotations: [PDFUserAnnotation] = []
    }

    package let root: URL

    package init(root: URL) throws {
        guard root.isFileURL else { throw CocoaError(.fileWriteUnsupportedScheme) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        self.root = root
    }

    private func path(_ id: String) throws -> URL {
        guard id.utf8.count == 64, id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { throw CocoaError(.fileReadInvalidFileName) }
        return root.appendingPathComponent(id, isDirectory: true)
    }

    private func folder(_ id: String) throws -> URL {
        let url = try path(id)
        let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
        return url
    }

    package func fileURL(_ id: String) throws -> URL {
        let url = try folder(id).appendingPathComponent("book.pdf")
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
        return url
    }

    package func books() throws -> [PDFBook] {
        let folders = try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )
        return folders.compactMap { try? book($0.lastPathComponent) }.sorted {
            let lhs = $0.lastOpenedAt ?? $0.addedAt
            let rhs = $1.lastOpenedAt ?? $1.addedAt
            return lhs != rhs ? lhs > rhs : $0.id < $1.id
        }
    }

    private func book(_ id: String) throws -> PDFBook {
        let url = try folder(id).appendingPathComponent("book.json")
        let value = try JSONDecoder().decode(PDFBook.self, from: Data(contentsOf: url))
        guard value.id == id else { throw CocoaError(.fileReadCorruptFile) }
        return value
    }

    package func publish(_ staged: PDFImportStaging) throws -> (book: PDFBook, added: Bool) {
        let destination = try path(staged.book.id)
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try fileURL(staged.book.id)
            return (try book(staged.book.id), false)
        }
        try write(staged.book, at: staged.directory.appendingPathComponent("book.json"))
        try write(State(), at: staged.directory.appendingPathComponent("state.json"))
        try Task.checkCancellation()
        try FileManager.default.moveItem(at: staged.directory, to: destination)
        return (staged.book, true)
    }

    package func delete(_ id: String) throws {
        let directory = try folder(id)
        _ = try book(id)
        let removed = root.appendingPathComponent(".deleting-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.moveItem(at: directory, to: removed)
        try FileManager.default.removeItem(at: removed)
    }

    package func updateBook(_ id: String, _ change: (inout PDFBook) -> Void) throws {
        var value = try book(id)
        change(&value)
        try write(value, at: folder(id).appendingPathComponent("book.json"))
    }

    package func place(_ id: String) throws -> PDFReadingPlace? {
        try state(id).place
    }

    package func setPlace(_ place: PDFReadingPlace, for id: String) throws {
        try updateState(id) { $0.place = place }
    }

    package func annotations(_ id: String) throws -> [PDFUserAnnotation] {
        try state(id).annotations
    }

    package func save(_ annotation: PDFUserAnnotation, for id: String) throws {
        try updateState(id) { state in
            if let index = state.annotations.firstIndex(where: { $0.id == annotation.id }) {
                state.annotations[index] = annotation
            } else {
                state.annotations.append(annotation)
            }
        }
    }

    package func deleteAnnotation(_ annotationID: UUID, for id: String) throws {
        try updateState(id) { $0.annotations.removeAll { $0.id == annotationID } }
    }

    private func state(_ id: String) throws -> State {
        let directory = try folder(id)
        let url = directory.appendingPathComponent("state.json")
        do {
            return try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
        } catch is DecodingError {
            // Never replace bad bytes, even when recovery itself fails. Propagate transient I/O errors.
            let backup = directory.appendingPathComponent("state.corrupt-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: url, to: backup)
            return State()
        } catch CocoaError.fileReadNoSuchFile {
            return State()
        }
    }

    private func updateState(_ id: String, _ change: (inout State) -> Void) throws {
        var value = try state(id)
        change(&value)
        try write(value, at: folder(id).appendingPathComponent("state.json"))
    }

    private func write(_ value: some Encodable, at url: URL) throws {
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
