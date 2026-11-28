import Foundation
import OtzariaActionCore
import OtzariaUIRouting

/// References name original Inspector controls or loaded rows in one actual
/// Reader/window. They contain no note text, reference, repository or grant.
@MainActor public final class NativeInspectorSelectionIntentService {
    public static let destination = UIDestinationID(rawValue: "native.reader.inspector")!
    public enum Tool: String, Codable, Hashable, Sendable { case commentaries, links, notes }
    public enum Kind: String, Codable, Hashable, Sendable { case tool, commentaryGroup, source, note }
    public struct Reference: Codable, Equatable, Sendable {
        public let backend: ActionBackendID
        public let kind: Kind
        public let tool: Tool
        public let token: UUID
        public init(backend: ActionBackendID, kind: Kind, tool: Tool, token: UUID) {
            self.backend = backend; self.kind = kind; self.tool = tool; self.token = token
        }
    }
    public struct Record: Equatable, Sendable, Identifiable {
        public let id: String
        public let reference: Reference
        public let title: String
        public let sceneID: UIStableID
        public let itemID: UIStableID
        public init(reference: Reference, title: String, sceneID: UIStableID) throws {
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  title.unicodeScalars.count <= 256,
                  reference.kind != .commentaryGroup || reference.tool == .commentaries,
                  reference.kind != .note || reference.tool == .notes,
                  reference.kind != .source || reference.tool != .notes,
                  let itemID = UIStableID(rawValue: "inspector." + reference.kind.rawValue + "."
                    + reference.token.uuidString.lowercased()) else {
                throw UIRouteError(.failed, "invalid_inspector_record")
            }
            id = try NativeReaderEntityIdentifier.encode(reference, prefix: "maktabah.inspector-selection.v1.")
            self.reference = reference; self.title = title; self.sceneID = sceneID; self.itemID = itemID
        }
    }
    public struct Catalog: Sendable {
        public let snapshot: ActionBackendSnapshot
        public let records: [Record]
        public init(snapshot: ActionBackendSnapshot, records: [Record]) {
            self.snapshot = snapshot; self.records = records
        }
    }
    public struct Request: Sendable {
        public let requestID: UUID
        public let record: Record
        public let window: NativeIntentService.Destination
        public let snapshot: ActionBackendSnapshot
        init(record: Record, window: NativeIntentService.Destination, snapshot: ActionBackendSnapshot) {
            requestID = UUID(); self.record = record; self.window = window; self.snapshot = snapshot
        }
    }
    /// Preserve the actual canonical return when cancellation/source/shape
    /// validation refuses after a possible original effect. It is not success.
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
    public typealias Read = @MainActor @Sendable () throws -> Catalog
    public typealias Windows = @MainActor @Sendable () throws -> [NativeIntentService.Destination]
    /// The actual app return and its already-retained completion source travel
    /// together. This read-only check cannot authorize or repeat an effect.
    /// A failed, mismatched or recursively consumed check cannot be retried.
    @MainActor public final class Execution: Sendable {
        public let acknowledgement: UISceneAcknowledgement
        private let request: Request
        private let validateOriginalCompletion: @MainActor @Sendable () throws -> Void
        private enum Phase { case ready, validating, retired }
        private var phase: Phase = .ready

        public init(request: Request, acknowledgement: UISceneAcknowledgement,
                    validateCompletion: @escaping @MainActor @Sendable () throws -> Void) {
            self.request = request
            self.acknowledgement = acknowledgement
            validateOriginalCompletion = validateCompletion
        }

        fileprivate func validateCompletion(for value: Request,
                                             acknowledgement actual: UISceneAcknowledgement) throws {
            guard phase == .ready, value.requestID == request.requestID,
                  value.record == request.record, value.window == request.window,
                  value.snapshot == request.snapshot, actual == acknowledgement,
                  case .acknowledged = actual else {
                phase = .retired
                throw UIRouteError(.staleState, "inspector_completion_not_owned")
            }
            // Consume before calling the exact original source. Reentrant use
            // poisons this phase even when the nested error is caught.
            phase = .validating
            defer { phase = .retired }
            try validateOriginalCompletion()
            guard phase == .validating else {
                throw UIRouteError(.staleState, "inspector_completion_reentered")
            }
        }

        fileprivate func retireCompletion() { phase = .retired }
    }

    public typealias Reveal = @MainActor @Sendable (Request) async throws -> Execution
    private let read: Read
    private let readWindows: Windows
    private let revealOriginal: Reveal
    public init(read: @escaping Read, windows: @escaping Windows, reveal: @escaping Reveal) {
        self.read = read; readWindows = windows; revealOriginal = reveal
    }

    public func records(identifiers: [String]? = nil, matching query: String? = nil) throws -> [Record] {
        try Task.checkCancellation(); try validateQuery(identifiers, query)
        if let identifiers { for identifier in identifiers { _ = try decode(identifier) } }
        var records = try catalog().records
        if let identifiers { records = records.filter { identifiers.contains($0.id) } }
        if let query, !query.isEmpty { records = records.filter { $0.title.localizedCaseInsensitiveContains(query) } }
        return records
    }
    public func windows(identifiers: [String]? = nil, matching query: String? = nil) throws -> [NativeIntentService.Destination] {
        try Task.checkCancellation(); try validateQuery(identifiers, query)
        let source = try catalog()
        var values = try windows(source.snapshot)
        if let identifiers { values = values.filter { identifiers.contains($0.id) } }
        if let query, !query.isEmpty { values = values.filter { $0.title.localizedCaseInsensitiveContains(query) } }
        guard try catalog().snapshot == source.snapshot else {
            throw UIRouteError(.staleState, "inspector_backend_changed")
        }
        return values
    }
    public func reveal(identifier: String, windowIdentifier: String) async throws -> UISceneAcknowledgement {
        try Task.checkCancellation()
        let reference = try decode(identifier)
        guard !windowIdentifier.isEmpty, windowIdentifier.utf8.count <= 512 else {
            throw UIRouteError(.failed, "invalid_inspector_window")
        }
        let source = try catalog()
        guard source.snapshot.backend == reference.backend else {
            throw UIRouteError(.requiresBackendSwitch, "inspector_backend_mismatch")
        }
        let records = source.records.filter { $0.id == identifier && $0.reference == reference }
        let windows = try windows(source.snapshot).filter { $0.id == windowIdentifier }
        guard records.count == 1, let record = records.first,
              windows.count == 1, let window = windows.first, record.sceneID == window.sceneID else {
            throw UIRouteError(.staleState, "inspector_selection_no_longer_available")
        }
        let current = try catalog()
        guard current.snapshot == source.snapshot, current.records.contains(record) else {
            throw UIRouteError(.staleState, "inspector_selection_source_changed")
        }
        let request = Request(record: record, window: window, snapshot: source.snapshot)
        // The app retains this actual Reader/catalog/row before its first await.
        // The existing original Core transaction alone authorizes the reveal.
        let execution = try await revealOriginal(request)
        defer { execution.retireCompletion() }
        let result = execution.acknowledgement
        guard case .acknowledged(let receipt) = result else { return result }
        do {
            try Task.checkCancellation()
            guard receipt.requestId == request.requestID, receipt.route.requestId == request.requestID,
                  receipt.route.version == 1, receipt.route.state.version == 1,
                  receipt.backendSnapshot == request.snapshot,
                  receipt.sceneID == record.sceneID, receipt.sceneID == window.sceneID,
                  receipt.route.scene.kind == .specific, receipt.route.scene.sceneID == record.sceneID,
                  receipt.route.scene.expectedRevision == receipt.basedOnSceneRevision,
                  receipt.appliedSceneRevision > receipt.basedOnSceneRevision,
                  receipt.route.destination == Self.destination,
                  receipt.route.backend == reference.backend,
                  receipt.route.expectedBackendSnapshot == request.snapshot,
                  receipt.route.presentation.kind == .inspector, receipt.route.presentation.tabID == nil,
                  receipt.route.content == nil, receipt.route.focus == nil,
                  receipt.route.state.selectedItemID == record.itemID,
                  receipt.route.state.inspectorVisible == true,
                  receipt.route.state.visibleComponents.isEmpty, receipt.route.state.expandedComponents.isEmpty,
                  receipt.route.state.sidebarVisible == nil, receipt.route.state.sheet == nil,
                  receipt.route.state.scrollAnchor == nil, receipt.route.state.privateState == nil,
                  receipt.coreReceipt == nil else {
                throw UIRouteError(.failed, "native_effect_uncertain")
            }
            let after = try catalog()
            guard after.snapshot == source.snapshot, after.records.contains(record),
                  try self.windows(source.snapshot).contains(window) else {
                throw UIRouteError(.staleState, "inspector_completion_source_changed")
            }
            let final = try catalog()
            guard final.snapshot == source.snapshot, final.records.contains(record) else {
                throw UIRouteError(.staleState, "inspector_completion_source_changed")
            }
            try execution.validateCompletion(for: request, acknowledgement: result)
            try Task.checkCancellation()
        } catch { throw Failure(acknowledgement: result, underlying: error) }
        return result
    }
    private func decode(_ value: String) throws -> Reference {
        try NativeReaderEntityIdentifier.decode(value, prefix: "maktabah.inspector-selection.v1.")
    }
    private func validateQuery(_ ids: [String]?, _ query: String?) throws {
        guard ids == nil || ids!.count <= 64, query == nil || query!.utf8.count <= 512 else {
            throw UIRouteError(.failed, "invalid_inspector_query")
        }
    }
    private func catalog() throws -> Catalog {
        let source = try read()
        guard source.records.count <= 1_000,
              Set(source.records.map(\.id)).count == source.records.count,
              Set(source.records.map(\.itemID)).count == source.records.count,
              source.records.allSatisfy({ $0.reference.backend == source.snapshot.backend }) else {
            throw UIRouteError(.failed, "invalid_inspector_catalog")
        }
        for record in source.records {
            guard try Record(reference: record.reference, title: record.title, sceneID: record.sceneID) == record else {
                throw UIRouteError(.failed, "invalid_inspector_identity")
            }
        }
        return source
    }
    private func windows(_ snapshot: ActionBackendSnapshot) throws -> [NativeIntentService.Destination] {
        let values = try readWindows()
        guard values.count <= 128, Set(values.map(\.id)).count == values.count else {
            throw UIRouteError(.failed, "invalid_live_intent_catalog")
        }
        return values.filter { $0.backend == snapshot.backend && $0.destination == Self.destination && $0.component == nil }
    }
}
