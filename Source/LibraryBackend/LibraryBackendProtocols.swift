import Foundation

protocol LibraryCatalogProviding: Sendable {
    func catalog(forceRefresh: Bool) async throws -> [LibraryCatalogNode]
}

/// A result-bound completeness witness for reconciliation consumers. Ordinary
/// catalog discovery may still return an installed subset.
struct LibraryCatalogSnapshot: Sendable {
    enum Origin: Sendable {
        /// The original source provider's complete catalog, including its cache.
        case sourceCatalog
        /// A previously retained complete source catalog.
        case retainedSnapshot
        /// Only available installed work indexes; omissions are not deletions.
        case installedSubset
    }

    let nodes: [LibraryCatalogNode]
    let origin: Origin

    var isComplete: Bool {
        switch origin {
        case .sourceCatalog, .retainedSnapshot: true
        case .installedSubset: false
        }
    }
}

protocol LibraryCatalogSnapshotProviding: LibraryCatalogProviding {
    func catalogSnapshot(forceRefresh: Bool) async throws -> LibraryCatalogSnapshot
}

protocol LibraryTextProviding: Sendable {
    func section(at locator: TextLocator) async throws -> LibraryTextSection
}

/// An edition belongs to a text request, not to the canonical source locator.
/// Providers opt in so their ordinary/default section behavior stays unchanged.
struct LibraryTextVersionSelection: Hashable, Codable, Sendable {
    let title: String
    let language: String
}

/// Exact index titles from /api/shape/Mishnah, including Pirkei Avot.
/// Regenerate the bundled data with Scripts/build-mishnah.py when changing editions.
enum MishnahEditionPolicy {
    static let edition = LibraryTextVersionSelection(title: "Mishnah, ed. Romm, Vilna 1913", language: "he")
    static let works: Set<String> = [
        "Mishnah Berakhot", "Mishnah Peah", "Mishnah Demai",
        "Mishnah Kilayim", "Mishnah Sheviit", "Mishnah Terumot",
        "Mishnah Maasrot", "Mishnah Maaser Sheni", "Mishnah Challah",
        "Mishnah Orlah", "Mishnah Bikkurim", "Mishnah Shabbat",
        "Mishnah Eruvin", "Mishnah Pesachim", "Mishnah Shekalim",
        "Mishnah Yoma", "Mishnah Sukkah", "Mishnah Beitzah",
        "Mishnah Rosh Hashanah", "Mishnah Ta'anit", "Mishnah Megillah",
        "Mishnah Moed Katan", "Mishnah Chagigah", "Mishnah Yevamot",
        "Mishnah Ketubot", "Mishnah Nedarim", "Mishnah Nazir",
        "Mishnah Sotah", "Mishnah Gittin", "Mishnah Kiddushin",
        "Mishnah Bava Kamma", "Mishnah Bava Metzia", "Mishnah Bava Batra",
        "Mishnah Sanhedrin", "Mishnah Makkot", "Mishnah Shevuot",
        "Mishnah Eduyot", "Mishnah Avodah Zarah", "Pirkei Avot",
        "Mishnah Horayot", "Mishnah Zevachim", "Mishnah Menachot",
        "Mishnah Chullin", "Mishnah Bekhorot", "Mishnah Arakhin",
        "Mishnah Temurah", "Mishnah Keritot", "Mishnah Meilah",
        "Mishnah Tamid", "Mishnah Middot", "Mishnah Kinnim",
        "Mishnah Kelim", "Mishnah Oholot", "Mishnah Negaim",
        "Mishnah Parah", "Mishnah Tahorot", "Mishnah Mikvaot",
        "Mishnah Niddah", "Mishnah Makhshirin", "Mishnah Zavim",
        "Mishnah Tevul Yom", "Mishnah Yadayim", "Mishnah Oktzin"
    ]

    static func preferred(for workKey: String) -> LibraryTextVersionSelection? {
        works.contains(workKey) ? edition : nil
    }
}

/// A navigation command distinguishes leaving a tab's choice alone from
/// explicitly returning to the provider default. Only the resolved optional
/// selection is stored in the existing reader/session owners.
enum LibraryTextVersionIntent: Equatable, Sendable {
    case preserve
    case providerDefault
    case exact(LibraryTextVersionSelection)

    init(selection: LibraryTextVersionSelection?) {
        self = selection.map(Self.exact) ?? .providerDefault
    }

    init(searchBackend: BackendID?, title: String?, language: String?, workKey: String? = nil) {
        if let workKey, MishnahEditionPolicy.preferred(for: workKey) != nil {
            self = .providerDefault
            return
        }
        if searchBackend == .sefaria, let title, !title.isEmpty,
           let language, !language.isEmpty {
            self = .exact(.init(title: title, language: language))
        } else {
            self = .providerDefault
        }
    }

    func resolved(preserving current: LibraryTextVersionSelection?) -> LibraryTextVersionSelection? {
        switch self {
        case .preserve: current
        case .providerDefault: nil
        case .exact(let selection): selection
        }
    }
}

protocol LibraryVersionedTextProviding: LibraryTextProviding {
    func section(at locator: TextLocator, version: LibraryTextVersionSelection) async throws -> LibraryTextSection
}

protocol LibraryNavigationProviding: Sendable {
    func normalizedLocator(for input: String) async throws -> TextLocator
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode]
    /// Returns a flat ordered list of navigable units within a work (e.g.,
    /// chapters, folios, reading-units).  Used by the bottom-bar navigator.
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem]
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure]
    /// Where a book that was opened as a whole begins. A provider that can tell
    /// it without the complete contents does, so that the text comes first.
    func firstReadingUnit(for work: LibraryWork) async throws -> TextLocator
}

extension LibraryNavigationProviding {
    func firstReadingUnit(for work: LibraryWork) async throws -> TextLocator {
        try LibraryReadingUnitPolicy.resolve(work.locator, navigationItems: await navigationItems(for: work))
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] { [] }
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        let nodes = try await tableOfContents(for: work)
        guard !nodes.isEmpty else { return [] }
        return [LibraryNavigationStructure(
            id: "default",
            title: NSLocalizedString("Table of Contents", comment: ""),
            nodes: nodes
        )]
    }
}

protocol LibrarySearchProviding: Sendable {
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage
}

protocol LibraryAuthorsProviding: Sendable {
    func authors() async throws -> [LibraryAuthor]
}

protocol LibraryMetadataProviding: Sendable {
    func versions(for workKey: String) async throws -> [TextVersionMetadata]
    func related(to locator: TextLocator) async throws -> [TextLocator]
}

protocol LibraryWorkMetadataProviding: Sendable {
    func workMetadata(for workKey: String) async throws -> LibraryWorkMetadata?
}

protocol LibraryRelationshipsProviding: Sendable {
    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource]
    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic]
}

protocol OfflineLibraryProviding: Sendable {
    func packages(forceRefresh: Bool) async throws -> [OfflinePackage]
    func installedPackageIDs() async -> Set<String>
    func install(packageIDs: Set<String>, progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws
    func remove(packageIDs: Set<String>) async throws
    func availableUpdates() async throws -> OfflineUpdateSummary
    func update(progress: @escaping @Sendable (OfflineInstallProgress) -> Void) async throws
    func cancelInstall() async
}

protocol OfflineWorkProviding: Sendable {
    func installedWorkKeys() async -> Set<String>
    func install(
        workKeys: Set<String>,
        progress: @escaping @Sendable (OfflineInstallProgress) -> Void
    ) async throws
    func remove(workKeys: Set<String>) async throws
    func cancelWorkInstall() async
}

extension OfflineWorkProviding {
    func cancelWorkInstall() async {}
}

struct LibraryBackendRegistration: Sendable {
    let id: BackendID
    let sourceDescription: String
    let capabilities: BackendCapabilities
    let catalog: (any LibraryCatalogProviding)?
    let text: (any LibraryTextProviding)?
    let navigation: (any LibraryNavigationProviding)?
    let search: (any LibrarySearchProviding)?
    let authors: (any LibraryAuthorsProviding)?
    let metadata: (any LibraryMetadataProviding)?
    let workMetadata: (any LibraryWorkMetadataProviding)?
    let relationships: (any LibraryRelationshipsProviding)?
    let offline: (any OfflineLibraryProviding)?
    let offlineWorks: (any OfflineWorkProviding)?
    /// Existing Maktabah/Otzaria models remain the most compatible presentation path.
    /// Backends that return only neutral models opt into the narrow compatibility bridge.
    let usesNativeMaayanotDataPath: Bool
    let willActivate: @MainActor @Sendable () -> Void
    let invalidateTransientState: @MainActor @Sendable () -> Void

    init(
        id: BackendID,
        sourceDescription: String,
        capabilities: BackendCapabilities,
        catalog: (any LibraryCatalogProviding)? = nil,
        text: (any LibraryTextProviding)? = nil,
        navigation: (any LibraryNavigationProviding)? = nil,
        search: (any LibrarySearchProviding)? = nil,
        authors: (any LibraryAuthorsProviding)? = nil,
        metadata: (any LibraryMetadataProviding)? = nil,
        workMetadata: (any LibraryWorkMetadataProviding)? = nil,
        relationships: (any LibraryRelationshipsProviding)? = nil,
        offline: (any OfflineLibraryProviding)? = nil,
        offlineWorks: (any OfflineWorkProviding)? = nil,
        usesNativeMaayanotDataPath: Bool,
        willActivate: @escaping @MainActor @Sendable () -> Void = {},
        invalidateTransientState: @escaping @MainActor @Sendable () -> Void
    ) {
        self.id = id
        self.sourceDescription = sourceDescription
        self.capabilities = capabilities
        self.catalog = catalog
        self.text = text
        self.navigation = navigation
        self.search = search
        self.authors = authors
        self.metadata = metadata
        self.workMetadata = workMetadata
        self.relationships = relationships
        self.offline = offline
        self.offlineWorks = offlineWorks
        self.usesNativeMaayanotDataPath = usesNativeMaayanotDataPath
        self.willActivate = willActivate
        self.invalidateTransientState = invalidateTransientState
    }
}

struct OfflinePackage: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let heTitle: String?
    let parentID: String?
    let compressedSize: Int64
    let indexTitles: [String]?
    let isCompleteLibrary: Bool
}

struct OfflineInstallProgress: Sendable {
    enum Phase: String, Sendable { case preparing, downloading, validating, installing, finished }
    let phase: Phase
    let packageID: String?
    let completedBytes: Int64
    let totalBytes: Int64
}

struct OfflineUpdateSummary: Codable, Hashable, Sendable {
    let changedWorkCount: Int
    let affectedPackageIDs: Set<String>
    var hasUpdates: Bool { changedWorkCount > 0 }
}

enum OfflinePackageSelection {
    static func resolve(_ ids: Set<String>, from packages: [OfflinePackage]) -> [OfflinePackage] {
        let selected = packages.filter { ids.contains($0.id) }
        if let complete = selected.first(where: \.isCompleteLibrary) { return [complete] }
        return selected.filter { candidate in
            !selected.contains { ancestor in
                var parent = candidate.parentID
                while let value = parent {
                    if value == ancestor.id { return true }
                    parent = packages.first(where: { $0.id == value })?.parentID
                }
                return false
            }
        }
    }
}
