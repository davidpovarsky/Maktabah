#if os(iOS)
import AppIntents
import Foundation

public struct NativeLibraryQueryWindowQuery: EntityStringQuery {
    @Dependency private var service: NativeLibraryQueryIntentService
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

public struct NativeLibraryCategoryEntity: AppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Library category")
    public static let defaultQuery = NativeLibraryCategoryQuery()
    public let id: String
    public let title: String
    public init(id: String, title: String) { self.id = id; self.title = title }
    public var displayRepresentation: DisplayRepresentation {
        .init(title: LocalizedStringResource(stringLiteral: title))
    }
}
public struct NativeLibraryCategoryQuery: EntityStringQuery {
    @Dependency private var service: NativeLibraryQueryIntentService
    public init() {}
    public func entities(for identifiers: [String]) async throws -> [NativeLibraryCategoryEntity] {
        try await service.categories(identifiers: identifiers).map { .init(id: $0.id, title: $0.title) }
    }
    public func entities(matching string: String) async throws -> [NativeLibraryCategoryEntity] {
        try await service.categories(matching: string).map { .init(id: $0.id, title: $0.title) }
    }
    public func suggestedEntities() async throws -> [NativeLibraryCategoryEntity] {
        try await service.categories().map { .init(id: $0.id, title: $0.title) }
    }
}

public struct FilterLibraryIntent: AppIntent {
    public static let title: LocalizedStringResource = "Filter the library"
    public static let description = IntentDescription("Filter the original Library catalog in a selected visible window.")
    public static let supportedModes: IntentModes = .foreground
    @Parameter(title: "Library query") public var query: String
    @Parameter(title: "Category scope", query: NativeLibraryCategoryQuery()) public var category: NativeLibraryCategoryEntity?
    @Parameter(title: "Library window", query: NativeLibraryQueryWindowQuery())
    public var window: NativeDestinationEntity
    @Dependency private var service: NativeLibraryQueryIntentService
    public static var parameterSummary: some ParameterSummary {
        Summary("Filter the library") { \.$query; \.$category; \.$window }
    }
    public init() {}
    public func perform() async throws -> some IntentResult {
        let acknowledgement = try await service.apply(query: query, categoryScopeIdentifier: category?.id, windowIdentifier: window.id)
        try NativeIntentOutcome.requireVisibleAcknowledgement(acknowledgement)
        return .result()
    }
}
#endif
