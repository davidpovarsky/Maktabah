#if canImport(CoreSpotlight)
import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

actor CoreSpotlightLibrarySink: SpotlightIndexSink {
    static let indexName = "MaktabahLibraryV1"
    static let contentTypeIdentifier = "com.davidpovarsky.chavrusatext.library-item"
    private let index: CSSearchableIndex

    init(index: CSSearchableIndex) { self.index = index }

    func upsert(_ items: [SpotlightLibraryItem]) async throws {
        let contentType = UTType(exportedAs: Self.contentTypeIdentifier, conformingTo: .content)
        let searchable = items.map { item in
            let attributes = CSSearchableItemAttributeSet(contentType: contentType)
            attributes.title = item.title
            attributes.displayName = item.title
            attributes.alternateNames = item.alternateTitle.map { [$0] }
            attributes.contentDescription = item.summary
                ?? item.categoryTitles.first?.joined(separator: " › ")
            attributes.keywords = item.keywords
            attributes.contentType = contentType.identifier
            let result = CSSearchableItem(uniqueIdentifier: item.id, domainIdentifier: item.domain, attributeSet: attributes)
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
