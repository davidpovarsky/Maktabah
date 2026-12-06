import Foundation
import OSLog
import Synchronization

// Owned in-memory data boundaries. No SQLite, network, filesystem or app is used.
enum FixtureFailure: Error, Sendable { case fetch, metadata }
actor ControlledAwait<Value: Sendable> {
    struct Plan: Sendable {
        let result: Result<Value, FixtureFailure>
        let hold: Bool
        init(_ value: Value, hold: Bool = false) { result = .success(value); self.hold = hold }
        init(error: FixtureFailure, hold: Bool = false) { result = .failure(error); self.hold = hold }
    }
    private var plans: [Plan] = []
    private var calls = 0
    private var held: [Int: CheckedContinuation<Value, Error>] = [:]
    private var arrived: Set<Int> = []
    private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]
    func reset(_ plans: [Plan]) {
        precondition(held.isEmpty && waiters.isEmpty)
        self.plans = plans
        calls = 0
        arrived = []
    }
    func invoke() async throws -> Value {
        let index = calls
        calls += 1
        precondition(index < plans.count, "Unexpected boundary call")
        let plan = plans[index]
        if plan.hold {
            arrived.insert(index)
            for waiter in waiters.removeValue(forKey: index) ?? [] { waiter.resume() }
            return try await withCheckedThrowingContinuation { held[index] = $0 }
        }
        return try plan.result.get()
    }
    func awaitHeld(_ index: Int = 0) async {
        if arrived.contains(index) { return }
        await withCheckedContinuation { waiters[index, default: []].append($0) }
    }
    func release(_ index: Int = 0) {
        guard let continuation = held.removeValue(forKey: index) else {
            preconditionFailure("Expected an owned held await")
        }
        continuation.resume(with: plans[index].result.mapError { $0 as Error })
    }
    func facts() -> (calls: Int, held: Int) { (calls, held.count) }
}
final class CategoryData: @unchecked Sendable {
    let id: Int
    var children: [Any] = []
    init(_ id: Int) { self.id = id }
}
final class BooksData: @unchecked Sendable {
    let id: Int
    let fixtureSource: String
    var downloadFilename: String?
    var compressedDownloadSize: Int64?
    init(_ id: Int, source: String) { self.id = id; fixtureSource = source }
}
struct ArchiveInfo: Sendable {}
struct Muallif: Sendable {}
final class DatabaseManager: Sendable {
    static let shared = DatabaseManager()
}
struct FixtureCatalog: Sendable {
    let roots: [CategoryData]
    let categories: [Int: CategoryData]
    let books: [Int: BooksData]
    static func make(_ name: String, bookID: Int = 101) -> Self {
        let category = CategoryData(bookID + 1000)
        let book = BooksData(bookID, source: name)
        category.children = [book]
        return Self(roots: [category], categories: [category.id: category], books: [bookID: book])
    }
}
struct FixtureDownloadEntry: Sendable {
    let filename: String
    let sizeZst: Int64
}
enum CatalogBoundaries {
    static let native = ControlledAwait<FixtureCatalog>()
    static let generic = ControlledAwait<FixtureCatalog>()
    static let metadata = ControlledAwait<[Int: FixtureDownloadEntry]>()
}
enum AppConfig {
    static var isUsingBundleMode: Bool { true }
    static var bookIndexURL: URL? { URL(fileURLWithPath: "/owned-fixture-only/no-file-or-network-access") }
}
actor BookDownloadIndexCache {
    static let shared = BookDownloadIndexCache()
    func entries(indexURL: URL, urlSession: URLSession) async throws -> [Int: FixtureDownloadEntry] {
        try await CatalogBoundaries.metadata.invoke()
    }
}
final class IntegrationCache: Sendable {
    static let shared = IntegrationCache()
    private let calls = Mutex<Int>(0)
    func buildAllIfNeeded() { calls.withLock { $0 += 1 } }
}
extension Logger {
    static let library = Logger(subsystem: "org.otzaria.owned-library-catalog-test", category: "boundary")
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 100
    private var inFlightCancellations: [UUID: @Sendable () -> Void] = [:]
    private var resourceWitnesses: [BackendID: ResourceWitness] = [:]
__ORIGINAL_RESOURCE_WITNESS__
    func publishFixtureBackend(_ targetBackend: BackendID) {
__ORIGINAL_BACKEND_PUBLICATION__
    }
}
@MainActor enum MaktabahBackendAdapter {
    // Adapter/provider boundary. Only the original LibraryDataManager owner
    // methods and state are accepted; no real catalog/SQL provider is invoked.
    static func loadLibraryIfNeeded() async throws -> (roots: [CategoryData], books: [Int: BooksData])? {
        guard BackendCoordinator.shared.activeBackendID != .otzaria else { return nil }
        let payload = try await CatalogBoundaries.generic.invoke()
        return (payload.roots, payload.books)
    }
}

__ORIGINAL_LIBRARY_HEADER__
__ORIGINAL_LIBRARY_METHODS__

    // Explicit original async-fetch boundary. It may return after cancellation,
    // just as the witnessed original detached-task value can; no SQL runs.
    private func fetchDatabaseCategoriesAndBooks() async throws -> DatabaseCatalogData {
        let payload = try await CatalogBoundaries.native.invoke()
        return DatabaseCatalogData(rootCategories: payload.roots,
                                   categoryMap: payload.categories, booksById: payload.books)
    }

    struct FixtureSnapshot: Codable, Sendable {
        let books: [String: String]
        let filenames: [String: String]
        let rootIDs: [Int]
        let categoryIDs: [Int]
        let loaded: Bool
        let backend: String?
        let backendGeneration: UInt64?
        let loadGeneration: UInt64
        let loading: Bool
        let archivesBuilt: Bool
    }
    static func ownedFixture() -> LibraryDataManager { LibraryDataManager() }
    func fixtureSnapshot() -> FixtureSnapshot {
        state.withLock { s in
            FixtureSnapshot(
                books: Dictionary(uniqueKeysWithValues: s.booksById.map { (String($0.key), $0.value.fixtureSource) }),
                filenames: Dictionary(uniqueKeysWithValues: s.booksById.map { (String($0.key), $0.value.downloadFilename ?? "") }),
                rootIDs: s.allRootCategories.map(\.id).sorted(),
                categoryIDs: s.categoryMap.keys.sorted(), loaded: s.isDataLoaded,
                backend: s.loadedBackendID?.rawValue, backendGeneration: s.loadedBackendGeneration,
                loadGeneration: s.loadGeneration, loading: s.loadingTask != nil,
                archivesBuilt: s.archivesBuiltFromFullData
            )
        }
    }
}
