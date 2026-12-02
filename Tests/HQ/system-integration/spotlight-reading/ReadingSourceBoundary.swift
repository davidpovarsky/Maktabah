// Portable composition boundary. The runner inserts unchanged original bridge
// methods; the actual SQLite wrapper, reading-unit service, mapper and provider
// reading/TOC methods operate on our disposable SQLite file. No user DB opens.
import Foundation
import OtzariaActionCore

@MainActor enum ReadingSourceFixture {
    static var sectionCalls = 0
    static var navigationCalls = 0
    static var lastCatalogCount = -1
    static var transform: ((LibraryTextSection) throws -> LibraryTextSection)?
    static var afterSection: (() throws -> Void)?
    static var afterCatalog: (() throws -> Void)?
    static var afterActionSection: (() throws -> Void)?
    static var afterResolvedWorks: (() throws -> Void)?
    static var otherNavigation: [LibraryNavigationItem] = []
    static var windowIsCurrent = true

    static func reset(databasePath: String) throws {
        sectionCalls = 0; navigationCalls = 0; transform = nil; afterSection = nil
        otherNavigation = []; windowIsCurrent = true
        afterCatalog = nil; afterActionSection = nil; afterResolvedWorks = nil
        ReadingRestoreAdmissionFixture.shared.reset()
        lastCatalogCount = -1
        CatalogProviderFixture.reset()
        try OtzariaMaktabahBridge.shared.admit(databasePath)
        OtzariaDatabaseAccessController.shared.select(URL(fileURLWithPath: databasePath))
        ReadingProfileFixture.shared.reset()
    }

    static func work(_ id: Int) throws -> LibraryWork {
        guard let book = try OtzariaMaktabahBridge.shared.fetchBook(byId: id),
              let locator = book.backendLocator else { throw ReadingControlError.assertion("missing original book") }
        return LibraryWork(locator: locator, title: book.title, heTitle: book.title,
                           categories: ["source fixture"], description: nil)
    }
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator(initialBackend: .otzaria)
    struct ResourceWitness: Equatable, Sendable {
        let databaseGeneration: UInt64
        let searchRevision: UInt64
        let profileID: String
        let databasePath: String?
        let searchFingerprint: String?
        let databaseSelectionRevision: UInt64
    }
    var activeBackendID: BackendID { backend }
    var generation: UInt64 { CatalogProviderFixture.generation }
    var capabilities: BackendCapabilities { [.catalog, .reading, .navigation, .search, .authors, .links, .versions] }
    private var observed: ResourceWitness?
    func observeResourceWitness(_ value: ResourceWitness, for backend: BackendID) {
        if let observed, observed != value { CatalogProviderFixture.generation += 1 }
        observed = value
    }
    static let selectionDefaultsKey = "activeLibraryBackend.v1"
    let backend: BackendID
    init(initialBackend: BackendID? = nil) { backend = initialBackend ?? .otzaria }
    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {
        precondition(self.backend == backend)
        if backend != .otzaria { return CatalogProviderFixture.nodes }
        let result = try OtzariaMaktabahBridge.shared.fetchAllBooks().map { book in
            guard let locator = book.backendLocator else { throw ReadingControlError.assertion("missing canonical identity") }
            let work = LibraryWork(locator: locator, title: book.title, heTitle: book.title,
                                   categories: ["source fixture"], description: nil)
            return LibraryCatalogNode(id: locator.workKey, kind: .work, title: book.title,
                                      heTitle: book.title, work: work, children: [])
        }
        ReadingSourceFixture.lastCatalogCount = result.count
        try ReadingSourceFixture.afterCatalog?()
        return result
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        precondition(backend == locator.backend)
        ReadingSourceFixture.sectionCalls += 1
        let original = try await OtzariaGenericBackendAdapter().section(at: locator)
        let result = try ReadingSourceFixture.transform?(original) ?? original
        try ReadingSourceFixture.afterSection?()
        return result
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        ReadingSourceFixture.navigationCalls += 1
        if backend != .otzaria { return ReadingSourceFixture.otherNavigation }
        return try await OtzariaGenericBackendAdapter().navigationItems(for: work)
    }
    func normalize(_ value: String) async throws -> TextLocator {
        try await OtzariaGenericBackendAdapter().normalizedLocator(for: value)
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        try await OtzariaGenericBackendAdapter().tableOfContents(for: work)
    }
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        [.init(id: "default", title: "original fixture source", nodes: try await tableOfContents(for: work))]
    }
    // These unrelated port methods are explicit unexecuted boundaries. A
    // mistaken read path must fail rather than receive invented content.
    func versions(for key: String) async throws -> [TextVersionMetadata] { throw ActionPortError.notSupported }
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage { throw ActionPortError.notSupported }
    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] { throw ActionPortError.notSupported }
    func related(to locator: TextLocator) async throws -> [TextLocator] { throw ActionPortError.notSupported }
    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] { throw ActionPortError.notSupported }
    func authors() async throws -> [LibraryAuthor] { throw ActionPortError.notSupported }
    func offlineProvider() -> ReadingOfflineProvider? { nil }
    func offlineWorkProvider() -> ReadingOfflineWorkProvider? { nil }

}

final class ReadingProfileFixture: @unchecked Sendable {
    static let shared = ReadingProfileFixture()
    private let lock = NSLock()
    private var profile = UUID().uuidString
    var value: String { lock.withLock { profile } }
    func reset() { lock.withLock { profile = UUID().uuidString } }
}
enum OtzariaDataProfileRegistry {
    static var activeProfileID: String { ReadingProfileFixture.shared.value }
}
final class OtzariaDatabaseAccessController: @unchecked Sendable {
    struct SelectionObservation: Equatable, Sendable {
        let url: URL?
        let revision: UInt64
    }
    static let shared = OtzariaDatabaseAccessController()
    private let lock = NSLock()
    private var value = SelectionObservation(url: nil, revision: 0)
    func selectionObservation() -> SelectionObservation { lock.withLock { value } }
    func select(_ url: URL?) {
        lock.withLock { value = SelectionObservation(url: url, revision: value.revision + 1) }
    }
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let lock = NSRecursiveLock()
    private var database: SQLiteDatabase?
    private var path: String?
    private var dbGeneration: UInt64 = 0
    private var readingUnitService: OtzariaReadingUnitService?
    var databasePath: String? { lock.withLock { path } }
    var currentReadingUnitMode: OtzariaUnitMode { .paragraph }
    func admit(_ path: String) throws {
        let opened = try SQLiteDatabase(path: path, flags: 1 | 0x10000, queryOnly: true)
        lock.withLock {
            self.database = opened; self.path = path; dbGeneration += 1
            readingUnitService = nil
        }
        OtzariaReadingUnitSideCache.shared.clear()
    }
    func bumpGeneration() { lock.withLock { dbGeneration += 1 } }
    func changePath() { lock.withLock { path = (path ?? "") + ".changed" } }
    func restoreDatabaseIfPossible() throws -> Bool {
        try ReadingRestoreAdmissionFixture.shared.didRestore()
        return lock.withLock { database != nil }
    }
    private func requireDatabase() throws -> SQLiteDatabase {
        guard let database else { throw ReadingControlError.assertion("DB not admitted") }
        return database
    }
    // Original functions are inserted unchanged here, with source-bound hashes.
    // ORIGINAL_BRIDGE_METHODS

    // The unit-service route is required by all positive source fixtures.
    // Legacy optional single-row fallback is outside these controls.
    struct UnusedFallbackContent { let id: Int; let heRef: String?; let nash: String }
    func getFirstContent(bookId: Int) -> UnusedFallbackContent? { nil }
    func getContent(bookId: Int, contentId: Int) -> UnusedFallbackContent? { nil }
    func getPreviousContent(bookId: Int, before: Int) -> UnusedFallbackContent? { nil }
    func getNextContent(bookId: Int, after: Int) -> UnusedFallbackContent? { nil }
}
final class OtzariaFileLogger: Sendable {
    static let shared = OtzariaFileLogger()
    func log(_ text: String) {}
}
enum ReadingControlError: Error { case assertion(String), providerFailure }

// Telemetry is an explicit unobserved platform boundary, never a source oracle.
enum OtzariaPerformanceTelemetry {
    static let shared = Meter()
    struct Meter: Sendable { func begin(_ name: String) -> Interval { Interval() } }
    struct Interval: Sendable { func end(extra: String) {} }
}

// Legacy generic SQLite BLOB text is outside this plain-source qualification.
// The actual Otzaria content decoder is compiled and used; reaching this separate
// legacy API is an explicit failed boundary, never substituted decoded content.
enum ZstdDecompressor {
    static func decompressData(from bytes: UnsafeRawBufferPointer?) -> String {
        fatalError("Legacy generic BLOB text decoder must not run in these source controls.")
    }
}

// Only return-shape declarations for unexecuted original offline ports.
final class ReadingOfflineProvider: Sendable {
    func packages(forceRefresh: Bool) async throws -> [OfflinePackage] { throw ActionPortError.notSupported }
    func installedPackageIDs() async -> [String] { [] }
    func availableUpdates() async throws -> OfflineUpdateSummary { throw ActionPortError.notSupported }
}
final class ReadingOfflineWorkProvider: Sendable {
    func installedWorkKeys() async -> [String] { [] }
}

// Source replacement at process admission, before the inner catalog captures
// its own fresh snapshot. This isolates the consumer's older outer witness.
final class ReadingRestoreAdmissionFixture: @unchecked Sendable {
    static let shared = ReadingRestoreAdmissionFixture()
    private let lock = NSLock()
    private var calls = 0
    private var atCall: Int?
    private var hook: (@Sendable () throws -> Void)?
    func reset() { lock.withLock { calls = 0; atCall = nil; hook = nil } }
    func install(atCall: Int, hook: @escaping @Sendable () throws -> Void) {
        lock.withLock { self.atCall = atCall; self.hook = hook }
    }
    func didRestore() throws {
        let action = lock.withLock { () -> (@Sendable () throws -> Void)? in
            calls += 1
            return calls == atCall ? hook : nil
        }
        try action?()
    }
}
