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
        let all = try cachedMetadata(title: locator.workKey, in: bookDirectory)
        let indexURL = bookDirectory.appendingPathComponent("\(locator.workKey)_index.json")
        let index = (try? Data(contentsOf: indexURL)).flatMap {
            try? JSONDecoder().decode(SefariaOfflineIndexDTO.self, from: $0)
        }
        let schema = commentarySchema(index)
        // Each edition stores all groups in one file. Decode it once, then
        // reuse the original per-group mapping so saved segment IDs stay intact.
        var documents: [URL: SefariaJSONValue] = [:]
        func read(_ metadata: SefariaOfflineMetadataDTO) throws -> LibraryTextSection {
            if DefaultEditionPolicy.contains(locator.workKey),
               !metadata.indexTitle.isEmpty, metadata.indexTitle != locator.workKey {
                throw LibraryBackendError.invalidLocator
            }
            let versions = loadVersions(metadata, index: index, from: bookDirectory, documents: &documents)
            guard !versions.isEmpty else {
                throw LibraryBackendError.corruptData("no readable version for \(metadata.sectionRef)")
            }
            if let selected, !versions.contains(where: { $0.versionTitle == selected.title && $0.language == selected.language }) {
                throw LibraryBackendError.unavailableOffline
            }
            let page = SefariaSection(
                ref: metadata.ref, heRef: metadata.heRef, sectionRef: metadata.sectionRef,
                indexTitle: metadata.indexTitle.isEmpty ? locator.workKey : metadata.indexTitle, next: metadata.next, prev: metadata.prev,
                versions: versions, linksBySegment: metadata.links ?? [], origin: .offline,
                commentarySchema: schema ?? (metadata.containerRef != nil ? true : nil)
            ).asLibrarySection(selected: selected)
            if DefaultEditionPolicy.contains(locator.workKey), !page.segments.contains(where: {
                !$0.primaryText.readerPlainText.isEmpty || $0.translation?.readerPlainText.isEmpty == false
            }) { throw LibraryBackendError.unavailableOffline }
            return page
        }
        if let metadata = SefariaOfflineMetadataResolver.metadata(for: requestedRef, in: all) {
            return try read(metadata)
        }
        let groups = commentaryGroups(for: locator, in: all, index: index)
        // A partial edition can omit a group. Keep the other original addresses
        // and use the metadata boundaries even when a boundary text is absent.
        let sections = try selected == nil ? groups.compactMap { try? read($0) } : groups.map(read)
        guard let first = sections.first,
              sections.allSatisfy({ $0.segments.allSatisfy { SefariaRef.addressDepth(of: $0.locator.position.description) == 3 } })
        else { throw LibraryBackendError.unavailableOffline }
        func neighbor(_ ref: String) -> TextLocator? {
            guard ref.hasPrefix(locator.workKey + " ") || ref.hasPrefix(locator.workKey + ",") else { return nil }
            let target = TextLocator(backend: .sefaria, workKey: locator.workKey, position: .canonicalRef(ref))
            let adjacent = target.commentaryPageCandidate ?? target
            return adjacent == locator ? nil : adjacent
        }
        let heRef = groups.first?.containerHeRef ?? first.heRef.map { ref in
            ref.lastIndex(of: ":").map { String(ref[..<$0]) } ?? ref
        }
        var seen = Set<TextVersionMetadata>()
        let versions = sections.flatMap(\.versions).filter { seen.insert($0).inserted }
        return LibraryTextSection(locator: locator, displayRef: requestedRef, heRef: heRef,
            segments: sections.flatMap(\.segments), previous: groups.first?.prev.flatMap(neighbor),
            next: groups.last?.next.flatMap(neighbor), versions: versions, links: sections.flatMap(\.links), origin: .offline,
            commentaryStructure: true,
            defaultEditionAuditPassed: DefaultEditionPolicy.contains(locator.workKey)
                ? sections.allSatisfy { $0.defaultEditionAuditPassed == true } : nil)
    }

    private func commentarySchema(_ index: SefariaOfflineIndexDTO?) -> Bool? {
        guard let index, index.schema != .null else { return nil }
        guard case .object(var schema) = index.schema else { return false }
        // A foreword can share the index with an unnamed default commentary.
        if case .array(let nodes) = schema["nodes"] {
            let defaults = nodes.compactMap { node -> [String: SefariaJSONValue]? in
                guard case .object(let child) = node,
                      child["default"] == .bool(true) || child["key"] == .string("default") else { return nil }
                return child
            }
            guard defaults.count == 1 else { return false }
            schema = defaults[0]
        }
        guard schema["depth"] == .number(3), schema["nodes"] == nil else { return false }
        return SefariaRef.commentarySchema(depth: 3, names: schema["sectionNames"]?.flattenedStrings,
            types: schema["addressTypes"]?.flattenedStrings)
    }

    private func commentaryGroups(for page: TextLocator, in all: [SefariaOfflineMetadataDTO],
                                  index: SefariaOfflineIndexDTO?) -> [SefariaOfflineMetadataDTO] {
        // The export itself can prove a simple page > leaf group > comment
        // structure even for a work whose schema was unknown at search time.
        let ref = page.position.description
        guard page.commentaryPageCandidate == page, commentarySchema(index) != false else { return [] }
        return all.filter {
            $0.containerRef == ref && $0.indexTitle == page.workKey
                && $0.sectionRef.hasPrefix(ref + ":") && SefariaRef.addressDepth(of: $0.sectionRef) == 2
        }.sorted { $0.sectionRef.compare($1.sectionRef, options: .numeric) == .orderedAscending }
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
        let all = try cachedMetadata(title: locator.workKey, in: directory)
        let knownTitles = Set(all.map(\.indexTitle)).union([locator.workKey])
        if let metadata = SefariaOfflineMetadataResolver.metadata(for: requestedRef, in: all) {
            guard let links = metadata.links else { return .missing }
            return .available(SefariaOfflineRelationshipMapper.sources(linksBySegment: links,
                requestedRef: requestedRef, sectionRef: metadata.sectionRef, knownTitles: knownTitles))
        }
        let groups = commentaryGroups(for: locator, in: all, index: try? index(for: locator.workKey))
        guard !groups.isEmpty else { throw LibraryBackendError.unavailableOffline }
        guard groups.contains(where: { $0.links != nil }) else { return .missing }
        var seen = Set<String>()
        let sources = groups.flatMap { group -> [LibraryRelatedSource] in
            // Unlabelled export links are anchored by their row within the group.
            // Preserve that address before the mapper deduplicates the sources.
            let rows = (group.links ?? []).enumerated().map { index, row in
                row.map { link in
                    guard link.anchorRef == nil, link.anchorRefExpanded?.isEmpty != false else { return link }
                    return SefariaLink(ref: link.ref, heRef: link.heRef, category: link.category, type: link.type,
                        anchorRef: SefariaRef.segmentRef(sectionRef: group.sectionRef, offset: index + 1),
                        anchorRefExpanded: nil, sourceRef: link.sourceRef)
                }
            }
            return SefariaOfflineRelationshipMapper.sources(linksBySegment: rows,
                requestedRef: group.sectionRef, sectionRef: group.sectionRef, knownTitles: knownTitles)
        }
        return .available(sources.filter { seen.insert($0.id).inserted })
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

    private func cachedMetadata(title: String, in directory: URL) throws -> [SefariaOfflineMetadataDTO] {
        if let cached = metadataByBook[title] { return cached }
        let all = try loadAllMetadata(title: title, from: directory)
        metadataByBook[title] = all
        return all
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
        index: SefariaOfflineIndexDTO?,
        from directory: URL,
        documents: inout [URL: SefariaJSONValue]
    ) -> [SefariaVersion] {
        var result: [SefariaVersion] = []
        for pointer in metadata.versions {
            let hash = Self.shortMD5(pointer.versionTitle)
            let fileRef = metadata.containerRef ?? metadata.sectionRef
            let filename = "\(fileRef).\(hash).\(pointer.language).json"
            let url = directory.appendingPathComponent(filename)
            if documents[url] == nil {
                documents[url] = (try? Data(contentsOf: url)).flatMap {
                    try? JSONDecoder().decode(SefariaJSONValue.self, from: $0)
                } ?? .null
            }
            guard let document = documents[url], document != .null else { continue }
            let text = document.value(inSectionsFor: metadata.sectionRef) ?? document
            if case .object = text { continue }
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
