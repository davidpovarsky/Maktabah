// Explicit read-only metadata ports for the complete original exporter/resolver.
// No library files, UserDefaults, repository, SQLite or SDK are opened.
import Foundation

struct ExportFixtureBook { let book: String }

final class LibraryDataManager: @unchecked Sendable {
    static let shared = LibraryDataManager()
    var booksById: [Int: ExportFixtureBook] = [:]
    func getBook(_ identifiers: [Int]) -> [ExportFixtureBook] {
        identifiers.compactMap { booksById[$0] }
    }
}

final class LegacyIdentityRegistry: @unchecked Sendable {
    static let shared = LegacyIdentityRegistry()
    var fixtureLocators: [Int: TextLocator] = [:]
    var fixtureTitles: [String: String] = [:]
    func locator(for identifier: Int) -> TextLocator? { fixtureLocators[identifier] }
    func title(for locator: TextLocator) -> String? { fixtureTitles[locator.persistenceKey] }
}

// These types only allow the unrelated, complete source-file sibling to compile.
// The export path must never call them; they cannot create or access a database.
final class AnnotationRepository: @unchecked Sendable {
    static let shared = AnnotationRepository()
    func getAnnotations(bkId: Int, contentId: Int) throws -> [Annotation] {
        fatalError("Repository access is outside the RTF component test")
    }
    func getAnnotations(bkId: Int) throws -> [Annotation] {
        fatalError("Repository access is outside the RTF component test")
    }
}
final class AnnotationManager {}
final class CrossBackendBookIdentityIndex: @unchecked Sendable {
    static let shared = CrossBackendBookIdentityIndex()
    func areEquivalent(_ lhs: TextLocator, _ rhs: TextLocator) -> Bool {
        fatalError("Cross-backend annotation lookup is outside the RTF component test")
    }
}

// Original AnnotationNode also contains an unrelated DateBucket enum whose
// Xcode-generated String Catalog accessors are unavailable to a swiftc leaf.
// These resource names are compile-only; no DateBucket localization is tested.
extension LocalizedStringResource {
    enum Annotation {
        static let today = LocalizedStringResource("Today")
        static let yesterday = LocalizedStringResource("Yesterday")
        static let thisWeek = LocalizedStringResource("This Week")
        static let thisMonth = LocalizedStringResource("This Month")
        static let lastMonth = LocalizedStringResource("Last Month")
    }
}
