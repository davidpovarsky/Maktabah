#if canImport(CoreSpotlight)
import CoreSpotlight
import Foundation
import UniformTypeIdentifiers
#if os(iOS)
import AppIntents
import OtzariaActionCore
#endif

actor CoreSpotlightLibrarySink: SpotlightIndexSink {
    static let indexName = "MaktabahLibraryV1"
    static let contentTypeIdentifier = "com.davidpovarsky.chavrusatext.library-item"
    private let index: CSSearchableIndex

    init(delegate: any CSSearchableIndexDelegate & Sendable) {
        let index = CSSearchableIndex(name: Self.indexName, protectionClass: .completeUntilFirstUserAuthentication)
        index.indexDelegate = delegate
        self.index = index
    }

    func upsert(_ items: [SpotlightLibraryItem]) async throws {
        let contentType = UTType(exportedAs: Self.contentTypeIdentifier, conformingTo: .content)
        let searchable = try items.map { item in
            let attributes = CSSearchableItemAttributeSet(contentType: contentType)
            attributes.title = item.sourceQualifiedTitle
            attributes.displayName = item.sourceQualifiedTitle
            attributes.alternateNames = [item.title, item.alternateTitle].compactMap { $0 }
            let detail = item.summary ?? item.categoryTitles.first?.joined(separator: " › ")
            attributes.contentDescription = [item.sourceDisplayName, detail]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            attributes.keywords = item.keywords
            attributes.contentType = contentType.identifier
            let result = CSSearchableItem(uniqueIdentifier: item.id, domainIdentifier: item.domain, attributeSet: attributes)
            #if os(iOS)
            if item.identity.kind == .work, let locator = item.locator {
                let reference = ActionWorkRef(
                    backend: ActionAppIdentityBridge.actionBackend(locator.backend),
                    workKey: locator.workKey)
                let entity = try MaktabahBackgroundBookEntity(reference: reference,
                    name: item.sourceQualifiedTitle, category: item.categoryTitles.first?.joined(separator: " / ") ?? "")
                result.associateAppEntity(entity)
            }
            #endif
            // The source lifecycle, explicit reconciliation and system reindex
            // callbacks own removal. The default one-month expiry would erase
            // an otherwise unchanged library while the app is seldom opened.
            result.expirationDate = .distantFuture
            return result
        }
        try await index.indexSearchableItems(searchable)
    }

    func delete(_ identifiers: [String]) async throws {
        try await index.deleteSearchableItems(withIdentifiers: identifiers)
    }
}
#endif
