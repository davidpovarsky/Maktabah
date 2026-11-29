// Compilation boundaries for exact original category source excerpts.
// These types provide no UIKit, database, filtering, debounce or native success.
// The generated source manifest identifies every original declaration used.
import Foundation
@preconcurrency import Combine
import Observation
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost

struct StringInterner: Sendable {
    static let shared = StringInterner()
    func intern(_ value: String) -> String { value }
}
extension String {
    func normalizeArabic(_ value: Bool) -> String { self }
}
extension Array {
    func insertionIndex(for value: Element, by ordered: (Element, Element) -> Bool) -> Int {
        firstIndex { !ordered($0, value) } ?? count
    }
}
struct BoundaryBookLocator: Sendable { let persistenceKey: String }
final class BooksData: @unchecked Sendable {
    let id: Int
    let book: String
    let backendLocator: BoundaryBookLocator?
    init(_ id: Int, _ title: String) {
        self.id = id; book = title
        backendLocator = .init(persistenceKey: "boundary-book-\(id)")
    }
}
enum BackendID: Sendable { case otzaria, sefaria }
@MainActor final class BackendCoordinator: ObservableObject {
    static let shared = BackendCoordinator()
    @Published var activeBackendID = BackendID.otzaria
    @Published var generation: UInt64 = 9
    @Published var isTransitioning = false
}
enum ActionAppIdentityBridge {
    static func actionBackend(_ backend: BackendID) -> ActionBackendID {
        switch backend {
        case .otzaria: .otzaria
        case .sefaria: .sefaria
        }
    }
}
extension Notification.Name {
    static let booksChanged = Self("boundary.booksChanged")
    static let bookIntegrated = Self("boundary.bookIntegrated")
    static let bookIdMigrated = Self("boundary.bookIdMigrated")
    static let libraryFolderChanged = Self("boundary.libraryFolderChanged")
}

/* ORIGINAL_CATEGORY_DATA */
/* ORIGINAL_LIBRARY_IDENTIFIERS */
/* ORIGINAL_LIBRARY_ITEM */
/* ORIGINAL_LIBRARY_ERROR */
/* ORIGINAL_LIBRARY_PLAN */
/* ORIGINAL_COMPONENT_OBSERVATION */
/* ORIGINAL_QUERY_BASE_PUBLICATION */

@MainActor @Observable final class LibraryViewModel {
    enum State { case loaded, loading }
    enum ViewMode { case category, author }
    enum FilterMode { case all, downloaded }
    var state = State.loaded
    var hasLoadedLibrary = true
    var loadedBackendID = BackendID.otzaria
    var loadedBackendGeneration: UInt64? = 9
    var viewMode = ViewMode.category
    var filterMode = FilterMode.all
    var isFlatMode = false
    var displayedCategories: [CategoryData] = []
    let nativeRoutingPublication = MaktabahNativeLibraryListPublication()
    private(set) var lookupRebuilds = 0
    /* ORIGINAL_ROOT_PROPERTY */
    /* ORIGINAL_BASE_PROPERTY */
    /* ORIGINAL_BASE_SETTER */
    private func buildBookLookup() { lookupRebuilds += 1 }
}
@MainActor class iOSHierarchicalCollectionViewController {
    /* ORIGINAL_CANONICAL_READER */
}
@MainActor final class iOSLibraryViewController: iOSHierarchicalCollectionViewController {
    let viewModel: LibraryViewModel
    init(_ model: LibraryViewModel) { viewModel = model }
}

@MainActor final class MaktabahNativeLibraryQueryBinding {
    /* ORIGINAL_QUERY_HOST */
    /* ORIGINAL_SCOPE_CATALOG */
    let sceneID: UIStableID
    private let retainedController: iOSLibraryViewController
    private var host: Host?
    private var categoryCatalog: ScopeCatalog?
    private var accessing = false
    private var retiring = false
    private var mounted = true
    private var retained: Int?
    private var pending: Int?
    // Explicit surface boundary: no UI geometry or native acknowledgement is tested here.
    var isAvailable = true
    init(model: LibraryViewModel) {
        sceneID = UIStableID(rawValue: "canonical-control.scene")!
        retainedController = iOSLibraryViewController(model)
        host = Host(controller: retainedController, model: model, token: UUID(), blocked: { false })
    }
    /* ORIGINAL_SCOPE_LOOKUP */
    /* ORIGINAL_QUERY_STALE */
    func retainedCategory(_ record: NativeLibraryQueryIntentService.ScopeRecord) throws -> CategoryData {
        guard let categoryCatalog else { throw stale() }
        return try categoryCatalog.entry(record).category
    }
    func retainedIdentity(_ record: NativeLibraryQueryIntentService.ScopeRecord) throws -> LibraryTreeItemIdentifier {
        guard let categoryCatalog else { throw stale() }
        return try categoryCatalog.entry(record).identity
    }
}
