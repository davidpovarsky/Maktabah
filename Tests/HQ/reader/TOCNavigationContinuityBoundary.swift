import Foundation
import Observation
import Synchronization

// Explicit provider/render/legacy-connection boundaries. The complete original
// TOC owner, content extension, request coordinator, identity registry and SQLite
// compile beside this file. No application, UI or live-provider claim.
enum RegressionStorage {
    static var suite: String { ProcessInfo.processInfo.environment["OTZ_TOC_CONTINUITY_SUITE"]! }
}
enum ZstdDecompressor {
    static func decompressData(from value: UnsafeRawBufferPointer?) -> String {
        fatalError("Unqualified compressed-column path")
    }
}
final class BookConnection: @unchecked Sendable {
    func connect(archive: Int) throws { fatalError("Unqualified legacy connection") }
    func getContent(bkid: String, contentId: Int, quran: Bool = false) -> BookContent? {
        fatalError("Unqualified legacy content")
    }
    func getFirstContent(bkid: String) -> BookContent? { fatalError("Unqualified legacy content") }
    func getNextPage(from book: BooksData, contentId: Int) -> BookContent? { fatalError("Unqualified legacy paging") }
    func getPrevPage(from book: BooksData, contentId: Int) -> BookContent? { fatalError("Unqualified legacy paging") }
}
actor TOCLoaderRefCount {
    init(connFactory: @escaping @Sendable () -> BookConnection) {}
    func acquire(book: BooksData) -> Task<[TOCNode], Error> { fatalError("Unqualified legacy TOC") }
    func release(bookId: Int) { fatalError("Unqualified legacy TOC release") }
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .sefaria
    var generation: UInt64 = 1
    struct Configuration {
        let structures: [LibraryNavigationStructure]
        let navigation: [LibraryNavigationItem]
        let fallback: [LibraryTOCNode]
    }
    struct HeldStructures {
        let key: String
        let value: [LibraryNavigationStructure]
        let continuation: CheckedContinuation<[LibraryNavigationStructure], Error>
    }
    struct HeldNavigation {
        let key: String
        let value: [LibraryNavigationItem]
        let continuation: CheckedContinuation<[LibraryNavigationItem], Error>
    }
    var configuration: [String: Configuration] = [:]
    var holdStructures = Set<String>()
    var holdNavigation = Set<String>()
    var heldStructures: [Int: HeldStructures] = [:]
    var heldNavigation: [Int: HeldNavigation] = [:]
    var structureRequests: [String] = []
    var navigationRequests: [String] = []
    var sectionRequests: [TextLocator] = []
    var cancellationObserved: [Bool] = []
    enum Failure { case offline, cancellation }
    var failNext: [String: Failure] = [:]
    private var sequence = 0
    static func key(_ locator: TextLocator) -> String { locator.backend.rawValue + "|" + locator.workKey }
    func structuresCount(_ key: String) -> Int { structureRequests.filter { $0 == key }.count }
    func navigationCount(_ key: String) -> Int { navigationRequests.filter { $0 == key }.count }
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        guard work.locator.backend == activeBackendID else { throw LibraryBackendError.capabilityUnavailable }
        let key = Self.key(work.locator)
        structureRequests.append(key)
        if let failure = failNext.removeValue(forKey: key) {
            switch failure {
            case .offline: throw LibraryBackendError.unavailableOffline
            case .cancellation: throw CancellationError()
            }
        }
        guard let value = configuration[key]?.structures else { fatalError("Unconfigured original work") }
        if holdStructures.contains(key) {
            sequence += 1
            let id = sequence
            let result = try await withCheckedThrowingContinuation { continuation in
                heldStructures[id] = HeldStructures(key: key, value: value, continuation: continuation)
            }
            cancellationObserved.append(Task.isCancelled)
            return result
        }
        return value
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        guard let value = configuration[Self.key(work.locator)] else { fatalError("Unconfigured fallback") }
        return value.fallback
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        let key = Self.key(work.locator)
        navigationRequests.append(key)
        guard let value = configuration[key]?.navigation else { fatalError("Unconfigured original navigation") }
        if holdNavigation.contains(key) {
            sequence += 1
            let id = sequence
            let result = try await withCheckedThrowingContinuation { continuation in
                heldNavigation[id] = HeldNavigation(key: key, value: value, continuation: continuation)
            }
            cancellationObserved.append(Task.isCancelled)
            return result
        }
        return value
    }
    func releaseStructures(_ key: String) {
        for id in heldStructures.keys.sorted() where heldStructures[id]?.key == key {
            let value = heldStructures.removeValue(forKey: id)!
            value.continuation.resume(returning: value.value)
        }
    }
    func releaseNavigation(_ key: String) {
        for id in heldNavigation.keys.sorted() where heldNavigation[id]?.key == key {
            let value = heldNavigation.removeValue(forKey: id)!
            value.continuation.resume(returning: value.value)
        }
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        sectionRequests.append(locator)
        let chapter: Int
        switch locator.position {
        case .legacyLine(let line): chapter = line / 10
        case .canonicalRef(let ref): chapter = Int(ref.split(separator: " ").last!)!
        }
        func target(_ n: Int) -> TextLocator {
            .init(backend: locator.backend, workKey: locator.workKey,
                position: locator.backend == .otzaria ? .legacyLine(n * 10) : .canonicalRef(locator.workKey + " " + String(n)))
        }
        let text = "מקור " + locator.persistenceKey
        return LibraryTextSection(locator: locator, displayRef: locator.persistenceKey, heRef: text,
            segments: [.init(locator: locator, heRef: text, primaryText: text, translation: nil)],
            previous: chapter > 1 ? target(chapter - 1) : nil,
            next: chapter < 3 ? target(chapter + 1) : nil,
            versions: [], links: [], origin: .remote)
    }
    func section(at locator: TextLocator, version: LibraryTextVersionSelection) async throws -> LibraryTextSection {
        try await section(at: locator)
    }
}
struct LibraryReaderRenderModel: Sendable { let body: String }
@MainActor enum MaktabahBackendAdapter {
    static func preparedRenderModel(from section: LibraryTextSection) async throws -> LibraryReaderRenderModel {
        .init(body: section.segments.map(\.primaryText).joined(separator: "\n"))
    }
    static func content(from section: LibraryTextSection, renderModel: LibraryReaderRenderModel) throws -> BookContent {
        .init(id: try LegacyIdentityRegistry.shared.id(for: section.locator),
              nash: renderModel.body, heRef: section.heRef, backendLocator: section.locator)
    }
}
struct ContentRenderPayload {
    let bookId: Int?
    let text: String
    init(bookId: Int? = nil, text: String, content: BookContent? = nil, keepScrollPosition: Bool = false) {
        self.bookId = bookId; self.text = text
    }
}
@MainActor final class BookPageCache {
    static let shared = BookPageCache()
    func set(bookId: Int, content: BookContent) {}
}
struct QualifiedEntry: Sendable { let locator: TextLocator }
actor QualifiedLocatorStore {
    static let shared = QualifiedLocatorStore()
    func entries() -> [QualifiedEntry] { [] }
    func record(_ locator: TextLocator, title: String) throws { fatalError("Unqualified history storage") }
}
struct HistoryBoundary {
    struct Entry { let lastContentId: Int }
    var entriesByBookId: [Int: Entry] { [:] }
    func updateLastContentId(_ id: Int, for bookId: Int) { fatalError("Unqualified history write") }
}
@MainActor final class LibraryDataManager {
    static let shared = LibraryDataManager()
    func getBook(_ ids: [Int]) -> [BooksData] { fatalError("Unqualified catalog read") }
    func loadBookInfo(_ id: Int, completion: () -> Void) { fatalError("Unqualified catalog read") }
}
enum DatabaseError: LocalizedError {
    case bookNotFound(Int)
    var errorDescription: String? { "Unused legacy boundary" }
}

@MainActor @Observable final class ReaderViewModel {
__ORIGINAL_BOOK__
__ORIGINAL_EDITION__
__ORIGINAL_LOCATOR__
__ORIGINAL_TOC__
__ORIGINAL_SLIDER__
__ORIGINAL_PUBLISHER__
    var currentDestination: LibraryReaderDestination?
    var selectedSegmentLocator: TextLocator?
    var navigationItems: [LibraryNavigationItem] = []
    var backendSection: LibraryTextSection?
    var backendRenderModel: LibraryReaderRenderModel?
    var backendLoadTask: Task<Void, Never>?
    var pendingReaderScrollTarget: ReaderScrollTarget?
    let contentLoadCoordinator = ReaderContentLoadCoordinator()
    var state: ViewModelState = .idle
    var contentText = ""
    var currentContentId = 0
    var currentPage: Int?
    var currentPart: Int?
    var currentHeRef: String?
    var currentID: Int?
    var recordHistory = false
    @ObservationIgnored nonisolated let bookConnectionMutex = Mutex(BookConnection())
    var bookConnection: BookConnection { bookConnectionMutex.withLock { $0 } }
    let historyVM = HistoryBoundary()
    var contentPayload = ContentRenderPayload(text: "")
    var onPayloadChanged: ((ContentRenderPayload) -> Void)?
    var onContentChanged: ((BookContent) -> Void)?
    var onNavigationLimitsChanged: (() -> Void)?
    var onNeedScrollToTop: (() -> Void)?
    var onError: ((Error) -> Void)?
    var targetAnnotation: Int?
    var annotationEvent: Int?
    init(book: BooksData) { currentBook = book }
    func loadAnnotations() {}
    func clearSearchHighlight() {}
    func updateWindowTitle(book: BooksData?, page: Int?, part: Int?) {}
}
