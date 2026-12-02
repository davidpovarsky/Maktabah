import Foundation
import OtzariaActionCore
private enum ActionLiveOtzariaWorkIdentity {
    /// One existing bulk read; no per-book resolver scan or persistent cache.
    /// The facade separately joins these identities to the actual source catalog.
    static func catalog(invocation: ActionPortInvocation) async throws -> [ActionOtzariaWorkIdentity] {
        guard invocation.snapshot.backend == .otzaria else { throw ActionPortError.invalidResponse }
        let bridge = OtzariaMaktabahBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let generation = bridge.generationSnapshot()
        guard let path = selection.url?.path, path == bridge.databasePath else { throw ActionPortError.unavailable }
        let validateSource: @Sendable () throws -> Void = {
            try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: .otzaria)
            guard selection == access.selectionObservation(), profile == OtzariaDataProfileRegistry.activeProfileID,
                  generation == bridge.generationSnapshot(), path == bridge.databasePath else {
                throw ActionPortError.staleState
            }
        }
        try validateSource()
        let task = Task.detached(priority: .utility) {
            do {
                try validateSource()
                let books = try bridge.fetchAllBooks()
                guard !books.isEmpty, books.count <= 100_000 else { throw ActionPortError.invalidResponse }
                var identities: [ActionOtzariaWorkIdentity] = []
                identities.reserveCapacity(books.count)
                var ids = Set<Int>()
                var canonicalKeys = Set<String>()
                for (index, book) in books.enumerated() {
                    if index.isMultiple(of: 256) { try validateSource() }
                    guard book.id > 0, let root = book.backendLocator, root.backend == .otzaria,
                          root.position == .legacyLine(0), !root.workKey.isEmpty, root.workKey.count <= 512,
                          ids.insert(book.id).inserted, canonicalKeys.insert(root.workKey).inserted else {
                        throw ActionPortError.invalidResponse
                    }
                    identities.append(.init(bookID: book.id, canonicalRoot: root))
                }
                let publicOwners = Dictionary(uniqueKeysWithValues: identities.map { ("book:\($0.bookID)", $0.bookID) })
                for (index, identity) in identities.enumerated() {
                    if index.isMultiple(of: 256) { try validateSource() }
                    let key = identity.canonicalRoot.workKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    // Match the original resolver's numeric parse before any SQL path
                    // slash handling. A numeric canonical key must name its own row.
                    let parsedID = key.hasPrefix("book:")
                        ? Int(key.dropFirst("book:".count)) : Int(key)
                    if let parsedID, parsedID != identity.bookID { throw ActionPortError.invalidResponse }
                    let alias = String(key.drop(while: { $0 == "/" }))
                    if let other = publicOwners[alias], other != identity.bookID { throw ActionPortError.invalidResponse }
                }
                try validateSource()
                return identities
            } catch {
                try validateSource()
                throw error
            }
        }
        do {
            let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            try validateSource()
            return result
        } catch {
            try validateSource()
            throw error
        }
    }

    static func resolve(_ workKey: String, invocation: ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity {
        guard invocation.snapshot.backend == .otzaria, !workKey.isEmpty, workKey.count <= 512 else {
            throw ActionPortError.invalidResponse
        }
        let bridge = OtzariaMaktabahBridge.shared
        let access = OtzariaDatabaseAccessController.shared
        let selection = access.selectionObservation()
        let profile = OtzariaDataProfileRegistry.activeProfileID
        let generation = bridge.generationSnapshot()
        guard let path = selection.url?.path, path == bridge.databasePath else { throw ActionPortError.unavailable }
        let validateSource: @Sendable () throws -> Void = {
            try ActionBackendInvocationGuard.check(invocation, current: invocation.snapshot, target: .otzaria)
            guard selection == access.selectionObservation(), profile == OtzariaDataProfileRegistry.activeProfileID,
                  generation == bridge.generationSnapshot(), path == bridge.databasePath else {
                throw ActionPortError.staleState
            }
        }
        try validateSource()
        let task = Task.detached(priority: .utility) {
            do {
                try validateSource()
                guard let book = try bridge.resolveBook(stableKey: workKey, expectedBookId: 0),
                      book.id > 0, let canonical = book.backendLocator, canonical.backend == .otzaria,
                      canonical.position == .legacyLine(0), !canonical.workKey.isEmpty, canonical.workKey.count <= 512,
                      let roundTrip = try bridge.resolveBook(stableKey: canonical.workKey, expectedBookId: 0),
                      roundTrip.id == book.id, roundTrip.backendLocator == canonical,
                      let numericRoundTrip = try bridge.resolveBook(stableKey: "book:\(book.id)", expectedBookId: 0),
                      numericRoundTrip.id == book.id, numericRoundTrip.backendLocator == canonical else {
                    throw ActionPortError.notFound
                }
                try validateSource()
                return ActionOtzariaWorkIdentity(bookID: book.id, canonicalRoot: canonical)
            } catch {
                // Absence is meaningful only while the original source is still
                // current; cancellation and mutation must retain precedence.
                try validateSource()
                throw error
            }
        }
        do {
            let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            try validateSource()
            return result
        } catch {
            try validateSource()
            throw error
        }
    }
}
final class OriginalOtzariaNormalizer: Sendable {
func normalizedLocator(for input: String) async throws -> TextLocator {
        let pieces = input.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let first = pieces.first, let bookID = Int(first), bookID > 0 else { throw LibraryBackendError.invalidLocator }
        let line: Int
        if pieces.count == 2 {
            guard let parsed = Int(pieces[1]), parsed >= 0 else { throw LibraryBackendError.invalidLocator }
            line = parsed
        } else {
            line = 0
        }
        return TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(line))
    }
}
enum OtzariaInspectorDocumentMapper {
    static func studySegment(bookID: Int, lineIndex: Int, heRef: String?, content: String) -> LibraryTextSegment {
        LibraryTextSegment(locator: lineLocator(bookID: bookID, lineIndex: lineIndex), heRef: heRef,
                           primaryText: content.otsariaPlainText, translation: nil)
    }

    static func section(
        from unit: OtzariaReadingUnit,
        previousStartLineIndex: Int?,
        nextStartLineIndex: Int?
    ) -> LibraryTextSection {
        let locator = lineLocator(bookID: unit.bookId, lineIndex: unit.startLineIndex)
        return LibraryTextSection(
            locator: locator,
            displayRef: unit.title ?? unit.heRef ?? locator.persistenceKey,
            heRef: unit.heRef,
            segments: unit.lineAnchors.map { anchor in
                LibraryTextSegment(
                    locator: lineLocator(bookID: unit.bookId, lineIndex: anchor.lineIndex),
                    heRef: anchor.heRef,
                    primaryText: anchor.text,
                    translation: nil
                )
            },
            previous: previousStartLineIndex.map { lineLocator(bookID: unit.bookId, lineIndex: $0) },
            next: nextStartLineIndex.map { lineLocator(bookID: unit.bookId, lineIndex: $0) },
            versions: [TextVersionMetadata(
                title: "Otzaria local library",
                language: "he",
                actualLanguage: "he",
                sourceURL: nil,
                license: nil,
                notes: nil,
                isPrimary: true
            )],
            links: [],
            origin: .offline
        )
    }

    static func section(
        from unit: OtzariaReadingUnit,
        previous: OtzariaReadingUnitDescriptor?,
        next: OtzariaReadingUnitDescriptor?
    ) -> LibraryTextSection {
        section(
            from: unit,
            previousStartLineIndex: previous?.startLineIndex,
            nextStartLineIndex: next?.startLineIndex
        )
    }

    static func section(
        from unit: OtzariaReadingUnit,
        previous: OtzariaReadingUnit?,
        next: OtzariaReadingUnit?
    ) -> LibraryTextSection {
        section(
            from: unit,
            previousStartLineIndex: previous?.startLineIndex,
            nextStartLineIndex: next?.startLineIndex
        )
    }

    private static func lineLocator(bookID: Int, lineIndex: Int) -> TextLocator {
        TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(lineIndex))
    }
}
struct OtzariaLinkedSource: Identifiable, Hashable, Sendable {
    let id: Int
    let connectionType: String
    let linkedLineId: Int
    let linkedBookId: Int
    let linkedLineIndex: Int
    let bookTitle: String
    let bookPath: String?
    let linkedCategoryId: Int?
    let linkedCategoryPath: [String]
    let linkedBookOrderIndex: Int?
    let heRef: String?
    let content: String
    let rawConnectionType: String
    let matchedSide: Int
    let sourceBookId: Int
    let targetBookId: Int
    let linkedBookIsBaseBook: Bool
    let linkedBookDependenceType: String?

    init(
        id: Int,
        connectionType: String,
        linkedLineId: Int,
        linkedBookId: Int,
        linkedLineIndex: Int,
        bookTitle: String,
        bookPath: String?,
        linkedCategoryId: Int?,
        linkedCategoryPath: [String],
        linkedBookOrderIndex: Int?,
        heRef: String?,
        content: String,
        rawConnectionType: String? = nil,
        matchedSide: Int = 0,
        sourceBookId: Int? = nil,
        targetBookId: Int? = nil,
        linkedBookIsBaseBook: Bool = false,
        linkedBookDependenceType: String? = nil
    ) {
        self.id = id
        self.connectionType = connectionType
        self.linkedLineId = linkedLineId
        self.linkedBookId = linkedBookId
        self.linkedLineIndex = linkedLineIndex
        self.bookTitle = bookTitle
        self.bookPath = bookPath
        self.linkedCategoryId = linkedCategoryId
        self.linkedCategoryPath = linkedCategoryPath
        self.linkedBookOrderIndex = linkedBookOrderIndex
        self.heRef = heRef
        self.content = content
        self.rawConnectionType = rawConnectionType ?? connectionType
        self.matchedSide = matchedSide
        self.sourceBookId = sourceBookId ?? (matchedSide == 0 ? 0 : linkedBookId)
        self.targetBookId = targetBookId ?? (matchedSide == 0 ? linkedBookId : 0)
        self.linkedBookIsBaseBook = linkedBookIsBaseBook
        self.linkedBookDependenceType = linkedBookDependenceType
    }

    var text: String { content.otsariaPlainText }

    var localizedConnectionType: String {
        switch connectionType {
        case "COMMENTARY": return "מפרשים"
        case "SOURCE": return "מקורות"
        case "TARGUM": return "תרגום"
        case "REFERENCE": return "מראי מקום"
        case "OTHER": return "אחר"
        default: return connectionType
        }
    }

    var systemImage: String {
        switch connectionType {
        case "COMMENTARY": return "text.quote"
        case "TARGUM": return "character.book.closed"
        case "REFERENCE": return "link"
        case "SOURCE": return "doc.text"
        default: return "arrow.triangle.branch"
        }
    }
}
public struct UIRouteError: Error, Sendable, Equatable {
    public let status: ActionStatus
    public let code: String
    public init(_ status: ActionStatus, _ code: String) { self.status = status; self.code = code }
}
enum OriginalPublicRouteGuard {
static func validatePublicReferences(_ content: ActionReaderDestination?) throws {
        for ref in [content?.sectionLocator, content?.focusLocator].compactMap({ $0 }) {
            let key = ref.workKey
            guard !key.contains("/"), !key.contains("\\"), !key.contains("?"), !key.contains("#"),
                  !key.contains("\0"), !key.lowercased().hasPrefix("file:"), !key.lowercased().hasPrefix("http:") else { throw UIRouteError(.failed, "private_path_not_public") }
        }
    }
}

@MainActor func makeFixtureFacade(_ coordinator: BackendCoordinator,
    catalogLookup: ActionBackendCoordinatorFacade.OtzariaCatalogLookup? = nil) -> ActionBackendCoordinatorFacade {
    ActionBackendCoordinatorFacade(coordinator: coordinator,
        currentEpoch: { coordinator.activeBackendID == .sefariaEmbedded ? 1 : nil },
        resourceWitness: {
            let state = FixtureSource.shared.state
            return .init(databaseGeneration: state.0, searchRevision: 0, profileID: state.2,
                databasePath: state.3, searchFingerprint: nil, databaseSelectionRevision: state.1)
        },
        readiness: { snapshot in
            .init(snapshot: snapshot, catalog: .ready, references: .ready, search: .ready,
                network: .ready, host: .ready, embeddedCatalog: .ready, embeddedSearch: .ready,
                embeddedPackages: .ready, embeddedResponseFidelity: .ready)
        },
        embeddedReferenceProof: { _, _ in },
        embeddedCatalog: { _ in try await coordinator.catalog(for: coordinator.activeBackendID) },
        otzariaWorkLookup: ActionLiveOtzariaWorkIdentity.resolve,
        otzariaCatalogLookup: catalogLookup ?? ActionLiveOtzariaWorkIdentity.catalog)
}
