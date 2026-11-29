#if os(iOS)
import AppIntents
import Foundation

/// Reuses the original Library item identity; discovery lists only real books.
public struct NativeBookInfoItemQuery: EntityStringQuery {
    @Dependency private var service: NativeBookInfoIntentService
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

public struct NativeBookInfoWindowQuery: EntityStringQuery {
    @Dependency private var service: NativeBookInfoIntentService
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

public struct OpenLibraryBookInformationIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open book information"
    public static let description = IntentDescription("Show the original information sheet for a book in the Library.")
    public static let supportedModes: IntentModes = .foreground
    @Parameter(title: "Book", query: NativeBookInfoItemQuery())
    public var book: NativeLibraryItemEntity
    @Parameter(title: "Library window", query: NativeBookInfoWindowQuery())
    public var window: NativeDestinationEntity
    @Dependency private var service: NativeBookInfoIntentService
    public static var parameterSummary: some ParameterSummary {
        Summary("Open book information") { \.$book; \.$window }
    }
    public init() {}
    public func perform() async throws -> some IntentResult {
        let acknowledgement = try await service.open(identifier: book.id, windowIdentifier: window.id)
        try NativeIntentOutcome.requireVisibleAcknowledgement(acknowledgement)
        return .result()
    }
}
#endif
