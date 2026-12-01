import Foundation
import Observation

// UI/catalog/providers are controlled here. The original Foundation renderer,
// cache, typed locators, session models and request lifetime execute beside them.
protocol CopyableResult {
    var bookTitle: String { get }
    var page: Int { get }
    var part: Int { get }
    var attributedText: NSAttributedString { get }
}
extension NSAttributedString {
    func archivedData() throws -> Data { Data(string.utf8) }
    static func unarchiveSecure(from data: Data) -> NSAttributedString? {
        String(data: data, encoding: .utf8).map(NSAttributedString.init(string:))
    }
}
extension String { func convertToArabicDigits() -> String { self } }
extension UserDefaults { var recordSearchHistory: Bool { false } }
enum RegressionStorage {
    static let suite = "otz-pro02-editions-" + String(ProcessInfo.processInfo.processIdentifier)
}
#if !EDITION_CANDIDATE
enum LibraryTextVersionIntent {
    case preserve
    case providerDefault
    case exact(LibraryTextVersionSelection)
}
#endif
final class BooksData: Codable, @unchecked Sendable {
    let id: Int
    let book: String
    let archive: String
    let backendLocator: TextLocator?
    var title: String { book }
    init(id: Int = 1, title: String? = nil, backendLocator: TextLocator?) {
        self.id = id; book = title ?? backendLocator?.workKey ?? "Legacy"
        archive = "Regression"; self.backendLocator = backendLocator
    }
    convenience init(id: Int = 1, locator: TextLocator) {
        self.init(id: id, backendLocator: locator)
    }
}
struct Rowi: Codable { var id: Int }
struct TarjamahResult: Codable {}
enum AppMode: Int, Codable { case viewer, search, author }
struct Annotation { let contentId: Int }
struct ReaderAnnotationEvent { let annotation: Annotation }
struct ReaderHighlightEvent {
    let query: String
    let contentId: Int?
    let mode: SearchMode?
    let nearDistance: Int
    init(query: String, contentId: Int?, mode: SearchMode? = nil, nearDistance: Int = 10) {
        self.query = query; self.contentId = contentId; self.mode = mode; self.nearDistance = nearDistance
    }
}
struct SearchViewModelBoundary { var searchMode: SearchMode = .phrase; var nearDistance = 7 }
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    var books: [BooksData] = []
    var booksById: [Int: BooksData] { Dictionary(uniqueKeysWithValues: books.map { ($0.id,$0) }) }
    func getBook(_ ids: [Int]) -> [BooksData] { books.filter { ids.contains($0.id) } }
}
struct SectionCall: Sendable, Equatable {
    let locator: TextLocator
    let version: LibraryTextVersionSelection?
    let sequence: Int
}
actor HeldBoundary {
    enum Point: String, Sendable { case section, render, navigation }
    struct Hold: Sendable { let name: String; let fails: Bool }
    private var queued: [Point: Hold] = [:]
    private var held: [String: CheckedContinuation<Void, Never>] = [:]
    private var arrival: [String: CheckedContinuation<Void, Never>] = [:]
    private(set) var requests: [SectionCall] = []
    private(set) var cancellationObserved: [String] = []
    var sameBody = false
    func reset() {
        precondition(held.isEmpty && arrival.isEmpty)
        queued = [:]; requests = []; cancellationObserved = []; sameBody = false
    }
    func useSameBody(_ value: Bool) { sameBody = value }
    func holdNext(_ point: Point, name: String, fails: Bool = false) {
        precondition(queued[point] == nil); queued[point] = Hold(name: name, fails: fails)
    }
    private func gate(_ point: Point) async throws {
        guard let hold = queued.removeValue(forKey: point) else { return }
        await withCheckedContinuation { continuation in
            precondition(held[hold.name] == nil)
            held[hold.name] = continuation
            arrival.removeValue(forKey: hold.name)?.resume()
        }
        if Task.isCancelled { cancellationObserved.append(hold.name) }
        if hold.fails { throw LibraryBackendError.invalidResponse("held ordinary error:"+hold.name) }
    }
    func wait(_ name: String) async {
        if held[name] != nil { return }
        await withCheckedContinuation { arrival[name] = $0 }
    }
    func release(_ name: String) { held.removeValue(forKey: name)?.resume() }
    func fetch(_ locator: TextLocator, version: LibraryTextVersionSelection?) async throws -> LibraryTextSection {
        let call = SectionCall(locator: locator, version: version, sequence: requests.count + 1)
        requests.append(call)
        let body = sameBody ? "identical body" : "\(version?.title ?? "DEFAULT")|\(call.sequence)"
        try await gate(.section)
        if version?.title == "UNAVAILABLE" { throw LibraryBackendError.unavailableOffline }
        let ref = locator.position.description
        let segment = TextLocator(backend: locator.backend, workKey: locator.workKey, position: .canonicalRef(ref + ":3"))
        return LibraryTextSection(locator: locator, displayRef: ref, heRef: nil,
            segments: [LibraryTextSegment(locator: segment, heRef: nil, primaryText: "source "+body, translation: "translation "+body)],
            previous: nil, next: nil,
            versions: [TextVersionMetadata(title: version?.title ?? "Default Source", language: version?.language ?? "he",
                actualLanguage: version?.language ?? "he", sourceURL: nil, license: nil, notes: nil, isPrimary: true),
                TextVersionMetadata(title: "Other", language: "en", actualLanguage: "en", sourceURL: nil, license: nil, notes: nil, isPrimary: false)],
            links: [], origin: .remote)
    }
    func render(_ section: LibraryTextSection) async throws -> LibraryReaderRenderModel {
        try await gate(.render)
        let mode = await TextViewState.shared.readerTextMode
        return try await LibraryReaderRenderModel.prepare(section: section, preferredMode: mode)
    }
    func navigation(_ work: LibraryWork) async throws -> [LibraryNavigationItem] {
        try await gate(.navigation)
        let locator = TextLocator(backend: work.locator.backend, workKey: work.locator.workKey, position: .canonicalRef(work.title+" 1"))
        return [LibraryNavigationItem(locator: locator, title: work.title, index: 0)]
    }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .sefaria
    var generation: UInt64 = 1
    let boundary = HeldBoundary()
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        try await boundary.fetch(locator, version: nil)
    }
    func section(at locator: TextLocator, version: LibraryTextVersionSelection) async throws -> LibraryTextSection {
        try await boundary.fetch(locator, version: version)
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        try await boundary.navigation(work)
    }
}
@MainActor enum MaktabahBackendAdapter {
    static func resolveBook(for locator: TextLocator, in manager: LibraryDataManager) -> BooksData? {
        manager.books.first { $0.backendLocator?.backend == locator.backend && $0.backendLocator?.workKey == locator.workKey }
    }
    static func preparedRenderModel(from section: LibraryTextSection) async throws -> LibraryReaderRenderModel {
        try await BackendCoordinator.shared.boundary.render(section)
    }
}
@MainActor final class TextViewState {
    static let shared = TextViewState()
    var readerTextMode: LibraryReaderTextMode = .source
    func setReaderTextMode(_ mode: LibraryReaderTextMode) { readerTextMode = mode }
}
struct QualifiedEntry: Sendable { let locator: TextLocator }
actor QualifiedLocatorStore {
    static let shared = QualifiedLocatorStore()
    func entries() -> [QualifiedEntry] { [] }
    func record(_ locator: TextLocator, title: String) throws {}
}
enum ViewModelState: Equatable { case idle, loading, loaded, error(String) }
enum DatabaseError: LocalizedError {
    case bookNotFound(String)
    var errorDescription: String? { "Unused legacy boundary" }
}
struct LegacyConnectionBoundary {
    func connect(archive: String) throws {}
    func getContent(bkid: String, contentId: Int, quran: Bool = false) -> BookContent? { nil }
}
struct HistoryBoundary { func updateLastContentId(_ id: Int, for book: Int) {} }
enum AppConfig { static let isUsingBundleMode = false }
@MainActor final class BookArchiveIntegrator {
    static let shared = BookArchiveIntegrator()
    func isBookIntegrated(_ book: BooksData) -> Bool { true }
}
@MainActor final class iOSNavigationManager {
    struct ReaderTab: Identifiable {
        let id: UUID
        let book: BooksData
        let initialContentId: Int?
        let viewModel: ReaderViewModel
    }
    var openTabs: [ReaderTab] = []
    var activeTabId: UUID?
    var selectedBook: BooksData?
    var selectedContentId: Int?
    var currentMode: AppMode = .viewer
    var presentations = 0
    private var arrivals: [(Int, CheckedContinuation<Void, Never>)] = []
    func switchToMode(_ mode: AppMode) { currentMode = mode }
    func clearPendingBookIntegration() {}
    func openBookAsync(_ book: BooksData, options: OpenBookOptions) async { regressionPresent(book, options: options) }
    func persistCurrentSession(immediate: Bool) {
        presentations += 1
        let ready = arrivals.filter { $0.0 <= presentations }; arrivals.removeAll { $0.0 <= presentations }
        ready.forEach { $0.1.resume() }
    }
    func waitForPresentation(_ count: Int) async {
        if presentations >= count { return }
        await withCheckedContinuation { arrivals.append((count,$0)) }
    }
}
@MainActor final class StudyWorkspaceNavigationAdapter {}
@MainActor final class ChavrusaTextTargetBackendBookResolver {
    static let shared = ChavrusaTextTargetBackendBookResolver()
    func resolveBook(id: Int, backendLocator: String?, title: String?, in backend: BackendID) throws -> BooksData {
        guard let book = LibraryDataManager.shared.books.first(where: { $0.id == id }) else { throw StudyWorkspaceError.unavailableBook }
        return book
    }
}
enum TargetBackendBookIdentity {
    static func matches(id: Int, backend: BackendID, workKey: String?, candidateID: Int, candidateBackend: BackendID?, candidateWorkKey: String?) -> Bool {
        id == candidateID && backend == candidateBackend && workKey == candidateWorkKey
    }
}
@MainActor final class iOSReaderSessionManager {
    let fileManager = FileManager.default
    let legacyViewerStateURL: URL
    init(legacyURL: URL) { legacyViewerStateURL = legacyURL }
}
extension iOSReaderSession {
    var selectedTabMode: AppMode { AppMode(rawValue: selectedTabModeRaw) ?? .viewer }
}
struct ZayitHit: Sendable {}
@MainActor enum ZayitSearchReaderNavigationAdapter {
    static func open(_ hit: ZayitHit, using manager: iOSNavigationManager) {}
}
@MainActor enum OtzariaSearchResultResolver {
    static func resolveBook(from item: SearchResultItem, libraryDataManager: LibraryDataManager) -> BooksData? {
        libraryDataManager.getBook([item.bookId]).first
    }
}
@MainActor final class UnifiedSearchSessionController {
    enum Scope { case advanced, zayit }
    var resultsAreDirty = false
    var wasCancelled = false
    var scope: Scope = .advanced
    var zayitHits: [String: ZayitHit] = [:]
    var errorMessage: String?
    var query = "original-query"
    var searchModeForReader: SearchMode = .phrase
    var nearDistanceForReader = 7
}
// Only unused processed-cache value and logging dependencies are held here.
struct CleanedTextKey { let showHarakat: Bool; let isMultiLanguage: Bool; let isImported: Bool; let textHash: Int }
struct ProcessedArabicContent {
    let sourceText: String; let displayText: String
    let coloredRanges: [NSRange]; let footnoteRanges: [NSRange]; let replacementEvents: [NSRange]
    let importedHeaderRanges: [NSRange]; let ligatureRanges: [NSRange]
    let harakatEvents: [NSRange]; let cleaningEvents: [NSRange]
}
enum Logger { static let reader = LogBoundary() }
struct LogBoundary: Sendable { func debug(_ message: String) {} }
struct OtzariaLineAnchor: Sendable { let lineIndex: Int; let range: NSRange }
struct OtzariaReadingUnit: Sendable { let plainText: String; let lineAnchors: [OtzariaLineAnchor] }
final class OtzariaMaktabahBridge: Sendable {
    static let shared = OtzariaMaktabahBridge()
    let currentReadingUnitMode = 0
    func getFirstReadingUnit(bookId: Int, mode: Int) -> OtzariaReadingUnit? { nil }
    func getReadingUnit(bookId: Int, containingLineIndex: Int, mode: Int) -> OtzariaReadingUnit? { nil }
}
extension LibraryStudyRepository {
    convenience init() {
        self.init(generation: { BackendCoordinator.shared.generation },
            graphLoader: { section in .init(sectionLocator: section.locator, links: [], unanchoredSources: []) },
            textLoader: { _,_ in [] })
    }
}
