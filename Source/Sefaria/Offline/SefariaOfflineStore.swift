import CryptoKit
import Foundation
import ZIPFoundation

actor SefariaOfflineStore: LibraryTextProviding {
    private let paths: SefariaOfflinePaths
    private var archiveByTitle: [String: URL] = [:]
    private var sectionLinksByBook: [String: [String: [SefariaLink]]] = [:]
    private var metadataByBook: [String: [SefariaOfflineMetadataDTO]] = [:]
    private var expansionRevisionByTitle: [String: String] = [:]

    init(paths: SefariaOfflinePaths = SefariaOfflinePaths()) {
        self.paths = paths
    }

    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        try section(at: locator, version: nil)
    }

    func section(at locator: TextLocator, version: LibraryTextVersionSelection?) throws -> LibraryTextSection {
        guard locator.backend == .sefaria, case .canonicalRef(let requestedRef) = locator.position else {
            throw LibraryBackendError.invalidLocator
        }
        let bookDirectory = try expandedBook(title: locator.workKey)
        let metadata = try findMetadata(for: requestedRef, title: locator.workKey, in: bookDirectory)
        var versions = try loadVersions(metadata, title: locator.workKey, from: bookDirectory)
        if let version {
            versions = versions.filter {
                SefariaExactIdentity.equal($0.versionTitle, version.title)
                    && SefariaExactIdentity.equal($0.language, version.language)
            }
            guard versions.count == 1 else { throw LibraryBackendError.unavailableOffline }
        }
        guard !versions.isEmpty else {
            throw LibraryBackendError.corruptData("no readable version for \(metadata.sectionRef)")
        }
        return SefariaSection(
            ref: metadata.ref,
            heRef: metadata.heRef,
            sectionRef: metadata.sectionRef,
            indexTitle: metadata.indexTitle.isEmpty ? locator.workKey : metadata.indexTitle,
            next: metadata.next,
            prev: metadata.prev,
            versions: versions,
            linksBySegment: metadata.links ?? [],
            origin: .offline
        ).asLibrarySection()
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
        let title = locator.workKey
        if sectionLinksByBook[title] == nil {
            let index = try index(for: title)
            guard index.title == title else { throw LibraryBackendError.corruptData("Mismatched book index") }
            sectionLinksByBook[title] = Dictionary(grouping: index.sectionLinks) {
                SefariaRef.canonicalInput($0.anchorRef ?? "")
            }
        }
        // The index contains both directions, including segment-to-chapter
        // backlinks. Never resolve an index anchor via its parent or children.
        let anchor = SefariaRef.canonicalInput(requestedRef)
        guard !anchor.isEmpty else { throw LibraryBackendError.invalidLocator }
        let rows = sectionLinksByBook[title]?[anchor] ?? []
        let knownTitles = Set(archiveByTitle.keys)
        let exact = SefariaOfflineRelationshipMapper.sources(rows: rows, knownTitles: knownTitles)
        let metadata: SefariaOfflineMetadataDTO
        do {
            metadata = try findMetadata(for: requestedRef, title: title, in: directory)
        } catch LibraryBackendError.unavailableOffline where !exact.isEmpty {
            // A range or parent chapter can have an anchor but no text file.
            return .available(exact)
        }
        guard let links = metadata.links else { return exact.isEmpty ? .missing : .available(exact) }
        let segmentSources = SefariaOfflineRelationshipMapper.sources(
            linksBySegment: links, requestedRef: requestedRef, sectionRef: metadata.sectionRef,
            knownTitles: knownTitles
        )
        var seen = Set(segmentSources.map(\.id))
        return .available(segmentSources + exact.filter { seen.insert($0.id).inserted })
    }

    func clearTransientState() {
        installedRevision = nil
        expansionRevisionByTitle.removeAll()
        archiveByTitle.removeAll()
        metadataByBook.removeAll()
        sectionLinksByBook.removeAll()
    }

    func expandedBook(title: String) throws -> URL {
        let manager = FileManager.default
        let archive = try bookArchive(title: title)
        let revision = try Self.fileRevision(archive)
        if expansionRevisionByTitle[title] != revision {
            metadataByBook.removeValue(forKey: title)
            sectionLinksByBook.removeValue(forKey: title)
            expansionRevisionByTitle[title] = revision
        }
        let target = paths.expandedBooks
            .appendingPathComponent(SefariaOfflinePaths.safeComponent(title), isDirectory: true)
            .appendingPathComponent(revision, isDirectory: true)
        if isValidExpandedBook(target, title: title) { return target }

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

    private var installedRevision: String?

    static func fileRevision(_ url: URL) throws -> String {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let identity = "\(url.path)|\(attributes[.systemFileNumber] ?? "")|\(attributes[.size] ?? "")|\(modified)"
        return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func bookArchive(title: String) throws -> URL {
        guard let revision = try? Self.fileRevision(paths.state) else {
            clearTransientState()
            throw LibraryBackendError.unavailableOffline
        }
        if installedRevision != revision {
            clearTransientState()
            archiveByTitle = try SefariaPackageManager.committedArchives(paths: paths)
            installedRevision = revision
        }
        guard let archive = archiveByTitle[title], FileManager.default.fileExists(atPath: archive.path) else {
            metadataByBook.removeValue(forKey: title)
            sectionLinksByBook.removeValue(forKey: title)
            expansionRevisionByTitle.removeValue(forKey: title)
            throw LibraryBackendError.unavailableOffline
        }
        return archive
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
            let filename = Self.versionFile(metadata, pointer)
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
                direction: metadataVersion?.direction ?? (pointer.language == "he" ? "rtl" : "ltr"), text: text))
        }
        return result
    }

    static func versionFile(_ part: SefariaOfflineMetadataDTO, _ pointer: SefariaOfflineMetadataDTO.VersionPointer) -> String {
        let fileRef = part.containerRef ?? part.sectionRef
        return "\(fileRef).\(shortMD5(pointer.versionTitle)).\(pointer.language).json"
    }

    private static func shortMD5(_ value: String) -> String {
        Insecure.MD5.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined().prefix(8).description
    }
}
