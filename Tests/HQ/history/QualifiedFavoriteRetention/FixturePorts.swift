import Foundation

// Explicit fixture ports. No real database, backend transition, registry
// allocation, Otzaria bridge or source deletion is exercised by this harness.
// The original resolveBook body is compiled verbatim in OriginalHistoryMembers.
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .sefaria
    var generation: UInt64 = 1
    var activeTransitionToken: UInt64 = 1
    var usesNativeMaayanotDataPath = false
    var isTransitioning = false
}
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var available: [Int: BooksData] = [:]
    var requests: [[Int]] = []
    func getBook(_ ids: [Int]) -> [BooksData] {
        requests.append(ids)
        return ids.compactMap { available[$0] }
    }
}
@MainActor final class FixtureIdentityInputs {
    static let shared = FixtureIdentityInputs()
    var ids: [String: Int] = [:]
    var titles: [String: String] = [:]
    func key(_ locator: TextLocator) -> String { locator.backend.rawValue + "|" + locator.workKey }
    func provide(_ locator: TextLocator, id: Int, title: String) {
        ids[key(locator)] = id; titles[key(locator)] = title
    }
}
@MainActor final class CrossBackendBookIdentityIndex {
    static let shared = CrossBackendBookIdentityIndex()
    func canonicalID(for locator: TextLocator) -> Int? {
        FixtureIdentityInputs.shared.ids[FixtureIdentityInputs.shared.key(locator)]
    }
}
@MainActor final class LegacyIdentityRegistry {
    static let shared = LegacyIdentityRegistry()
    enum MissingFixtureInput: Error { case absent }
    func id(for locator: TextLocator) throws -> Int {
        guard let value = FixtureIdentityInputs.shared.ids[FixtureIdentityInputs.shared.key(locator)] else {
            throw MissingFixtureInput.absent
        }
        return value
    }
    func title(for locator: TextLocator) -> String? {
        FixtureIdentityInputs.shared.titles[FixtureIdentityInputs.shared.key(locator)]
    }
}
@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    func resolveBook(stableKey: String, expectedBookId: Int) throws -> BooksData? {
        fatalError("Unused Otzaria bridge; no engine or deleted-source assertion")
    }
}
