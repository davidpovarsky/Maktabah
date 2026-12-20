#if os(iOS) && canImport(AppIntents)
import AppIntents
import Foundation
import OtzariaActionCore
import MaktabahBackgroundCore

enum MaktabahLibrarySource: String, AppEnum {
    case otzaria, sefaria, sefariaEmbedded
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Library", table: "SystemIntegration"))
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .otzaria: .init(title: LocalizedStringResource("Otzaria", table: "SystemIntegration")),
        .sefaria: .init(title: LocalizedStringResource("Sefaria (Legacy)", table: "SystemIntegration")),
        .sefariaEmbedded: .init(title: LocalizedStringResource("Sefaria", table: "SystemIntegration"))
    ]
    var backend: BackendID {
        switch self { case .otzaria: .otzaria; case .sefaria: .sefaria; case .sefariaEmbedded: .sefariaEmbedded }
    }
    var actionBackend: ActionBackendID { ActionAppIdentityBridge.actionBackend(backend) }
    init(_ backend: ActionBackendID) {
        switch backend { case .otzaria: self = .otzaria; case .sefaria: self = .sefaria; case .sefariaEmbedded: self = .sefariaEmbedded }
    }
}

enum MaktabahBackgroundSearchMode: String, AppEnum {
    case phrase, contains, or, near
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Search Mode", table: "SystemIntegration"))
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .phrase: .init(title: LocalizedStringResource("Phrase", table: "SystemIntegration")),
        .contains: .init(title: LocalizedStringResource("All Words", table: "SystemIntegration")),
        .or: .init(title: LocalizedStringResource("Any Word", table: "SystemIntegration")),
        .near: .init(title: LocalizedStringResource("Nearby Words", table: "SystemIntegration"))
    ]
    var source: ActionSearchQuery.Mode {
        switch self { case .phrase: .phrase; case .contains: .contains; case .or: .or; case .near: .near }
    }
}

struct MaktabahBackgroundBookEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Book", table: "SystemIntegration"))
    static let defaultQuery = MaktabahBackgroundBookQuery()
    let id: String
    @Property(title: LocalizedStringResource("Title", table: "SystemIntegration")) var name: String
    @Property(title: LocalizedStringResource("Library", table: "SystemIntegration")) var library: MaktabahLibrarySource
    @Property(title: LocalizedStringResource("Category", table: "SystemIntegration")) var category: String

    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)", subtitle: "\(category)") }
    #if !MAKTABAH_EXTENSION || MAAYANOT_SYSTEM_ACTIONS
    @DeferredProperty(title: "iTorah Actions") var actionsFile: IntentFile? {
        get async throws {
            let identifier = self.id
            let source = self.library.rawValue
            return try await MaayanotActions.export(id: identifier, kind: "book", source: source) {
                let items = try await MaktabahBackgroundBookQuery().entities(for: [identifier])
                guard let item = items.first else { throw MaayanotActions.Failure.sourceChanged }
                return (item.id, item.library.rawValue, item.name, item.category)
            }
        }
    }
    #endif
    var reference: ActionWorkRef { get throws { try BackgroundEntityIdentity.decodeWork(id) } }

    init(work: LibraryWork) throws {
        let reference = ActionWorkRef(backend: ActionAppIdentityBridge.actionBackend(work.locator.backend),
                                      workKey: work.locator.workKey)
        try self.init(reference: reference,
            name: LibraryPresentationPolicy.prefersHebrew() ? work.heTitle ?? work.title : work.title,
            category: work.categories.joined(separator: " › "))
    }

    /// Metadata-only construction from a validated original catalog projection.
    /// Uses the same stable identity and query as Shortcuts; no title resolution.
    init(reference: ActionWorkRef, name: String, category: String) throws {
        id = try BackgroundEntityIdentity.work(reference)
        self.name = name
        library = .init(reference.backend)
        self.category = category
    }
}

struct MaktabahBackgroundLocationEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Passage", table: "SystemIntegration"))
    static let defaultQuery = MaktabahBackgroundLocationQuery()
    let id: String
    @Property(title: LocalizedStringResource("Reference", table: "SystemIntegration")) var name: String
    @Property(title: LocalizedStringResource("Library", table: "SystemIntegration")) var library: MaktabahLibrarySource
    @Property(title: LocalizedStringResource("Excerpt", table: "SystemIntegration")) var excerpt: String

    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)", subtitle: "\(excerpt)") }
    #if !MAKTABAH_EXTENSION || MAAYANOT_SYSTEM_ACTIONS
    @DeferredProperty(title: "iTorah Actions") var actionsFile: IntentFile? {
        get async throws {
            let identifier = self.id
            let source = self.library.rawValue
            return try await MaayanotActions.export(id: identifier, kind: "location", source: source) {
                let items = try await MaktabahBackgroundLocationQuery().entities(for: [identifier])
                guard let item = items.first else { throw MaayanotActions.Failure.sourceChanged }
                return (item.id, item.library.rawValue, item.name, item.excerpt)
            }
        }
    }
    #endif
    var reference: ActionTextRef { get throws { try BackgroundEntityIdentity.decodeLocation(id) } }

    init(reference: ActionTextRef, title: String, excerpt: String = "") throws {
        id = try BackgroundEntityIdentity.location(reference)
        name = title
        library = .init(reference.backend)
        self.excerpt = String(excerpt.readerPlainText.prefix(1_000))
    }
}

/// Suggestions use only the selected library; explicit action inputs always
/// carry their own source. No query silently switches the app's backend.
@MainActor
private enum MaktabahBackgroundPickerSource {
    static var selected: BackendID {
        let shared = UserDefaults(suiteName: ITorahSharedContainer.chavrusaTextAppGroupIdentifier)
        let raw = shared?.string(forKey: BackendCoordinator.selectionDefaultsKey)
            ?? UserDefaults.standard.string(forKey: BackendCoordinator.selectionDefaultsKey)
        return raw.flatMap(BackendID.init(rawValue:)) ?? .otzaria
    }
}

struct MaktabahBackgroundBookQuery: EntityStringQuery {
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @MainActor func entities(for identifiers: [String]) async throws -> [MaktabahBackgroundBookEntity] {
        try Task.checkCancellation()
        var result: [MaktabahBackgroundBookEntity] = []
        for id in identifiers {
            try Task.checkCancellation()
            let ref = try BackgroundEntityIdentity.decodeWork(id)
            let work = try await MaktabahBackgroundLibraryService.shared.work(for: ref)
            try Task.checkCancellation()
            result.append(try .init(work: work))
        }
        try Task.checkCancellation()
        return result
    }
    @MainActor func entities(matching string: String) async throws -> [MaktabahBackgroundBookEntity] {
        try Task.checkCancellation()
        let works = try await MaktabahBackgroundLibraryService.shared
            .books(matching: string, backend: MaktabahBackgroundPickerSource.selected)
        try Task.checkCancellation()
        let result = try works.map { try MaktabahBackgroundBookEntity(work: $0) }
        try Task.checkCancellation()
        return result
    }
    @MainActor func suggestedEntities() async throws -> [MaktabahBackgroundBookEntity] {
        try Task.checkCancellation()
        let works = try await MaktabahBackgroundLibraryService.shared
            .books(in: MaktabahBackgroundPickerSource.selected, limit: 20)
        try Task.checkCancellation()
        let result = try works.map { try MaktabahBackgroundBookEntity(work: $0) }
        try Task.checkCancellation()
        return result
    }
}

struct MaktabahBackgroundLocationQuery: EntityStringQuery {
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension
    @MainActor func entities(for identifiers: [String]) async throws -> [MaktabahBackgroundLocationEntity] {
        try Task.checkCancellation()
        var result: [MaktabahBackgroundLocationEntity] = []
        for id in identifiers {
            try Task.checkCancellation()
            let ref = try BackgroundEntityIdentity.decodeLocation(id)
            let section = try await MaktabahBackgroundLibraryService.shared.sourceText(at: ref, maximumSegments: 32)
            try Task.checkCancellation()
            let segment = section.segments.first(where: { $0.locator == ref }) ?? section.segments.first
            result.append(try .init(reference: ref, title: section.displayRef, excerpt: segment?.sourceText ?? ""))
        }
        try Task.checkCancellation()
        return result
    }
    @MainActor func entities(matching string: String) async throws -> [MaktabahBackgroundLocationEntity] {
        try Task.checkCancellation()
        let locations = try await MaktabahBackgroundLibraryService.shared
            .resolveReference(string, backend: MaktabahBackgroundPickerSource.selected)
        try Task.checkCancellation()
        let result = try locations.map {
            try MaktabahBackgroundLocationEntity(reference: $0.reference, title: $0.title ?? string)
        }
        try Task.checkCancellation()
        return result
    }
    func suggestedEntities() async throws -> [MaktabahBackgroundLocationEntity] {
        try Task.checkCancellation()
        return []
    }
}
#endif
