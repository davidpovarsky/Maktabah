#if os(iOS)
import AppIntents
import Foundation

public struct NativeInspectorSelectionEntity: AppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Inspector selection")
    public static let defaultQuery = NativeInspectorSelectionQuery()
    public let id: String
    public let title: String
    public init(id: String, title: String) { self.id = id; self.title = title }
    public var displayRepresentation: DisplayRepresentation {
        .init(title: LocalizedStringResource(stringLiteral: title))
    }
}

public struct NativeInspectorSelectionQuery: EntityStringQuery {
    @Dependency private var service: NativeInspectorSelectionIntentService
    public init() {}
    public func entities(for identifiers: [String]) async throws -> [NativeInspectorSelectionEntity] {
        try await service.records(identifiers: identifiers).map { .init(id: $0.id, title: $0.title) }
    }
    public func entities(matching string: String) async throws -> [NativeInspectorSelectionEntity] {
        try await service.records(matching: string).map { .init(id: $0.id, title: $0.title) }
    }
    public func suggestedEntities() async throws -> [NativeInspectorSelectionEntity] {
        try await service.records().map { .init(id: $0.id, title: $0.title) }
    }
}

public struct NativeInspectorWindowQuery: EntityStringQuery {
    @Dependency private var service: NativeInspectorSelectionIntentService
    public init() {}
    public func entities(for identifiers: [String]) async throws -> [NativeDestinationEntity] {
        try await service.windows(identifiers: identifiers).map { .init(id: $0.id, title: $0.title) }
    }
    public func entities(matching string: String) async throws -> [NativeDestinationEntity] {
        try await service.windows(matching: string).map { .init(id: $0.id, title: $0.title) }
    }
    public func suggestedEntities() async throws -> [NativeDestinationEntity] {
        try await service.windows().map { .init(id: $0.id, title: $0.title) }
    }
}

public struct RevealInspectorSelectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Show Inspector selection"
    public static let description = IntentDescription("Reveal an existing Inspector tool or loaded row in its original Reader.")
    public static let supportedModes: IntentModes = .foreground
    @Parameter(title: "Inspector selection", query: NativeInspectorSelectionQuery())
    public var selection: NativeInspectorSelectionEntity
    @Parameter(title: "Inspector window", query: NativeInspectorWindowQuery())
    public var window: NativeDestinationEntity
    @Dependency private var service: NativeInspectorSelectionIntentService
    public static var parameterSummary: some ParameterSummary {
        Summary("Show Inspector selection") { \.$selection; \.$window }
    }
    public init() {}
    public func perform() async throws -> some IntentResult {
        let acknowledgement = try await service.reveal(identifier: selection.id, windowIdentifier: window.id)
        try NativeIntentOutcome.requireVisibleAcknowledgement(acknowledgement)
        return .result()
    }
}
#endif
