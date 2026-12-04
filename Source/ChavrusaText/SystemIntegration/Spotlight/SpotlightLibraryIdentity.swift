import Foundation

/// The system identity belongs to a source and a work, never to a translated
/// title, tree occurrence, current window, or current reading position.
struct SpotlightLibraryIdentity: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case work, category }

    let kind: Kind
    let backend: BackendID
    let workKey: String?
    let categoryIDs: [String]

    static func work(_ locator: TextLocator) -> Self {
        Self(kind: .work, backend: locator.backend, workKey: locator.workKey, categoryIDs: [])
    }

    static func category(backend: BackendID, path: [String]) -> Self {
        Self(kind: .category, backend: backend, workKey: nil, categoryIDs: path)
    }

    // Source identifiers are opaque UTF-8. Swift String equality folds
    // canonically equivalent spellings, but their encoded system IDs differ.
    // Keep dictionary/set identity aligned with the bytes that Spotlight stores.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind &&
        lhs.backend == rhs.backend &&
        lhs.workKey.map { Data($0.utf8) } == rhs.workKey.map { Data($0.utf8) } &&
        lhs.categoryIDs.map { Data($0.utf8) } == rhs.categoryIDs.map { Data($0.utf8) }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(backend)
        hasher.combine(workKey.map { Data($0.utf8) })
        hasher.combine(categoryIDs.map { Data($0.utf8) })
    }

    private static let prefix = "maktabah.library.v1."

    var searchableIdentifier: String {
        // Every stored field is a non-failing JSON scalar/array. Sorted keys keep
        // the same identity across processes, launches and compiler releases.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try! encoder.encode(self)
        return Self.prefix + data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(searchableIdentifier: String) {
        guard searchableIdentifier.hasPrefix(Self.prefix), searchableIdentifier.utf8.count <= 32_768 else { return nil }
        var encoded = String(searchableIdentifier.dropFirst(Self.prefix.count))
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        guard let data = Data(base64Encoded: encoded),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              value.isValid, value.searchableIdentifier == searchableIdentifier else { return nil }
        self = value
    }

    private init(kind: Kind, backend: BackendID, workKey: String?, categoryIDs: [String]) {
        self.kind = kind
        self.backend = backend
        self.workKey = workKey
        self.categoryIDs = categoryIDs
    }

    var isValid: Bool {
        switch kind {
        case .work: return workKey?.isEmpty == false && categoryIDs.isEmpty
        case .category: return workKey == nil && !categoryIDs.isEmpty && categoryIDs.allSatisfy { !$0.isEmpty }
        }
    }
}

enum SpotlightLibraryError: LocalizedError, Sendable {
    case invalidIdentity, inconsistentSource, catalogLimitExceeded, cacheUnavailable, cacheVersionUnsupported
    case storage(Int32), missingItem

    var errorDescription: String? {
        switch self {
        case .invalidIdentity, .inconsistentSource, .missingItem:
            String(localized: "This library item is no longer available.", table: "SystemIntegration")
        case .catalogLimitExceeded:
            String(localized: "The library catalog could not be indexed completely.", table: "SystemIntegration")
        case .cacheUnavailable, .cacheVersionUnsupported, .storage:
            String(localized: "The library preview is not available right now.", table: "SystemIntegration")
        }
    }
}
