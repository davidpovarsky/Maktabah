import Foundation

// Compile-only ports for the untouched shared SQLite authority. Every entry
// traps if accidentally used, so this harness cannot claim shared-store
// acceptance from a fake implementation.
enum MaayanotUserDataStorageError: Error { case notPrepared }

final class LegacyIdentitySharedDatabase {
    init(url: URL, mayMigrate: Bool, map: [String: Int], reverse: [Int: TextLocator], titles: [String: String]) throws {
        fatalError("Shared database is outside this Foundation persistence fixture")
    }
    func id(for locator: TextLocator, title: String?) throws -> Int { fatalError("Unexpected shared database call") }
    func register(title: String, for locator: TextLocator) throws { fatalError("Unexpected shared database call") }
    func title(for locator: TextLocator) throws -> String? { fatalError("Unexpected shared database call") }
    func title(for id: Int) throws -> String? { fatalError("Unexpected shared database call") }
    func locator(for id: Int) throws -> TextLocator? { fatalError("Unexpected shared database call") }
}

