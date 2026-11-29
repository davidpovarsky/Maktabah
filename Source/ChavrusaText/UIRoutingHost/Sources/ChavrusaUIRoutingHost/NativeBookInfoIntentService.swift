import Foundation
import OtzariaActionCore
import OtzariaUIRouting

/// Open the existing book-information sheet for one real cached Library book.
/// Entity metadata is never a grant to look up a replacement book or occurrence.
@MainActor public final class NativeBookInfoIntentService {
    public static let destination = UIDestinationID(rawValue: "native.library.book-information")!
    public typealias Record = NativeLibrarySelectionIntentService.Record
    public typealias Catalog = NativeLibrarySelectionIntentService.Catalog
    public typealias Lookup = NativeLibrarySelectionIntentService.Lookup
    public struct OpenRequest: Sendable {
        public let requestID: UUID
        public let record: Record
        public let window: NativeIntentService.Destination
        public let expectedSnapshot: ActionBackendSnapshot
        init(record: Record, window: NativeIntentService.Destination, snapshot: ActionBackendSnapshot) {
            requestID = UUID(); self.record = record; self.window = window; expectedSnapshot = snapshot
        }
    }
    public typealias Read = @MainActor @Sendable (Lookup) throws -> Catalog
    public typealias Windows = @MainActor @Sendable () throws -> [NativeIntentService.Destination]
    public typealias Open = @MainActor @Sendable (OpenRequest) async throws -> UISceneAcknowledgement
    public typealias ValidateCompletion = @MainActor @Sendable (OpenRequest, UISceneReceipt) throws -> Void

    /// An effect followed by cancellation or failed validation retains its
    /// canonical outcome; this error is not a successful acknowledgement.
    public struct Failure: Error, Sendable {
        public let acknowledgement: UISceneAcknowledgement
        public let status: ActionStatus
        public let code: String
        public init(acknowledgement: UISceneAcknowledgement, underlying: any Error) {
            self.acknowledgement = acknowledgement
            let route = underlying as? UIRouteError
            status = route?.status ?? (underlying is CancellationError ? .cancelled : .failed)
            code = route?.code ?? (underlying is CancellationError ? "cancelled" : "native_effect_uncertain")
        }
    }

    private let read: Read
    private let readWindows: Windows
    private let navigate: Open
    private let validateCompletion: ValidateCompletion
    public init(read: @escaping Read, windows: @escaping Windows, navigate: @escaping Open,
                validateCompletion: @escaping ValidateCompletion) {
        self.read = read; readWindows = windows; self.navigate = navigate
        self.validateCompletion = validateCompletion
    }

    public func records(identifiers: [String]? = nil, matching query: String? = nil) throws -> [Record] {
        try Task.checkCancellation()
        try validateQuery(identifiers, query)
        let lookup: Lookup
        if let identifiers {
            for identifier in identifiers { _ = try decodeBook(identifier) }
            lookup = .identifiers(identifiers)
        } else if let query, !query.isEmpty { lookup = .matching(query) }
        else { lookup = .suggested }
        return try catalog(lookup).records.filter { $0.reference.kind == .book }
    }

    public func windows(identifiers: [String]? = nil, matching query: String? = nil) throws -> [NativeIntentService.Destination] {
        try Task.checkCancellation()
        try validateQuery(identifiers, query)
        let source = try catalog(.suggested)
        var values = try windows(source.snapshot)
        if let identifiers { values = values.filter { identifiers.contains($0.id) } }
        if let query, !query.isEmpty { values = values.filter { $0.title.localizedCaseInsensitiveContains(query) } }
        guard try catalog(.suggested).snapshot == source.snapshot else {
            throw UIRouteError(.staleState, "book_information_backend_changed")
        }
        return values
    }

    public func open(identifier: String, windowIdentifier: String) async throws -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let reference = try decodeBook(identifier)
        guard !windowIdentifier.isEmpty, windowIdentifier.utf8.count <= 512 else {
            throw UIRouteError(.failed, "invalid_book_information_selection")
        }
        let source = try catalog(.identifiers([identifier]))
        guard source.snapshot.backend == reference.backend else {
            throw UIRouteError(.requiresBackendSwitch, "book_information_backend_mismatch")
        }
        let matches = source.records.filter { $0.id == identifier && $0.reference == reference }
        let matchingWindows = try windows(source.snapshot).filter { $0.id == windowIdentifier }
        guard matches.count == 1, let record = matches.first,
              matchingWindows.count == 1, let window = matchingWindows.first,
              record.sceneID == window.sceneID else {
            throw UIRouteError(.staleState, "book_information_record_no_longer_available")
        }
        let current = try catalog(.identifiers([identifier]))
        guard current.snapshot == source.snapshot, current.records.contains(record) else {
            throw UIRouteError(.staleState, "book_information_source_changed")
        }
        let request = OpenRequest(record: record, window: window, snapshot: source.snapshot)
        // The host retains the already cached original path, actual BooksData
        // object, model, source publications and window BEFORE its first await.
        let acknowledgement = try await navigate(request)
        guard case .acknowledged(let receipt) = acknowledgement else { return acknowledgement }
        do {
            try Task.checkCancellation()
            guard receipt.requestId == request.requestID, receipt.route.requestId == request.requestID,
                  receipt.route.version == 1, receipt.route.state.version == 1,
                  receipt.backendSnapshot == request.expectedSnapshot,
                  receipt.sceneID == record.sceneID, receipt.sceneID == window.sceneID,
                  receipt.route.scene.kind == .specific, receipt.route.scene.sceneID == record.sceneID,
                  receipt.route.scene.expectedRevision == receipt.basedOnSceneRevision,
                  receipt.appliedSceneRevision > receipt.basedOnSceneRevision,
                  receipt.route.destination == Self.destination,
                  receipt.route.backend == reference.backend,
                  receipt.route.expectedBackendSnapshot == request.expectedSnapshot,
                  receipt.route.presentation.kind == .sheet, receipt.route.presentation.tabID == nil,
                  receipt.route.content == nil, receipt.route.focus == nil,
                  receipt.route.state.selectedItemID == record.itemID,
                  receipt.route.state.visibleComponents.isEmpty, receipt.route.state.expandedComponents.isEmpty,
                  receipt.route.state.sidebarVisible == nil, receipt.route.state.inspectorVisible == nil,
                  receipt.route.state.sheet == nil, receipt.route.state.scrollAnchor == nil,
                  receipt.route.state.privateState == nil, receipt.coreReceipt == nil else {
                throw UIRouteError(.failed, "native_effect_uncertain")
            }
            // Own sheet coverage legitimately retires Library discovery. The
            // same retained source and original book-sheet proof must finish;
            // rediscovery, a substitute row or a replacement sheet cannot join.
            try validateCompletion(request, receipt)
            try Task.checkCancellation()
        } catch { throw Failure(acknowledgement: acknowledgement, underlying: error) }
        return acknowledgement
    }

    private func decodeBook(_ identifier: String) throws -> NativeLibrarySelectionIntentService.Reference {
        let reference: NativeLibrarySelectionIntentService.Reference = try NativeReaderEntityIdentifier.decode(
            identifier, prefix: "maktabah.library-selection.v1.")
        guard reference.kind == .book else {
            throw UIRouteError(.failed, "book_information_requires_book")
        }
        return reference
    }
    private func validateQuery(_ identifiers: [String]?, _ query: String?) throws {
        guard identifiers == nil || identifiers!.count <= 64,
              query == nil || query!.utf8.count <= 512,
              identifiers == nil || query == nil else {
            throw UIRouteError(.failed, "invalid_book_information_query")
        }
    }
    private func catalog(_ lookup: Lookup) throws -> Catalog {
        let source = try read(lookup)
        guard source.records.count <= 512, Set(source.records.map(\.id)).count == source.records.count,
              Set(source.records.map(\.itemID)).count == source.records.count,
              source.records.allSatisfy({ $0.reference.backend == source.snapshot.backend }) else {
            throw UIRouteError(.failed, "invalid_library_selection_catalog")
        }
        for record in source.records {
            guard try Record(reference: record.reference, title: record.title, sceneID: record.sceneID) == record else {
                throw UIRouteError(.failed, "invalid_library_selection_identity")
            }
        }
        switch lookup {
        case .identifiers(let identifiers):
            guard source.records.allSatisfy({ identifiers.contains($0.id) }) else {
                throw UIRouteError(.failed, "invalid_library_selection_lookup")
            }
        case .matching(let query):
            guard source.records.allSatisfy({ $0.title.localizedCaseInsensitiveContains(query) }) else {
                throw UIRouteError(.failed, "invalid_library_selection_lookup")
            }
        case .suggested: break
        }
        try Task.checkCancellation()
        return source
    }
    private func windows(_ snapshot: ActionBackendSnapshot) throws -> [NativeIntentService.Destination] {
        let values = try readWindows()
        guard values.count <= 128, Set(values.map(\.id)).count == values.count else {
            throw UIRouteError(.failed, "invalid_live_intent_catalog")
        }
        return values.filter { $0.backend == snapshot.backend && $0.destination.rawValue == "native.library" && $0.component == nil }
    }
}
