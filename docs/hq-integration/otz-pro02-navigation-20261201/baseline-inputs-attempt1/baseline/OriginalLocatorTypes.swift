import Foundation

enum BackendID: String, Codable, CaseIterable, Identifiable, Sendable {
    case otzaria
    case sefaria
    case sefariaEmbedded

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .otzaria: return "אוצריא"
        case .sefaria: return "ספריא (ישן)"
        case .sefariaEmbedded: return "ספריא"
        }
    }

    var englishDisplayName: String {
        switch self {
        case .otzaria: return "Otzaria"
        case .sefaria: return "Sefaria (Legacy)"
        case .sefariaEmbedded: return "Sefaria"
        }
    }
}

struct BackendCapabilities: OptionSet, Codable, Sendable {
    let rawValue: Int

    static let catalog = Self(rawValue: 1 << 0)
    static let reading = Self(rawValue: 1 << 1)
    static let navigation = Self(rawValue: 1 << 2)
    static let search = Self(rawValue: 1 << 3)
    static let authors = Self(rawValue: 1 << 4)
    static let links = Self(rawValue: 1 << 5)
    static let versions = Self(rawValue: 1 << 6)
    static let offlineLibrary = Self(rawValue: 1 << 7)
    static let offlineSearch = Self(rawValue: 1 << 8)
    static let workMetadata = Self(rawValue: 1 << 9)
}

enum TextPosition: Codable, Hashable, Sendable, CustomStringConvertible {
    case legacyLine(Int)
    case canonicalRef(String)

    private enum CodingKeys: String, CodingKey { case kind, integer, string }
    private enum Kind: String, Codable { case legacyLine, canonicalRef }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .legacyLine: self = .legacyLine(try values.decode(Int.self, forKey: .integer))
        case .canonicalRef: self = .canonicalRef(try values.decode(String.self, forKey: .string))
        }
    }

    var description: String {
        switch self {
        case .legacyLine(let value): return "line:\(value)"
        case .canonicalRef(let value): return value
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .legacyLine(let value):
            try values.encode(Kind.legacyLine, forKey: .kind)
            try values.encode(value, forKey: .integer)
        case .canonicalRef(let value):
            try values.encode(Kind.canonicalRef, forKey: .kind)
            try values.encode(value, forKey: .string)
        }
    }
}

struct TextLocator: Codable, Hashable, Sendable {
    let backend: BackendID
    let workKey: String
    let position: TextPosition

    var persistenceKey: String {
        let positionKey: String
        switch position {
        case .legacyLine(let value): positionKey = "line:\(value)"
        case .canonicalRef(let value): positionKey = "ref:\(value)"
        }
        return "\(backend.rawValue)|\(workKey)|\(positionKey)"
    }
}

/// A canonical reader destination: load the section, optionally focus on a
/// specific segment within it.  Used by TOC, search-hit-to-reader routing,
/// and history restoration.
struct LibraryReaderDestination: Codable, Hashable, Sendable {
    /// The section to load (e.g., "Genesis 1" or a reading-unit locator).
    let sectionLocator: TextLocator
    /// An optional segment within the section to highlight/scroll to
    /// (e.g., "Genesis 1:3" or a specific line index).
    let focusLocator: TextLocator?
}

/// A navigable unit within a work, supplied by the backend provider.
/// The bottom-bar navigator uses these to show a picker/stepper of
/// chapters, folios, or reading-units instead of the legacy part/page sliders.
struct LibraryNavigationItem: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let title: String
    let index: Int

    var id: String { locator.persistenceKey }
}

enum LibraryReadingUnitPolicy {
    static func isWorkRoot(_ locator: TextLocator) -> Bool {
        switch locator.position {
        case .canonicalRef(let ref):
            return ref == locator.workKey
        case .legacyLine(let line):
            return line == 0
        }
    }

    static func resolve(_ locator: TextLocator, navigationItems: [LibraryNavigationItem]) throws -> TextLocator {
        guard isWorkRoot(locator) else { return locator }
        guard let first = navigationItems.first(where: { !isWorkRoot($0.locator) }) else {
            throw LibraryBackendError.invalidResponse("work root has no bounded reading unit")
        }
        return first.locator
    }

    static func requiresBoundedResolution(_ locator: TextLocator, hasExplicitLocator: Bool) -> Bool {
        isWorkRoot(locator) && !hasExplicitLocator
    }

    static func preferringRecent(_ locator: TextLocator, recentLocator: TextLocator?) -> TextLocator {
        guard isWorkRoot(locator), let recentLocator,
              recentLocator.backend == locator.backend,
              recentLocator.workKey == locator.workKey,
              !isWorkRoot(recentLocator) else { return locator }
        return recentLocator
    }
}

struct LibraryWork: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let title: String
    let heTitle: String?
    let categories: [String]
    let description: String?
    /// Backend-authored path used for scoped search. This must come from the
    /// backend catalog rather than localized presentation category labels.
    var searchPath: String? = nil

    var id: String { locator.persistenceKey }
}

