import Foundation
import OtzariaActionCore
import OtzariaUIRouting

/// Private foreground input to the ORIGINAL Library filter. The query lives
/// only in this request and the original model, never in route state or a URL.
@MainActor public final class NativeLibraryQueryIntentService {
    public static let destination = UIDestinationID(rawValue: "native.library.query")!
    public typealias Lookup = NativeLibrarySelectionIntentService.Lookup
    public struct ScopeReference: Codable, Sendable, Equatable {
        public let backend: ActionBackendID
        public let token: UUID
        public init(backend: ActionBackendID, token: UUID) { self.backend = backend; self.token = token }
    }
    /// Metadata from an exact unfiltered canonical category occurrence. A row
    /// copied/pruned for the currently displayed query is never a scope source.
    public struct ScopeRecord: Sendable, Equatable, Identifiable {
        public let id: String
        public let reference: ScopeReference
        public let title: String
        public let sceneID: UIStableID
        public init(reference: ScopeReference, title: String, sceneID: UIStableID) throws {
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  title.unicodeScalars.count <= 256 else {
                throw UIRouteError(.failed, "invalid_library_query_category")
            }
            id = try NativeReaderEntityIdentifier.encode(reference, prefix: "maktabah.library-query-category.v1.")
            self.reference = reference; self.title = title; self.sceneID = sceneID
        }
    }
    public struct ScopeCatalog: Sendable {
        public let snapshot: ActionBackendSnapshot
        public let records: [ScopeRecord]
        public init(snapshot: ActionBackendSnapshot, records: [ScopeRecord]) {
            self.snapshot = snapshot; self.records = records
        }
    }
    public struct OpenRequest: Sendable {
        public let requestID: UUID
        public let query: String
        public let scope: ScopeRecord?
        public let window: NativeIntentService.Destination
        public let expectedSnapshot: ActionBackendSnapshot
        init(query: String, scope: ScopeRecord?, window: NativeIntentService.Destination, snapshot: ActionBackendSnapshot) {
            requestID = UUID(); self.query = query; self.scope = scope; self.window = window; expectedSnapshot = snapshot
        }
    }
    public typealias Snapshot = @MainActor @Sendable () throws -> ActionBackendSnapshot
    public typealias Scopes = @MainActor @Sendable (Lookup) throws -> ScopeCatalog
    public typealias Windows = @MainActor @Sendable () throws -> [NativeIntentService.Destination]
    /// The actual native return carries a one-shot check of its SAME original
    /// completed owner. Metadata rediscovery cannot replace that source.
    @MainActor public final class Execution: Sendable {
        public let acknowledgement: UISceneAcknowledgement
        private let request: OpenRequest
        private let validateOriginalCompletion: @MainActor @Sendable () throws -> Void
        private enum Phase { case ready, validating, retired }
        private var phase = Phase.ready
        public init(request: OpenRequest, acknowledgement: UISceneAcknowledgement,
                    validateCompletion: @escaping @MainActor @Sendable () throws -> Void) {
            self.request = request; self.acknowledgement = acknowledgement
            validateOriginalCompletion = validateCompletion
        }
        fileprivate func validateCompletion(for value: OpenRequest, acknowledgement actual: UISceneAcknowledgement) throws {
            guard phase == .ready, value.requestID == request.requestID,
                  value.query.utf8.elementsEqual(request.query.utf8), value.scope == request.scope, value.window == request.window,
                  value.expectedSnapshot == request.expectedSnapshot, actual == acknowledgement,
                  case .acknowledged = actual else {
                phase = .retired
                throw UIRouteError(.staleState, "library_query_completion_not_owned")
            }
            phase = .validating
            defer { phase = .retired }
            try validateOriginalCompletion()
            guard phase == .validating else {
                throw UIRouteError(.staleState, "library_query_completion_reentered")
            }
        }
        fileprivate func retireCompletion() { phase = .retired }
    }
    public typealias Open = @MainActor @Sendable (OpenRequest) async throws -> Execution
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
    private let snapshot: Snapshot
    private let readWindows: Windows
    private let readScopes: Scopes
    private let navigate: Open
    public init(snapshot: @escaping Snapshot, scopes: @escaping Scopes, windows: @escaping Windows, navigate: @escaping Open) {
        self.snapshot = snapshot; readScopes = scopes; readWindows = windows; self.navigate = navigate
    }

    public func windows(identifiers: [String]? = nil, matching query: String? = nil) throws
        -> [NativeIntentService.Destination] {
        try Task.checkCancellation()
        guard identifiers == nil || identifiers!.count <= 64,
              query == nil || query!.utf8.count <= 512 else {
            throw UIRouteError(.failed, "invalid_library_query_window_lookup")
        }
        let source = try snapshot()
        var values = try windowValues(source)
        if let identifiers { values = values.filter { identifiers.contains($0.id) } }
        if let query, !query.isEmpty { values = values.filter { $0.title.localizedCaseInsensitiveContains(query) } }
        guard try snapshot() == source else { throw UIRouteError(.staleState, "library_query_backend_changed") }
        try Task.checkCancellation()
        return values
    }

    public func categories(identifiers: [String]? = nil, matching query: String? = nil) throws -> [ScopeRecord] {
        try Task.checkCancellation()
        guard identifiers == nil || identifiers!.count <= 64,
              query == nil || query!.utf8.count <= 512, identifiers == nil || query == nil else {
            throw UIRouteError(.failed, "invalid_library_query_category_lookup")
        }
        let lookup: Lookup
        if let identifiers {
            for id in identifiers {
                let _: ScopeReference = try NativeReaderEntityIdentifier.decode(id, prefix: "maktabah.library-query-category.v1.")
            }
            lookup = .identifiers(identifiers)
        } else if let query, !query.isEmpty { lookup = .matching(query) }
        else { lookup = .suggested }
        let source = try readScopes(lookup)
        guard source.records.count <= 512, Set(source.records.map(\.id)).count == source.records.count,
              source.records.allSatisfy({ $0.reference.backend == source.snapshot.backend }),
              try snapshot() == source.snapshot else {
            throw UIRouteError(.staleState, "library_query_category_catalog_changed")
        }
        for record in source.records {
            guard try ScopeRecord(reference: record.reference, title: record.title, sceneID: record.sceneID) == record else {
                throw UIRouteError(.failed, "invalid_library_query_category_identity")
            }
        }
        switch lookup {
        case .identifiers(let ids):
            guard source.records.allSatisfy({ ids.contains($0.id) }) else {
                throw UIRouteError(.failed, "invalid_library_query_category_lookup")
            }
        case .matching(let query):
            guard source.records.allSatisfy({ $0.title.localizedCaseInsensitiveContains(query) }) else {
                throw UIRouteError(.failed, "invalid_library_query_category_lookup")
            }
        case .suggested: break
        }
        guard try snapshot() == source.snapshot else { throw UIRouteError(.staleState, "library_query_backend_changed") }
        try Task.checkCancellation()
        return source.records
    }

    /// Empty text clears the ORIGINAL query. An optional canonical category
    /// scopes its original base; nil restores a prior private scope's base.
    public func apply(query: String, categoryScopeIdentifier: String? = nil,
                      windowIdentifier: String) async throws -> UISceneAcknowledgement {
        try Task.checkCancellation()
        guard query.count <= 1_000, query.utf8.count <= 4_000 else {
            throw UIRouteError(.failed, "invalid_library_query")
        }
        guard !windowIdentifier.isEmpty, windowIdentifier.utf8.count <= 512 else {
            throw UIRouteError(.failed, "invalid_library_query_window")
        }
        let source = try snapshot()
        let matches = try windowValues(source).filter { $0.id == windowIdentifier }
        guard matches.count == 1, let window = matches.first else {
            throw UIRouteError(.staleState, "library_query_window_no_longer_available")
        }
        guard try snapshot() == source else { throw UIRouteError(.staleState, "library_query_backend_changed") }
        var scope: ScopeRecord?
        if let id = categoryScopeIdentifier {
            let matches = try categories(identifiers: [id])
            guard matches.count == 1, let category = matches.first,
                  category.sceneID == window.sceneID, category.reference.backend == source.backend else {
                throw UIRouteError(.staleState, "library_query_category_no_longer_available")
            }
            guard try categories(identifiers: [id]).contains(category), try snapshot() == source else {
                throw UIRouteError(.staleState, "library_query_category_source_changed")
            }
            scope = category
        }
        let request = OpenRequest(query: query, scope: scope, window: window, snapshot: source)
        let execution = try await navigate(request)
        defer { execution.retireCompletion() }
        let result = execution.acknowledgement
        guard case .acknowledged(let receipt) = result else { return result }
        do {
            try Task.checkCancellation()
            guard receipt.requestId == request.requestID, receipt.route.requestId == request.requestID,
                  receipt.route.version == 1, receipt.route.state.version == 1,
                  receipt.backendSnapshot == source, receipt.route.backend == source.backend,
                  receipt.route.expectedBackendSnapshot == source,
                  receipt.sceneID == window.sceneID, receipt.route.scene.kind == .specific,
                  receipt.route.scene.sceneID == window.sceneID,
                  receipt.route.scene.expectedRevision == receipt.basedOnSceneRevision,
                  receipt.appliedSceneRevision > receipt.basedOnSceneRevision,
                  receipt.route.destination == Self.destination,
                  receipt.route.presentation.kind == .currentTab, receipt.route.presentation.tabID == nil,
                  receipt.route.content == nil, receipt.route.focus == nil,
                  receipt.route.state.selectedItemID == nil,
                  receipt.route.state.visibleComponents.isEmpty, receipt.route.state.expandedComponents.isEmpty,
                  receipt.route.state.sidebarVisible == nil, receipt.route.state.inspectorVisible == nil,
                  receipt.route.state.sheet == nil, receipt.route.state.scrollAnchor == nil,
                  receipt.route.state.privateState == nil, receipt.coreReceipt == nil else {
                throw UIRouteError(.failed, "native_effect_uncertain")
            }
            guard try snapshot() == source, try windowValues(source).contains(window),
                  try snapshot() == source else {
                throw UIRouteError(.staleState, "library_query_completion_source_changed")
            }
            try execution.validateCompletion(for: request, acknowledgement: result)
            try Task.checkCancellation()
        } catch { throw Failure(acknowledgement: result, underlying: error) }
        return result
    }

    private func windowValues(_ source: ActionBackendSnapshot) throws -> [NativeIntentService.Destination] {
        let values = try readWindows()
        guard values.count <= 128, Set(values.map(\.id)).count == values.count else {
            throw UIRouteError(.failed, "invalid_live_intent_catalog")
        }
        return values.filter {
            $0.backend == source.backend && $0.destination.rawValue == "native.library" && $0.component == nil
        }
    }
}
