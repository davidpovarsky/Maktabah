//
//  LibraryViewModel.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 18/06/26.
//

import Combine
import Foundation
import Observation
import Synchronization

@Observable
final class LibraryViewModel: ViewModelBase {
    // MARK: - Shared

    let dataManager: LibraryCatalogStore = .shared
    let historyManager: HistoryViewModel = .shared

    // MARK: - State Properties

    #if os(iOS)
    @ObservationIgnored let nativeRoutingPublication = MaktabahNativeLibraryListPublication()
    #endif

    var displayedCategories: [CategoryData] = [] {
        willSet {
            #if os(iOS)
            nativeRoutingPublication.categoriesWillPublish()
            #endif
        }
    }
    var filterMode: LibraryFilterMode = .all
    var isFlatMode: Bool = false
    var selectedBookId: Int?
    var rootCategories: [CategoryData] = [] {
        willSet {
            #if os(iOS)
            nativeRoutingPublication.originalRootsWillPublish()
            #endif
        }
    }
    var selectedBookIds: Set<Int> = []
    var isSelectionMode = false
    var isBulkDownloading = false
    var isDownloadModal = false
    var singleBookToDelete: BooksData?
    let reloadTask = Mutex<Task<Void, Never>?>(nil)
    var availableUpdateCount: Int = 0
    private var libraryLoadGeneration: UInt64 = 0
    private(set) var loadedBackendID: BackendID?
    private(set) var loadedBackendGeneration: UInt64?
    var _showOnlyDownloadedTracker: Bool = false

    var onStateChanged: ((ViewModelState) -> Void)?
    var state: ViewModelState = .loading {
        didSet {
            onStateChanged?(state)
        }
    }

    var isApplyingFilter = false

    var showOnlyDownloaded: Bool = UserDefaults.standard.integer(forKey: "filterSegmentIndex") == 1 {
        didSet {
            #if os(iOS)
            UserDefaults.standard.set(showOnlyDownloaded ? 1 : 0, forKey: "filterSegmentIndex")
            #endif
            guard !isApplyingFilter else { return }
            #if os(iOS)
            guard showOnlyDownloaded != oldValue else { return }
            applyFilter(showOnlyDownloaded ? .downloaded : .all)
            #else
            resetAuthorPagination()
            updateDisplayedCategories()
            #endif
        }
    }

    var searchQuery: String = "" {
        willSet {
            #if os(iOS)
            nativeRoutingPublication.query.queryWillSet(newValue)
            nativeRoutingPublication.willPublish()
            #endif
        }
        didSet {
            #if os(iOS)
            defer { nativeRoutingPublication.query.queryDidSet(searchQuery) }
            #endif
            guard searchQuery != oldValue else { return }
            #if os(iOS)
            let nativeSearch = nativeRoutingPublication.beginOriginalSearch()
            #endif
            searchTask?.cancel()
            searchTask = Task { [weak self] in
                #if os(iOS)
                defer { self?.nativeRoutingPublication.finishOriginalSearch(nativeSearch) }
                #endif
                try? await Task.sleep(for: .seconds(0.3))
                guard !Task.isCancelled else { return }
                #if os(iOS)
                self?.nativeRoutingPublication.query.searchWillApply(nativeSearch)
                #endif
                self?.performSearch(self?.searchQuery ?? "")
                #if os(iOS)
                self?.nativeRoutingPublication.query.searchDidApply(nativeSearch)
                #endif
            }
        }
    }

    var searchTask: Task<Void, Never>?

    var viewMode: LibraryViewMode = .init(
        rawValue: UserDefaults.standard.integer(forKey: "libraryViewMode")
    ) ?? .category {
        didSet {
            #if os(iOS)
            UserDefaults.standard.set(viewMode.rawValue, forKey: "libraryViewMode")
            #endif
            if viewMode == .author, !_hasBuiltAuthorHierarchy {
                _authorHierarchy = dataManager.buildAuthorHierarchy()
                _hasBuiltAuthorHierarchy = true
            }
            resetAuthorPagination()
            updateDisplayedCategories()
        }
    }

    var showingDeleteConfirmation = false
    var showingImportSheet = false
    var showingUpdateSheet = false
    var importErrorMessage: String?
    var showImportSuccessAlert = false

    #if os(macOS)
    let updateSubject = PassthroughSubject<LibraryUpdate, Never>()
    #endif

    // MARK: - Internal Trackers & Subscriptions

    var updateTrigger: Int = 0

    var selectedAuthorId: Int? {
        didSet {
            resetAuthorPagination()
            updateDisplayedCategories()
        }
    }

    var baseCategories: [CategoryData] = [] {
        willSet {
            #if os(iOS)
            nativeRoutingPublication.originalBaseWillPublish(newValue)
            #endif
        }
        didSet {
            #if os(iOS)
            nativeRoutingPublication.originalBaseDidPublish(baseCategories)
            #endif
        }
    }
    var bookLookup: [Int: (category: CategoryData, book: BooksData)] = [:]
    let lookupQueue = SerialTaskQueue()

    var hasLoadedLibrary = false
    var _cachedDisplayedCategories: [CategoryData] = []
    var _authorHierarchy: [CategoryData] = []
    var _hasBuiltAuthorHierarchy = false
    let authorPageSize = 100
    var _displayedAuthorCount: Int = 0
    var _allFilteredAuthors: [CategoryData] = []
    var _displayedFilteredCount: Int = 0

    let refreshSubject = PassthroughSubject<Void, Never>()
    var bulkDownloadTask: Task<Void, Never>?

    // MARK: - Init

    override init() {
        super.init()
        #if os(iOS)
        filterMode = showOnlyDownloaded ? .downloaded : .all
        #endif
        MainActor.assumeIsolated {
            setupObservers()
        }
    }

    // MARK: - Shared Helpers

    func isBookDownloaded(_ book: BooksData) -> Bool {
        if let isDownloaded = OtzariaLibraryPolicy.isBookDownloaded(book) { return isDownloaded }
        if let locator = book.backendLocator {
            return LibraryOfflineAvailabilityController.shared.isInstalled(
                workKey: locator.workKey,
                backendID: locator.backend
            )
        }
        return IntegrationCache.shared.isBookIntegrated(book)
    }

    /// The engine downloads and removes single works (Sefaria). Otzaria has
    /// every book in place, so there is nothing to download, select or delete.
    @MainActor
    var managesOfflineWorks: Bool {
        LibraryOfflineAvailabilityController.shared.supportsWorkOfflineManagement
    }

    @MainActor
    var supportsDownloadedFilter: Bool { managesOfflineWorks }

    @MainActor
    var supportsAuthorGrouping: Bool {
        BackendCoordinator.shared.activeCapabilities.contains(.authors)
    }

    /// Matches the check that `BookMutationEngine` makes before an import.
    @MainActor
    var canImportBooks: Bool { MaktabahBookUpdateSafety.isMaktabahActive }

    // MARK: - Data Preparation (Unified)

    func prepareData() {
        // Digunakan oleh macOS saat data pertama kali dimuat
        rootCategories = dataManager.allRootCategories
        setBaseCategories(rootCategories, reload: false)
    }

    @MainActor
    func loadLibrary() async {
        let coordinator = BackendCoordinator.shared
        if hasLoadedLibrary,
           loadedBackendID == coordinator.activeBackendID,
           loadedBackendGeneration == coordinator.generation {
            return
        }
        await load()
    }

    @MainActor
    func refreshLibrary() async {
        libraryLoadGeneration &+= 1
        let refreshGeneration = libraryLoadGeneration
        let backendID = BackendCoordinator.shared.activeBackendID
        let backendGeneration = BackendCoordinator.shared.generation
        state = .loading
        hasLoadedLibrary = false
        loadedBackendID = nil
        loadedBackendGeneration = nil
        dataManager.resetState()
        await dataManager.reloadAllData()
        guard !Task.isCancelled,
              refreshGeneration == libraryLoadGeneration,
              BackendCoordinator.shared.activeBackendID == backendID,
              BackendCoordinator.shared.generation == backendGeneration else { return }
        await load()
        applyFilter(filterMode)
    }

    @MainActor
    private func load() async {
        libraryLoadGeneration &+= 1
        let requestGeneration = libraryLoadGeneration
        let backendID = BackendCoordinator.shared.activeBackendID
        let backendGeneration = BackendCoordinator.shared.generation
        state = .loading
        await dataManager.loadData()
        guard !Task.isCancelled,
              requestGeneration == libraryLoadGeneration,
              BackendCoordinator.shared.activeBackendID == backendID,
              BackendCoordinator.shared.generation == backendGeneration else { return }
        guard dataManager.isDataLoaded,
              dataManager.loadedBackendID == backendID,
              dataManager.loadedBackendGeneration == backendGeneration else {
            // A load that a newer one replaced has not failed; the newer one
            // publishes its own state.
            if dataManager.didLoadFail { showLoadFailure() }
            return
        }
        // The shelves are ready. Checking every downloaded archive (or waiting
        // for the embedded engine) only marks books, unless the list is limited
        // to the downloaded ones.
        if showOnlyDownloaded {
            await LibraryOfflineAvailabilityController.shared.refresh()
        } else {
            LibraryOfflineAvailabilityController.shared.scheduleRefresh()
        }
        guard !Task.isCancelled,
              requestGeneration == libraryLoadGeneration,
              BackendCoordinator.shared.activeBackendID == backendID,
              BackendCoordinator.shared.generation == backendGeneration else { return }
        #if os(iOS)
        dropOptionsTheEngineLacks()
        #endif
        rootCategories = dataManager.allRootCategories
        // An unused author list may still belong to the previous engine.
        _hasBuiltAuthorHierarchy = false
        if viewMode == .author {
            _authorHierarchy = dataManager.buildAuthorHierarchy()
            _hasBuiltAuthorHierarchy = true
        }

        setBaseCategories(rootCategories, reload: false)
        resetAuthorPagination()
        updateDisplayedCategories()
        state = .loaded
        hasLoadedLibrary = dataManager.isDataLoaded
        loadedBackendID = backendID
        loadedBackendGeneration = backendGeneration
    }

    /// Books of a previous engine must not stay behind the error.
    @MainActor
    private func showLoadFailure() {
        rootCategories = []
        _authorHierarchy = []
        _hasBuiltAuthorHierarchy = true
        setBaseCategories([], reload: false)
        resetAuthorPagination()
        updateDisplayedCategories()
        _hasBuiltAuthorHierarchy = false
        state = .error(String(localized: "library.load.failed"))
    }

    #if os(iOS)
    /// An option saved with another engine would stay on without a control
    /// that turns it off.
    @MainActor
    private func dropOptionsTheEngineLacks() {
        if viewMode == .author, !supportsAuthorGrouping { viewMode = .category }
        if showOnlyDownloaded, !supportsDownloadedFilter { showOnlyDownloaded = false }
        if isSelectionMode, !managesOfflineWorks { exitSelectionMode() }
    }
    #endif

    func setBaseCategories(_ categories: [CategoryData], reload: Bool) {
        baseCategories = categories
        #if os(macOS)
        buildBookLookup()
        #endif
    }

    func buildBookLookup() {
        #if os(macOS)
        lookupQueue.cancelAll()
        lookupQueue.enqueue { @MainActor [weak self] in
            guard let self else { return }
            var newLookup: [Int: (category: CategoryData, book: BooksData)] = [:]

            func traverse(_ category: CategoryData) {
                for child in category.children {
                    if let book = child as? BooksData {
                        newLookup[book.id] = (category, book)
                    } else if let sub = child as? CategoryData {
                        traverse(sub)
                    }
                }
            }

            for category in displayedCategories {
                traverse(category)
            }

            bookLookup = newLookup
        }
        #endif
    }

    // MARK: - Migration Support

    func migrateBookId(from oldId: Int, to newId: Int) {
        if selectedBookIds.contains(oldId) {
            selectedBookIds.remove(oldId)
            selectedBookIds.insert(newId)
        }
        if selectedBookId == oldId {
            selectedBookId = newId
        }
        if let entry = bookLookup.removeValue(forKey: oldId),
           let migratedBook = dataManager.booksById[newId]
        {
            bookLookup[newId] = (entry.category, migratedBook)
        }
        if singleBookToDelete?.id == oldId {
            singleBookToDelete = dataManager.getBook([newId]).first
        }

        // Reload all data references from the database manager (which was already reloaded in LibraryCatalogStore)
        rootCategories = dataManager.allRootCategories
        _hasBuiltAuthorHierarchy = false
        if viewMode == .author {
            _authorHierarchy = dataManager.buildAuthorHierarchy()
            _hasBuiltAuthorHierarchy = true
        }

        // Apply the filter to rebuild baseCategories, displayedCategories, and bookLookup
        #if os(iOS)
        applyFilter(showOnlyDownloaded ? .downloaded : filterMode)
        #else
        applyFilter(filterMode)
        #endif
    }

    func isNetworkFailure(_ error: Error) -> Bool {
        BookDownloadManager.isNetworkFailure(error)
    }

    // MARK: - Periodic Book Update Check

    func checkBookUpdatesPeriodically(force: Bool = false) {
        BookUpdateManager.shared.checkBookUpdatesPeriodically(
            force: force
        ) { [weak self] count in
            self?.availableUpdateCount = count
        }
    }
}
