import CryptoKit
import Foundation
import ZIPFoundation

actor SefariaOfflineStore: LibraryTextProviding {
    private let paths: SefariaOfflinePaths
    private var archiveByTitle: [String: URL] = [:]
    private var metadataByBook: [String: [SefariaOfflineMetadataDTO]] = [:]
    #if MAKTABAH_EXTENSION
    private var expansionRevisionByTitle: [String: String] = [:]
    #endif

    init(paths: SefariaOfflinePaths = SefariaOfflinePaths()) {
        self.paths = paths
    }

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        do { return try section(at: locator, selected: nil) }
        catch LibraryBackendError.unavailableOffline {
            try Task.checkCancellation()
            guard locator.backend == .sefaria, let local = MishnahEditionPolicy.bundledSection(at: locator) else {
                throw LibraryBackendError.unavailableOffline
            }
            return local
        }
    }

    func section(at locator: TextLocator, selected: LibraryTextVersionSelection?) throws -> LibraryTextSection {
        guard locator.backend == .sefaria, case .canonicalRef(let requestedRef) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        let bookDirectory = try expandedBook(title: locator.workKey)
        let metadata = try findMetadata(for: requestedRef, title: locator.workKey, in: bookDirectory)
        if DefaultEditionPolicy.contains(locator.workKey),
           !metadata.indexTitle.isEmpty, metadata.indexTitle != locator.workKey {
            throw LibraryBackendError.invalidLocator
        }
        let versions = try loadVersions(metadata, title: locator.workKey, from: bookDirectory)
        guard !versions.isEmpty else {
            throw LibraryBackendError.corruptData("no readable version for \(metadata.sectionRef)")
        }
        if let selected, !versions.contains(where: { $0.versionTitle == selected.title && $0.language == selected.language }) {
            throw LibraryBackendError.unavailableOffline
        }
        let page = SefariaSection(
            ref: metadata.ref,
            heRef: metadata.heRef,
            sectionRef: metadata.sectionRef,
            indexTitle: metadata.indexTitle.isEmpty ? locator.workKey : metadata.indexTitle,
            next: metadata.next,
            prev: metadata.prev,
            versions: versions,
            linksBySegment: metadata.links ?? [],
            origin: .offline
        ).asLibrarySection(selected: selected)
        if DefaultEditionPolicy.contains(locator.workKey), !page.segments.contains(where: {
            !$0.primaryText.readerPlainText.isEmpty || $0.translation?.readerPlainText.isEmpty == false
        }) { throw LibraryBackendError.unavailableOffline }
        return page
    }

    func contains(workKey: String) -> Bool {
        (try? bookArchive(title: workKey)) != nil
    }

    func index(for workKey: String) throws -> SefariaOfflineIndexDTO {
        let directory = try expandedBook(title: workKey)
        let url = directory.appendingPathComponent("\(workKey)_index.json")
        do { return try JSONDecoder().decode(SefariaOfflineIndexDTO.self, from: Data(contentsOf: url)) }
        catch { throw LibraryBackendError.corruptData("invalid index metadata for \(workKey): \(error)") }
    }

    func navigationMetadata(for workKey: String) throws -> [SefariaOfflineMetadataDTO] {
        let directory = try expandedBook(title: workKey)
        return try loadAllMetadata(title: workKey, from: directory)
    }

    enum RelationshipAvailability: Sendable {
        case missing
        case available([LibraryRelatedSource])
    }

    func relationshipAvailability(at locator: TextLocator) throws -> RelationshipAvailability {
        guard locator.backend == .sefaria, case .canonicalRef(let requestedRef) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        let directory = try expandedBook(title: locator.workKey)
        let metadata = try findMetadata(for: requestedRef, title: locator.workKey, in: directory)
        guard let links = metadata.links else { return .missing }
        let knownTitles = Set(try loadAllMetadata(title: locator.workKey, from: directory).map(\.indexTitle))
            .union([locator.workKey])
        let sources = SefariaOfflineRelationshipMapper.sources(
            linksBySegment: links,
            requestedRef: requestedRef,
            sectionRef: metadata.sectionRef,
            knownTitles: knownTitles
        )
        return .available(sources)
    }

    func clearTransientState() {
        archiveByTitle.removeAll()
        metadataByBook.removeAll()
    }

    func expandedBook(title: String) throws -> URL {
        let manager = FileManager.default
        #if MAKTABAH_EXTENSION
        let archive = try bookArchive(title: title)
        let attributes = try manager.attributesOfItem(atPath: archive.path)
        let witness = "\(archive.path)|\(attributes[.systemFileNumber] ?? "")|\(attributes[.size] ?? "")|\(attributes[.modificationDate] ?? "")"
        let revision = SHA256.hash(data: Data(witness.utf8)).map { String(format: "%02x", $0) }.joined()
        if expansionRevisionByTitle[title] != revision {
            metadataByBook.removeValue(forKey: title)
            expansionRevisionByTitle[title] = revision
        }
        let target = paths.expandedBooks
            .appendingPathComponent(SefariaOfflinePaths.safeComponent(title), isDirectory: true)
            .appendingPathComponent(revision, isDirectory: true)
        #else
        let target = paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(title), isDirectory: true)
        #endif
        if isValidExpandedBook(target, title: title) { return target }

        #if !MAKTABAH_EXTENSION
        let archive = try bookArchive(title: title)
        #endif
        let staging = paths.staging.appendingPathComponent("book-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: staging) }
        try manager.unzipItem(at: archive, to: staging)
        guard isValidExpandedBook(staging, title: title) else {
            throw LibraryBackendError.corruptData("book archive has no matching index")
        }
        try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        if manager.fileExists(atPath: target.path) {
            _ = try manager.replaceItemAt(target, withItemAt: staging)
        } else {
            try manager.moveItem(at: staging, to: target)
        }
        return target
    }

    private func bookArchive(title: String) throws -> URL {
        if let cached = archiveByTitle[title], FileManager.default.fileExists(atPath: cached.path) { return cached }
        for root in [paths.standaloneWorks, paths.packages] {
            guard let walker = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in walker
                where url.pathExtension.lowercased() == "zip"
                    && (url.deletingPathExtension().lastPathComponent == title
                        || url.lastPathComponent == paths.standaloneArchive(for: title).lastPathComponent) {
                archiveByTitle[title] = url
                return url
            }
        }
        throw LibraryBackendError.unavailableOffline
    }

    private func isValidExpandedBook(_ directory: URL, title: String) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("\(title)_index.json").path)
    }

    private func findMetadata(for requestedRef: String, title: String, in directory: URL) throws -> SefariaOfflineMetadataDTO {
        let all: [SefariaOfflineMetadataDTO]
        if let cached = metadataByBook[title] {
            all = cached
        } else {
            all = try loadAllMetadata(title: title, from: directory)
            metadataByBook[title] = all
        }
        guard let result = SefariaOfflineMetadataResolver.metadata(for: requestedRef, in: all) else {
            throw LibraryBackendError.unavailableOffline
        }
        return result
    }

    private func loadAllMetadata(title: String, from directory: URL) throws -> [SefariaOfflineMetadataDTO] {
        let files = try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        let decoder = JSONDecoder()
        let documents = try files.filter { $0.lastPathComponent.hasSuffix(".metadata.json") }.map { url in
            do { return try decoder.decode(SefariaOfflineMetadataDTO.self, from: Data(contentsOf: url)) }
            catch { throw LibraryBackendError.corruptData("invalid navigation metadata for \(title): \(error)") }
        }
        let flattened = documents.flatMap(\.flattenedSections)
        guard !flattened.isEmpty else { throw LibraryBackendError.corruptData("no navigation metadata for \(title)") }
        return flattened
    }

    private func loadVersions(
        _ metadata: SefariaOfflineMetadataDTO,
        title: String,
        from directory: URL
    ) throws -> [SefariaVersion] {
        let indexURL = directory.appendingPathComponent("\(title)_index.json")
        let index = (try? Data(contentsOf: indexURL)).flatMap {
            try? JSONDecoder().decode(SefariaOfflineIndexDTO.self, from: $0)
        }
        var result: [SefariaVersion] = []
        for pointer in metadata.versions {
            let hash = Self.shortMD5(pointer.versionTitle)
            let fileRef = metadata.containerRef ?? metadata.sectionRef
            let filename = "\(fileRef).\(hash).\(pointer.language).json"
            let url = directory.appendingPathComponent(filename)
            guard let data = try? Data(contentsOf: url),
                  let document = try? JSONDecoder().decode(SefariaJSONValue.self, from: data) else { continue }
            let text = document.value(inSectionsFor: metadata.sectionRef) ?? document
            let metadataVersion = index?.versions.first {
                $0.versionTitle == pointer.versionTitle && $0.language == pointer.language
            }
            result.append(SefariaVersion(versionTitle: pointer.versionTitle, language: pointer.language,
                actualLanguage: metadataVersion?.actualLanguage, versionSource: metadataVersion?.versionSource,
                license: metadataVersion?.license, versionNotes: metadataVersion?.versionNotes,
                priority: metadataVersion?.priority, isPrimary: metadataVersion?.isPrimary ?? result.isEmpty,
                isSource: metadataVersion?.isSource ?? (pointer.language == "he"),
                direction: metadataVersion?.direction ?? (pointer.language == "he" ? "rtl" : "ltr"), text: text,
                languageFamilyName: metadataVersion?.languageFamilyName,
                versionTitleInHebrew: metadataVersion?.versionTitleInHebrew))
        }
        return result
    }

    private static func shortMD5(_ value: String) -> String {
        Insecure.MD5.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined().prefix(8).description
    }
}
