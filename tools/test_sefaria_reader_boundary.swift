import Foundation

// Only the value models, reader state and resolver run here. Supply their
// catalogue and persistence boundaries without opening the user's database.
struct AnnotationRepository {
    let rows: [Annotation]
    static let shared = Self(rows: [])
    func getAnnotations(bkId: Int) throws -> [Annotation] { rows.filter { $0.bkId == bkId } }
    func getAnnotations(bkId: Int, contentId: Int) throws -> [Annotation] {
        try getAnnotations(bkId: bkId).filter { $0.contentId == contentId }
    }
}

struct LegacyIdentityRegistry {
    static let shared = Self()
    func locator(for id: Int) -> TextLocator? {
        guard id == -42 else { return nil }
        return TextLocator(backend: .sefaria, workKey: "Rashi on Genesis", position: .canonicalRef("Rashi on Genesis 1:2"))
    }
    func title(for locator: TextLocator) -> String? { nil }
}

struct CrossBackendBookIdentityIndex {
    static let shared = Self()
    func areEquivalent(_ lhs: TextLocator, _ rhs: TextLocator) -> Bool {
        lhs.backend == .otzaria && lhs.workKey == "book:7" && rhs.backend == .sefaria && rhs.workKey == "Rashi on Genesis"
    }
}

struct LibraryCatalogStore {
    static let shared = Self()
    func currentTitle(forWorkKey: String, backend: BackendID) -> String? { nil }
    func getBook(_ ids: [Int]) -> [BooksData] { [] }
}

struct AnnotationManager {}
struct BooksData: Codable { let id: Int; let book: String; var backendLocator: TextLocator? = nil }
struct Rowi: Codable { let id: Int }
struct TarjamahResult: Codable {
    struct Item: Codable { let id: Int; let bk: Int }
    let tarjamah: Item
    let content: String
}
enum AppMode: Int { case viewer }
struct OtzariaReaderSourceAnchor: Codable, Equatable {}
struct OtzariaReaderRestorationPosition: Equatable {}
struct LibraryStudyLayoutPreferences: Codable, Equatable {}
struct SearchResultItem: Codable, Equatable {}

extension String {
    #if os(Linux)
    init(localized value: String) { self = value }
    #endif
    func removingHarakat() -> String { String(unicodeScalars.filter { !$0.isArabicHarakat }) }
}

// Capture the value sent to the store before SQLite or sync can see it.
extension AnnotationRepository {
    func loadAnnotationById(_ id: Int64) throws -> Annotation? { rows.first { $0.id == id } }
}
enum AnnotationCreationError: Error { case invalidRange(location: Int, length: Int, sourceLength: Int) }
struct ReaderAnnotationRefreshCoordinator: Sendable {
    static let shared = Self()
    func notifyAnnotationMutated() {}
}
final class CommentaryEditStore {
    let repository: AnnotationRepository
    var sent: Annotation?
    init(_ row: Annotation) { repository = .init(rows: [row]) }
    func updateAnnotation(_ row: Annotation) throws { sent = row }
}
struct CommentaryGlobalSearch {
    struct Manager {
        let openTabs: [(book: BooksData, viewModel: CommentaryEditReader)]
    }
    let item: (backendLocator: TextLocator?, versionTitle: String?, resultLanguage: String?)
    let manager: Manager
}
struct CommentaryEditReader {
    let annotationStore: CommentaryEditStore
    let currentBook: BooksData?
    let backendSection: LibraryTextSection?
    let backendRenderModel: LibraryReaderRenderModel?
    let currentContentId: Int
    let contentText: String
    var selectedTextVersion: LibraryTextVersionSelection? = nil
    let selectsInFullText = true
    func loadAnnotations() {}
}

// The embedded fixture must never reach the network or a real download.
struct SefariaEmbeddedDownloadAdapter {
    static let shared = Self()
    func installedWorkKeys() async -> Set<String> { [] }
}
#if SEFARIA_COMMENTARY_TESTS
struct SefariaBackend {
    static let shared = Self()
    var remote: Self { self }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        fatalError("Unexpected network read for \(locator)")
    }
}
#endif
