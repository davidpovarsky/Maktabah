#if os(iOS)
import AppIntents
import Foundation

public struct NativeLibraryItemEntity: AppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Library item")
    public static let defaultQuery = NativeLibraryItemQuery()
    public let id: String
    public let title: String
    public init(id: String, title: String) { self.id = id; self.title = title }
    public var displayRepresentation: DisplayRepresentation {
        .init(title: LocalizedStringResource(stringLiteral: title))
    }
}

public struct NativeLibraryItemQuery: EntityStringQuery {
    @Dependency private var service: NativeLibrarySelectionIntentService
    public init() {}
    public func entities(for identifiers: [String]) async throws -> [NativeLibraryItemEntity] {
        try await service.records(identifiers: identifiers).map { .init(id: $0.id, title: $0.title) }
    }
    public func entities(matching string: String) async throws -> [NativeLibraryItemEntity] {
        try await service.records(matching: string).map { .init(id: $0.id, title: $0.title) }
    }
    public func suggestedEntities() async throws -> [NativeLibraryItemEntity] {
        try await service.records().map { .init(id: $0.id, title: $0.title) }
    }
}

public struct NativeLibraryWindowQuery: EntityStringQuery {
    @Dependency private var service: NativeLibrarySelectionIntentService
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

public struct RevealLibraryItemIntent: AppIntent {
    public static let title: LocalizedStringResource = "Reveal a library item"
    public static let description = IntentDescription("Reveal a category or book row in its original Library list.")
    public static let supportedModes: IntentModes = .foreground
    @Parameter(title: "Library item", query: NativeLibraryItemQuery())
    public var item: NativeLibraryItemEntity
    @Parameter(title: "Library window", query: NativeLibraryWindowQuery())
    public var window: NativeDestinationEntity
    @Dependency private var service: NativeLibrarySelectionIntentService
    public static var parameterSummary: some ParameterSummary {
        Summary("Reveal a library item") { \.$item; \.$window }
    }
    public init() {}
    public func perform() async throws -> some IntentResult {
        let acknowledgement = try await service.reveal(identifier: item.id, windowIdentifier: window.id)
        try NativeIntentOutcome.requireVisibleAcknowledgement(acknowledgement)
        return .result()
    }
}
#endif
