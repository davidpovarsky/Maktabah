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
    static let suite = "otz-pro02-mac-reader-" + String(ProcessInfo.processInfo.processIdentifier)
}
final class BooksData: Codable, @unchecked Sendable {
    let id: Int
    let book: String
    let archive: Int
    let backendLocator: TextLocator?
    var title: String { book }
    var isMultiLanguage: Bool { false }
    var isImported: Bool { false }
    init(id: Int = 1, title: String? = nil, backendLocator: TextLocator?) {
        self.id = id; book = title ?? backendLocator?.workKey ?? "Legacy"
        archive = 1; self.backendLocator = backendLocator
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
    case bookNotFound(Int)
    var errorDescription: String? { "Unused legacy boundary" }
}
@MainActor final class LegacyConnectionBoundary {
    var content: BookContent?
    var connects = 0
    var reads = 0
    func connect(archive: Int) throws { connects += 1 }
    func getContent(bkid: String, contentId: Int, quran: Bool = false) -> BookContent? { reads += 1; return content }
}
struct HistoryBoundary { func updateLastContentId(_ id: Int, for book: Int) {} }
enum AppConfig { static let isUsingBundleMode = false }
@MainActor final class BookArchiveIntegrator {
    static let shared = BookArchiveIntegrator()
    func isBookIntegrated(_ book: BooksData) -> Bool { true }
}

struct CleanedTextKey { let showHarakat: Bool; let isMultiLanguage: Bool; let isImported: Bool; let textHash: Int }
struct ProcessedArabicContent {
    let sourceText: String; let displayText: String
    let coloredRanges: [NSRange]; let footnoteRanges: [NSRange]; let replacementEvents: [NSRange]
    let importedHeaderRanges: [NSRange]; let ligatureRanges: [NSRange]
    let harakatEvents: [NSRange]; let cleaningEvents: [NSRange]
}
enum Logger { static let reader = LogBoundary(); static let search = LogBoundary() }
struct LogBoundary: Sendable { func debug(_ message: String) {} }
@MainActor final class HistoryViewModel {
    static let shared = HistoryViewModel()
    func addBookToHistory(_ id: Int) {}
}
@MainActor protocol LibraryDelegate: AnyObject {
    func didSelectBook(for book: BooksData, loadContent: Bool) async
}
@MainActor protocol OptionSearchDelegate: AnyObject {
    func didSelectResult(for id: Int, highlightText: String, mode: SearchMode?, nearDistance: Int) async
}
@MainActor final class SearchBoundary {
    var state: ViewModelState = .loaded
    var searchMode: SearchMode = .phrase
    var nearDistance = 10
    func resolveBook(from result: SearchResultItem) -> BooksData? {
        LibraryDataManager.shared.books.first { book in
            book.backendLocator?.workKey == result.backendLocator?.workKey
        }
    }
}
@MainActor final class FieldBoundary { var stringValue = "query" }
@MainActor final class NativeSinkBoundary {
    var string = ""
    var clearCount = 0
    var highlights: [String] = []
    private var highlightWaiters: [(Int,CheckedContinuation<Void,Never>)] = []
    func waitForHighlights(_ count: Int) async {
        if highlights.count >= count { return }
        await withCheckedContinuation { highlightWaiters.append((count,$0)) }
    }
    func recordHighlight(_ query: String) {
        highlights.append(query)
        let ready=highlightWaiters.filter { highlights.count >= $0.0 }
        highlightWaiters.removeAll { highlights.count >= $0.0 }
        for (_,continuation) in ready { continuation.resume() }
    }
    func clearBackendPresentation() { clearCount += 1; string = "" }
    func loadIbarotText(_ text: String, options: IbarotTextOptions) { string = text }
    func highlightAndScrollToText(_ query: String, mode: SearchMode?, nearDistance: Int) async {
        recordHighlight(query)
    }
}

struct OtzariaLineAnchor: Sendable { let lineIndex: Int; let range: NSRange }

#if MAC_READER_CANDIDATE
@MainActor extension NativeSinkBoundary {
    func restoreBackendPresentation(_ publication: MacReaderContentPublication,
        selection: NSRange?, query: String?, mode: SearchMode?, nearDistance: Int, scrollPosition: CGPoint?, annotation: Annotation? = nil, tocTitle: String? = nil) async -> Bool {
        // Explicit native boundary for portable route proof, NOT AppKit completion evidence.
        string = publication.content.nash
        if let query { recordHighlight(query) }
        return true
    }
}
#endif


// Native payload appearance is explicitly held in the portable carrier.
enum NSColor: Sendable { case header }
struct IbarotTextOptions: Sendable {
    let content: BookContent?
    let color: NSColor
    let isMultiLanguage: Bool?
    let isImported: Bool
    let keepScrollPosition: Bool
}
@MainActor final class ButtonBoundary {}
@MainActor final class PopoverBoundary {
    var closeCount = 0
    func performClose(_ sender: ButtonBoundary) { closeCount += 1 }
    func close() { closeCount += 1 }
}
@MainActor final class NumericDelegateBoundary: OptionSearchDelegate {
    var received: [(Int,String,SearchMode?,Int)] = []
    private var continuation: CheckedContinuation<Void,Never>?
    func didSelectResult(for id: Int, highlightText: String, mode: SearchMode?, nearDistance: Int) async {
        received.append((id,highlightText,mode,nearDistance)); continuation?.resume(); continuation=nil
    }
    func waitForDelivery() async {
        if !received.isEmpty { return }
        await withCheckedContinuation { continuation=$0 }
    }
}
