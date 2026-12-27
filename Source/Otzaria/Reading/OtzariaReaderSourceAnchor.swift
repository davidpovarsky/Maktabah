import CryptoKit
import Foundation

/// Evidence for a position actually read from the original managed corpus.
/// The line ID is the upstream global line.id, never a per-book ordinal.
struct OtzariaReaderSourceAnchor: Codable, Equatable, Sendable {
    struct Corpus: Codable, Equatable, Sendable {
        let repository: String
        let profileID: String
        let profileVersion: Int
        let releaseID: Int64
        let releaseTag: String
        let archiveSHA256: String
    }

    let schemaVersion: Int
    let corpus: Corpus
    let bookID: Int
    let canonicalTitle: String
    let sourceName: String
    let lineID: Int
    let locator: TextLocator
    // The common saved DTO is also compiled by macOS and extension targets.
    // The original enum is an iOS reader dependency; its Codable raw value is stable.
    let unitMode: String
    let textVersion: LibraryTextVersionSelection?
    let lineTextSHA256: String
    let displayedTextSHA256: String

    static func fingerprint(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func verifiesDisplayedText(_ text: String, version: LibraryTextVersionSelection?) -> Bool {
        schemaVersion == 1 && version == textVersion && Self.fingerprint(text) == displayedTextSHA256
    }
}

/// Transient protection while an original load resolves or has failed.
/// The existing persisted fields remain authoritative until verified publication.
struct OtzariaReaderRestorationIdentity: Equatable, Sendable {
    let bookID: Int
    let title: String?
    let backendLocator: TextLocator?
}

struct OtzariaReaderRestorationPosition: Equatable {
    let book: OtzariaReaderRestorationIdentity
    let locator: TextLocator?
    let contentID: Int?
    let page: Int?
    let part: Int?
    let scrollPosition: CGPoint?
    let selectedRange: NSRange?
}

enum OtzariaReaderSourceAnchorError: LocalizedError {
    case unresolved

    var errorDescription: String? {
        String(localized: "otzaria.reader.sourceUnresolved")
    }
}

#if os(iOS) && !MAKTABAH_EXTENSION
/// Native glue over the original bridge, manifest admission and reading units.
/// It neither interprets upstream delta patches nor rewrites user positions.
enum OtzariaReaderSourceAnchorService {
    struct Observation: Equatable, Sendable {
        let selection: OtzariaDatabaseAccessController.SelectionObservation
        let generation: UInt64
        let profileID: String
        let profileVersion: Int
        let database: OtzariaCorpusFileIdentity
        let manifestSHA256: String
        let corpus: OtzariaReaderSourceAnchor.Corpus
    }

    struct Resolution: Sendable {
        let locator: TextLocator
        let observation: Observation
    }

    static func observe() throws -> Observation {
        try Task.checkCancellation()
        let bridge = OtzariaMaayanotBridge.shared
        return try bridge.withDatabase { _ in
            let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
            let profile = OtzariaDataProfileRegistry.activeIdentity
            guard selection.source == .managedInternal, let url = selection.url,
                  profile.id == OtzariaDataProfileRegistry.productionID else {
                throw OtzariaReaderSourceAnchorError.unresolved
            }
            let storage = try OtzariaDatabaseStorage(profileID: profile.id)
            guard url.standardizedFileURL == storage.finalDatabaseURL.standardizedFileURL else {
                throw OtzariaReaderSourceAnchorError.unresolved
            }
            try ITorahSharedContainer.validateCorpusReadAdmission(profileID: profile.id, databaseURL: url)
            let identity = try OtzariaCorpusFileIdentity(url)
            let files = FileManager.default
            // A managed snapshot with an unobserved journal is not a stable source.
            for suffix in ["-wal", "-journal"] {
                let path = url.path + suffix
                if files.fileExists(atPath: path) {
                    let attributes = try files.attributesOfItem(atPath: path)
                    guard (attributes[.size] as? NSNumber)?.uint64Value == 0 else {
                        throw OtzariaReaderSourceAnchorError.unresolved
                    }
                }
            }
            let attributes = try files.attributesOfItem(atPath: storage.installationManifestURL.path)
            guard let size = (attributes[.size] as? NSNumber)?.intValue, size > 0, size <= 1_048_576 else {
                throw OtzariaReaderSourceAnchorError.unresolved
            }
            let data = try Data(contentsOf: storage.installationManifestURL)
            guard data.count == size else { throw OtzariaReaderSourceAnchorError.unresolved }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let manifest = try decoder.decode(OtzariaDatabaseInstallationManifest.self, from: data)
            try OtzariaLibraryUpdatePolicy.validateInstalled(manifest)
            guard manifest.effectiveProfileID == profile.id,
                  manifest.effectiveProfileVersion == profile.version,
                  UInt64(exactly: manifest.databaseFileSize) == identity.bytes,
                  let archiveSHA256 = OtzariaLibraryRelease.sha256Value(manifest.archiveDigest),
                  selection == OtzariaDatabaseAccessController.shared.selectionObservation(),
                  profile == OtzariaDataProfileRegistry.activeIdentity,
                  identity == (try OtzariaCorpusFileIdentity(url)) else {
                throw OtzariaReaderSourceAnchorError.unresolved
            }
            return Observation(selection: selection, generation: bridge.generationSnapshot(),
                profileID: profile.id, profileVersion: profile.version, database: identity,
                manifestSHA256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                corpus: .init(repository: manifest.repository, profileID: profile.id,
                    profileVersion: profile.version, releaseID: manifest.releaseID,
                    releaseTag: manifest.releaseTag, archiveSHA256: archiveSHA256))
        }
    }

    static func requireCurrent(_ observation: Observation) throws {
        guard try observe() == observation else { throw CancellationError() }
    }

    private static func work(database: SQLiteDatabase, bookID: Int) throws -> (title: String, source: String) {
        let rows = try database.fetch(query: """
            SELECT b.title, s.name FROM book b
            JOIN source s ON s.id = b.sourceId WHERE b.id = ? LIMIT 2
            """, parameters: [bookID]) { row in
                (title: row.string(at: 0) ?? "", source: row.string(at: 1) ?? "")
            }
        guard rows.count == 1, let row = rows.first, !row.title.isEmpty, !row.source.isEmpty else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        return row
    }

    /// Called only after the original section and renderer succeeded under the
    /// observation taken before that read. A saved ordinal never calls capture.
    static func capture(observation: Observation, bookID: Int, locator: TextLocator,
                        renderedLocator: TextLocator, text: String, version: LibraryTextVersionSelection?,
                        mode: OtzariaUnitMode) throws -> OtzariaReaderSourceAnchor {
        guard locator.backend == .otzaria, renderedLocator.backend == .otzaria,
              case .legacyLine(let requestedIndex) = locator.position, requestedIndex >= 0,
              case .legacyLine(let renderedIndex) = renderedLocator.position, renderedIndex >= 0 else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        // Root 0 is resolved by the original provider to its actual first unit.
        // Only this already-rendered result can identify that root's source line.
        let index = requestedIndex == 0 ? renderedIndex : requestedIndex
        try requireCurrent(observation)
        let bridge = OtzariaMaayanotBridge.shared
        guard try bridge.resolveBook(stableKey: locator.workKey, expectedBookId: 0)?.id == bookID else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        guard mode == bridge.currentReadingUnitMode,
              let unit = bridge.cachedReadingUnit(bookId: bookID, contentId: index, mode: mode),
              let line = unit.lineAnchors.first(where: { $0.lineIndex == index && $0.bookId == bookID }),
              line.id > 0 else { throw OtzariaReaderSourceAnchorError.unresolved }
        let identity = try bridge.withDatabase { database in try work(database: database, bookID: bookID) }
        try requireCurrent(observation)
        guard mode == bridge.currentReadingUnitMode else { throw CancellationError() }
        return .init(schemaVersion: 1, corpus: observation.corpus, bookID: bookID,
            canonicalTitle: identity.title, sourceName: identity.source, lineID: line.id,
            locator: locator, unitMode: mode.rawValue, textVersion: version,
            lineTextSHA256: OtzariaReaderSourceAnchor.fingerprint(line.originalText ?? line.text),
            displayedTextSHA256: OtzariaReaderSourceAnchor.fingerprint(text))
    }

    // For a tab saved before the new default, prove the old rendering against the
    // same rows too. Never accept a changed source or restore offsets into new words.
    static func verifiesPreviousRendering(_ anchor: OtzariaReaderSourceAnchor, lineIndex: Int,
                                          version: LibraryTextVersionSelection?) -> Bool {
        guard version == nil, let mode = OtzariaUnitMode(rawValue: anchor.unitMode),
              let unit = OtzariaMaayanotBridge.shared.cachedReadingUnit(bookId: anchor.bookID, contentId: lineIndex, mode: mode),
              unit.lineAnchors.contains(where: { $0.originalText != nil }) else { return false }
        let original = OtzariaInspectorDocumentMapper.section(from: unit,
            previousStartLineIndex: nil, nextStartLineIndex: nil, originalRows: true)
        return anchor.verifiesDisplayedText(LibraryReaderRenderModel(section: original, preferredMode: .source).text, version: version)
    }

    static func resolve(_ anchor: OtzariaReaderSourceAnchor, savedLocator: TextLocator?,
                        bookID: Int, bookLocator: TextLocator?,
                        version: LibraryTextVersionSelection?) throws -> Resolution {
        guard anchor.schemaVersion == 1, anchor.bookID == bookID, anchor.lineID > 0,
              anchor.locator == savedLocator, anchor.locator.backend == .otzaria,
              bookLocator?.backend == .otzaria, anchor.textVersion == version,
              let mode = OtzariaUnitMode(rawValue: anchor.unitMode),
              mode == OtzariaMaayanotBridge.shared.currentReadingUnitMode else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        let observation = try observe()
        guard anchor.corpus.repository == observation.corpus.repository,
              anchor.corpus.profileID == observation.corpus.profileID,
              anchor.corpus.profileVersion == observation.corpus.profileVersion,
              anchor.corpus.releaseID > 0,
              OtzariaLibraryUpdatePolicy.version(in: anchor.corpus.releaseTag) != nil,
              OtzariaLibraryRelease.sha256Value("sha256:" + anchor.corpus.archiveSHA256) != nil else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        let bridge = OtzariaMaayanotBridge.shared
        guard let bookLocator,
              try bridge.resolveBook(stableKey: bookLocator.workKey, expectedBookId: 0)?.id == bookID,
              try bridge.resolveBook(stableKey: anchor.locator.workKey, expectedBookId: 0)?.id == bookID else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        let lineIndex = try bridge.withDatabase { database -> Int in
            let identity = try work(database: database, bookID: bookID)
            guard identity.title == anchor.canonicalTitle, identity.source == anchor.sourceName else {
                throw OtzariaReaderSourceAnchorError.unresolved
            }
            let rows = try database.fetch(query: "SELECT lineIndex FROM line WHERE id = ? AND bookId = ? LIMIT 2",
                                          parameters: [anchor.lineID, bookID]) { $0.int(at: 0) }
            guard rows.count == 1, let index = rows.first, index >= 0 else {
                throw OtzariaReaderSourceAnchorError.unresolved
            }
            return index
        }
        guard let unit = bridge.getReadingUnit(bookId: bookID, containingLineIndex: lineIndex, mode: mode),
              let line = unit.lineAnchors.first(where: { $0.id == anchor.lineID && $0.bookId == bookID && $0.lineIndex == lineIndex }),
              OtzariaReaderSourceAnchor.fingerprint(line.originalText ?? line.text) == anchor.lineTextSHA256 else {
            throw OtzariaReaderSourceAnchorError.unresolved
        }
        try requireCurrent(observation)
        guard mode == bridge.currentReadingUnitMode else { throw CancellationError() }
        return .init(locator: .init(backend: .otzaria, workKey: anchor.locator.workKey,
                                    position: .legacyLine(lineIndex)), observation: observation)
    }

    static func offMain<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        let worker = Task.detached(priority: .userInitiated, operation: body)
        return try await withTaskCancellationHandler(operation: { try await worker.value },
                                                      onCancel: { worker.cancel() })
    }
}
#endif
