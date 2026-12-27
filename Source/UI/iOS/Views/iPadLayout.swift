//
//  iPadLayout.swift
//  Maktabah-iOS
//
//

import SwiftUI
import UIKit

struct iPadLayout: View {
    @Bindable var bManager: iOSNavigationManager
    @MaayanotNativeRecordedBinding var selectedTab: iOSTab
    @MaayanotNativeRecordedBinding var columnVisibility: NavigationSplitViewVisibility
    @MaayanotNativeRecordedBinding var showSettings: Bool
    @Bindable var sidebar: ReaderSidebarPageCoordinator

    @State private var showingAddFavorites = false
    @State private var showingProfilesSheet = false
    @State private var preferredLibraryCompactColumn: NavigationSplitViewColumn = .detail
    @State private var tocColumnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State private var isReadingBook = false
    /// The cards on screen, and the one that opened the current book.
    @State private var readerZoom = MaayanotReaderZoom()
    @State private var pendingZoomSource: String?
    /// The tab that shows the open book. The selection stays on the
    /// reader's own `.viewer`, which routes and menu commands rely on.
    @State private var readerHost: iOSTab = .viewer
    /// The screen a book was opened over, until the book covers it.
    @State private var screenBelowOpening: iOSTab?
    @State private var sidebarPresented = false
    @State private var windowWidth: CGFloat = 0
    @State private var windowBottomInset: CGFloat = 0
    @State private var readerColumnWidth: CGFloat = 0
    @State private var librarySearch = ReaderSidebarPageCoordinator()
    @State private var recentAnnotations: [MaayanotRecentAnnotation] = []
    @State private var tabCustomization = TabViewCustomization()
    @StateObject private var rootTabBar = MaayanotRootTabBarVisibility()
    @AppStorage("maayanot.library.showsList") private var libraryShowsList = false
    @AppStorage("lastSelectedTab") private var savedSelectedTab: iOSTab = .viewer
    @StateObject private var historyViewModel = HistoryViewModel.shared
    @StateObject private var backendCoordinator = BackendCoordinator.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.maayanotNativeRoutingSession) private var routingSession
    @Environment(\.locale) private var locale

    private var localized: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var readerIsActive: Bool {
        selectedTab == .viewer && isReadingBook && bManager.activeTab != nil
    }

    /// The tab on screen: the search tab also while it shows a book.
    private var shownTab: iOSTab {
        guard selectedTab == .viewer, isReadingBook else { return selectedTab.canonical }
        return readerHost == .search ? .search : screenBelowOpening ?? .viewer
    }

    /// Closes the book onto the screen it was opened from.
    private func closeReader() {
        guard isReadingBook else { return }
        // Another book was chosen meanwhile, so the row is not its place.
        if readerHost == .search, !bManager.closesOntoSearchRow { readerZoom.source = nil }
        isReadingBook = false
        screenBelowOpening = nil
        if readerHost == .search, selectedTab == .viewer { selectedTab = .search }
    }

    /// What the Back button does: leaves the reader, whose tab stays open at its place.
    private func leaveReader() {
        tocColumnVisibility = .detailOnly
        closeReader()
    }

    /// Only a book its search result opened leaves by a pinch: elsewhere the
    /// reader is for study and must not close by accident (owner's decision).
    private var pinchBack: (() -> Void)? {
        // The search window and the open books lie over the page in the same view.
        guard readerHost == .search, bManager.closesOntoSearchRow,
              !sidebar.librarySearchIsPresented, !sidebar.overview.isRequested else { return nil }
        return { leaveReader() }
    }

    private func resumeReader() {
        screenBelowOpening = nil
        readerHost = .viewer
        readerZoom.source = nil
        isReadingBook = true
    }

    private var readerDetailBackground: Color {
        bManager.activeTab == nil ? Color.appBackground : TextViewState.shared.backgroundColor.color
    }

    /// The search field gets what the bar's buttons leave, so it never lies under them.
    private var librarySearchWidth: CGFloat {
        let library = bManager.libraryViewModel
        var buttons = 1 // the assistant
        if libraryShowsList { buttons += 1 }
        if bManager.activeTab != nil { buttons += 1 }
        if !library.searchQuery.isEmpty { buttons += 1 }
        if library.isSelectionMode {
            buttons += 1 // Done
        } else if libraryShowsList || !library.searchQuery.isEmpty {
            if library.supportsAuthorGrouping { buttons += 1 }
            if library.supportsDownloadedFilter { buttons += 1 }
        }
        return LibrarySearchFieldRoom.width(window: windowWidth, buttonsBesideMenu: buttons)
    }

    /// The reader's bottom bar spans the window, also with the book in place:
    /// without this its first button covers the open sidebar (seen in app 10).
    private var readerBottomBarInset: CGFloat {
        guard tocColumnVisibility != .detailOnly, readerColumnWidth > 0, horizontalSizeClass != .compact else { return 0 }
        return max(0, windowWidth - readerColumnWidth)
    }

    private var windowBackground: Color {
        readerIsActive ? readerDetailBackground : Color.appBackground
    }

    var libraryOnly = false

    private var selectedRoute: Binding<MaayanotSidebarRoute> {
        Binding(
            get: { .primary(shownTab) },
            set: { handleSidebarRoute($0) }
        )
    }

    private func handleSidebarRoute(_ route: MaayanotSidebarRoute) {
        switch route {
        case .primary(let tab):
            if tab == .viewer && selectedTab == .viewer && isReadingBook {
                isReadingBook = false
            }
            selectedTab = tab.canonical
        case .libraryAll:
            bManager.libraryViewModel.showOnlyDownloaded = false
            isReadingBook = false
            selectedTab = .viewer
        case .libraryDownloaded:
            bManager.libraryViewModel.showOnlyDownloaded = true
            isReadingBook = false
            selectedTab = .viewer
        case .libraryOpenTabs:
            selectedTab = .viewer
            if bManager.activeTab != nil {
                resumeReader()
            } else {
                bManager.showingTabsList = true
            }
        case .libraryProfiles:
            showingProfilesSheet = true
        case .searchAll:
            selectedTab = .search
        case .searchBookFilter:
            selectedTab = .search
            bManager.unifiedSearchSession.showsBookFilterSheet = true
        case .annotationsAll:
            bManager.annotationViewModel.searchScope = .all
            bManager.annotationViewModel.kindFilter = .all
            selectedTab = .annotations
        case .annotationsHighlights:
            bManager.annotationViewModel.searchScope = .all
            bManager.annotationViewModel.kindFilter = .highlights
            selectedTab = .annotations
        case .annotationsNotes:
            bManager.annotationViewModel.searchScope = .all
            bManager.annotationViewModel.kindFilter = .notes
            selectedTab = .annotations
        case .historyRecent:
            selectedTab = .history
        case .historyFavorites:
            selectedTab = .history
        case .recentBook(let id):
            openSidebarBook(id, in: historyViewModel.historyBooks)
        case .favoriteBook(let id):
            openSidebarBook(id, in: historyViewModel.favoriteBooks)
        case .recentSearch(let query):
            selectedTab = .search
            bManager.unifiedSearchSession.query = query
            bManager.unifiedSearchSession.runSearch()
        case .recentAnnotation(let id):
            guard let annotation = AnnotationStore.shared.loadAnnotationById(id) else { return }
            AnnotationViewControllerWrapper.Coordinator.open(annotation, using: bManager)
        case .settings:
            showSettings = true
        }
    }

    private func openSidebarBook(_ id: Int, in books: [BooksData]) {
        guard let book = books.first(where: { $0.id == id }) else { return }
        bManager.libraryViewModel.selectBook(book, using: bManager)
    }

    // MARK: - Expanded tab sidebar: shortcuts, then each tab's own recent items

    private static let recentItemCount = 5

    private func sidebarTab(
        _ title: String, systemImage: String, route: MaayanotSidebarRoute, badge: Int = 0,
        @ViewBuilder content: @escaping () -> some View
    ) -> some TabContent<MaayanotSidebarRoute> {
        Tab(title, systemImage: systemImage, value: route) {
            content().background { MaayanotRootTabBarHider(visibility: rootTabBar) }
        }
        .badge(badge)
        .defaultVisibility(.hidden, for: .tabBar)
        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
        .tabPlacement(.sidebarOnly)
    }

    @TabContentBuilder<MaayanotSidebarRoute>
    private var librarySidebarSection: some TabContent<MaayanotSidebarRoute> {
        TabSection(iOSTab.viewer.title) {
            sidebarTab(localized(.allBooks), systemImage: "books.vertical", route: .libraryAll) { viewerTabContent }
            if bManager.libraryViewModel.supportsDownloadedFilter {
                sidebarTab(localized("Downloaded", "ספרים במכשיר"), systemImage: "arrow.down.circle", route: .libraryDownloaded) { viewerTabContent }
            }
            if !bManager.openTabs.isEmpty {
                sidebarTab(localized("Open Tabs", "לשוניות פתוחות"), systemImage: "square.on.square",
                           route: .libraryOpenTabs, badge: bManager.openTabs.count) { viewerTabContent }
            }
            if workspace != nil {
                sidebarTab(localized(.studyProfiles), systemImage: "person.crop.circle", route: .libraryProfiles) { viewerTabContent }
            }
            ForEach(historyViewModel.historyBooks.prefix(Self.recentItemCount)) { book in
                sidebarTab(book.book, systemImage: "book.closed", route: .recentBook(book.id)) { viewerTabContent }
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
        .tabPlacement(.sidebarOnly)
    }

    @TabContentBuilder<MaayanotSidebarRoute>
    private var searchSidebarSection: some TabContent<MaayanotSidebarRoute> {
        TabSection(iOSTab.search.title) {
            sidebarTab(localized(.searchAllBooks), systemImage: "magnifyingglass", route: .searchAll) { searchTabContent }
            sidebarTab(localized(.filterByBooks), systemImage: "book", route: .searchBookFilter,
                       badge: bManager.unifiedSearchSession.selectedBookIds.count) { searchTabContent }
            ForEach(bManager.searchViewModel.searchHistory.prefix(Self.recentItemCount), id: \.self) { query in
                sidebarTab(query, systemImage: "clock", route: .recentSearch(query)) { searchTabContent }
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
        .tabPlacement(.sidebarOnly)
    }

    @TabContentBuilder<MaayanotSidebarRoute>
    private var annotationsSidebarSection: some TabContent<MaayanotSidebarRoute> {
        TabSection(iOSTab.annotations.title) {
            sidebarTab(localized("All Annotations", "כל ההערות"), systemImage: "quote.closing", route: .annotationsAll) { annotationsTabContent }
            sidebarTab(localized("Highlights", "סימונים"), systemImage: "highlighter", route: .annotationsHighlights) { annotationsTabContent }
            sidebarTab(localized("Notes", "הערות אישיות"), systemImage: "note.text", route: .annotationsNotes) { annotationsTabContent }
            ForEach(recentAnnotations) { item in
                sidebarTab(item.title, systemImage: item.hasNote ? "note.text" : "highlighter",
                           route: .recentAnnotation(item.id)) { annotationsTabContent }
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
        .tabPlacement(.sidebarOnly)
    }

    /// Recent books already lead the Library section, so History lists the
    /// books the reader chose to keep.
    @TabContentBuilder<MaayanotSidebarRoute>
    private var historySidebarSection: some TabContent<MaayanotSidebarRoute> {
        TabSection(iOSTab.history.title) {
            sidebarTab(localized("Reading History", "היסטוריית קריאה"), systemImage: "clock", route: .historyRecent) { historyTabContent }
            ForEach(historyViewModel.favoriteBooks.prefix(Self.recentItemCount)) { book in
                sidebarTab(book.book, systemImage: "star.fill", route: .favoriteBook(book.id)) { historyTabContent }
            }
        }
        .defaultVisibility(.hidden, for: .tabBar)
        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
        .tabPlacement(.sidebarOnly)
    }

    private func loadRecentAnnotations() async {
        let items = await Task.detached(priority: .userInitiated) {
            AnnotationStore.shared.loadAnnotations()
                .sorted { ($0.lastModified ?? 0) > ($1.lastModified ?? 0) }
                .prefix(5)
                .compactMap(MaayanotRecentAnnotation.init)
        }.value
        guard !Task.isCancelled else { return }
        recentAnnotations = items
    }

    private var tabs: some View {
        TabView(selection: selectedRoute) {
            Tab(iOSTab.viewer.title, systemImage: iOSTab.viewer.icon, value: MaayanotSidebarRoute.primary(.viewer)) {
                viewerTabContent
                    .modifier(MaayanotNativeViewerParentSurface(manager: bManager, selectedTab: selectedTab))
                    .background { MaayanotRootTabBarHider(visibility: rootTabBar) }
            }
            .customizationID("root.viewer")
            .customizationBehavior(.disabled, for: .tabBar, .sidebar)

            if iOSTab.search.isAvailable(for: backendCoordinator.activeCapabilities) {
                Tab(iOSTab.search.title, systemImage: iOSTab.search.icon, value: MaayanotSidebarRoute.primary(.search)) {
                    searchTabContent
                        .background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                }
                .customizationID("root.search")
                .customizationBehavior(.disabled, for: .tabBar, .sidebar)
            }

            if !libraryOnly {
                if iOSTab.author.isAvailable(for: backendCoordinator.activeCapabilities) {
                    Tab(iOSTab.author.title, systemImage: iOSTab.author.icon, value: MaayanotSidebarRoute.primary(.author)) {
                        authorTabContent
                            .background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                    }
                    .customizationID("root.author")
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                }

                Tab(iOSTab.annotations.title, systemImage: iOSTab.annotations.icon, value: MaayanotSidebarRoute.primary(.annotations)) {
                    annotationsTabContent
                        .background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                }
                .customizationID("root.annotations")
                .customizationBehavior(.disabled, for: .tabBar, .sidebar)

                Tab(iOSTab.history.title, systemImage: iOSTab.history.icon, value: MaayanotSidebarRoute.primary(.history)) {
                    historyTabContent
                        .background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                }
                .customizationID("root.history")
                .customizationBehavior(.disabled, for: .tabBar, .sidebar)
            }

            if horizontalSizeClass != .compact && sidebarPresented {
                librarySidebarSection
                if iOSTab.search.isAvailable(for: backendCoordinator.activeCapabilities) {
                    searchSidebarSection
                }
                if !libraryOnly {
                    annotationsSidebarSection
                    historySidebarSection
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { windowBottomInset = $0 }
        .tabViewCustomization($tabCustomization)
        // The footer scrolls at the end of the list, out of sight; the bottom bar stands still below it.
        .tabViewSidebarBottomBar {
            MaayanotSidebarBottomBar(showSettings: $showSettings, sidebarPresented: $sidebarPresented,
                                     windowBottomInset: windowBottomInset)
        }
        .overlay(alignment: .topLeading) {
            MaayanotRootTabSidebarGate(visibility: rootTabBar)
        }
    }

    private var stage: some View {
        MaayanotReaderStage(isOpen: readerIsActive, zoom: readerZoom, paper: readerDetailBackground, onPinchBack: pinchBack,
                            // Covered now, so Back finds the library its label names.
                            onLanded: { screenBelowOpening = nil }) { tabs } reader: { fullScreenReaderContent }
    }

    /// The book in place, as in the original. Never push it into a screen's
    /// NavigationStack: see MaayanotReaderStage.
    var body: some View {
        stage
        // Above the tabs, so the opened window covers them.
        .overlay {
            if readerIsActive {
                ReaderLibrarySearchMorph(manager: bManager, sidebar: sidebar, sharesCatalogueQuery: false)
            } else if selectedTab == .viewer {
                ReaderLibrarySearchMorph(manager: bManager, sidebar: librarySearch, sharesCatalogueQuery: false)
            }
        }
        .environment(\.maayanotRootTabBarVisibility, rootTabBar)
        .themeTint()
        .background(windowBackground.ignoresSafeArea())
        .onChange(of: readerIsActive, initial: true) { _, active in bManager.isReaderOnScreen = active }
        .sheet(isPresented: $showingAddFavorites) {
            iOSAddFavoriteSheet(viewModel: historyViewModel)
        }
        .sheet(isPresented: $showingProfilesSheet) {
            if let workspace {
                StudyProfileManagementView(workspace: workspace, manager: bManager)
                    .environment(\.maayanotNativeRoutingSession, routingSession)
            }
        }
        .onAppear {
            guard !libraryOnly else { return }
            // iOSMainView has chosen the tab, with the restored book in mind. Choosing the last tab
            // again here switched tabs in sight.
            savedSelectedTab = selectedTab.canonical
            if bManager.unifiedSearchSession.selectedBookIds != bManager.searchViewModel.selectedBookIds {
                bManager.unifiedSearchSession.selectedBookIds = bManager.searchViewModel.selectedBookIds
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .activeLibraryBackendDidChange)) { _ in
            if !selectedTab.isAvailable(for: backendCoordinator.activeCapabilities) {
                selectedTab = .viewer
                if !libraryOnly { savedSelectedTab = .viewer }
            }
        }
        .onChange(of: bManager.readerOpenRequestToken) { _, _ in
            // A book chosen in the open sidebar keeps the sidebar; a book
            // opened from another screen starts on the full page.
            if !readerIsActive {
                tocColumnVisibility = .detailOnly
                readerHost = bManager.readerHost == .search ? .search : .viewer
                screenBelowOpening = iOSTab(appMode: bManager.readerOpenedOver)
                readerZoom.source = readerHost == .search ? bManager.readerSourceRow : pendingZoomSource
            }
            pendingZoomSource = nil
            selectedTab = .viewer
            isReadingBook = true
        }
        .task(id: sidebarPresented) {
            if sidebarPresented { await loadRecentAnnotations() }
        }
        .onChange(of: bManager.activeTabId) { _, newTabId in
            if newTabId == nil {
                closeReader()
            }
        }
        .onChange(of: selectedTab) { _, newValue in
            let canonical = newValue.canonical
            if !libraryOnly { savedSelectedTab = canonical }
            if selectedTab != canonical {
                selectedTab = canonical
            }
            if canonical != .viewer {
                isReadingBook = false
            }
            MaayanotNativeViewerModePublication.perform(host: routingSession?.viewerParentHost,
                manager: bManager, mode: canonical.appMode) {
                bManager.switchToMode(canonical.appMode)
            }
        }
        .onChange(of: bManager.currentMode) { _, newMode in
            let matchingTab = iOSTab(appMode: newMode)
            if libraryOnly && matchingTab != .viewer && matchingTab != .search {
                bManager.switchToMode(.viewer)
                selectedTab = .viewer
                return
            }
            if selectedTab != matchingTab {
                selectedTab = matchingTab
            }
        }
        .onChange(of: bManager.searchViewModel.selectedBookIds) { _, newIds in
            if bManager.unifiedSearchSession.selectedBookIds != newIds {
                bManager.unifiedSearchSession.selectedBookIds = newIds
            }
        }
        .onChange(of: bManager.unifiedSearchSession.selectedBookIds) { _, newIds in
            if bManager.searchViewModel.selectedBookIds != newIds {
                bManager.searchViewModel.setSelectedBooks(newIds)
            }
        }
    }

    // MARK: - Tab Contents

    /// A narrow window has the iPhone's bar and its search field below the title (owner's choice, 2026-12-27).
    private var hasPhoneBar: Bool { horizontalSizeClass == .compact }

    // Both have their types written out: inside the page's long expression the compiler has to guess them.
    private var libraryBarBackground: Visibility { hasPhoneBar ? .automatic : .hidden }

    /// The narrow bar has no button for the shelves, so the list's "…" menu offers them.
    private var showShelvesFromMenu: (@MainActor @Sendable () -> Void)? {
        guard hasPhoneBar, libraryShowsList else { return nil }
        return { libraryShowsList = false }
    }

    @ViewBuilder
    private var viewerTabContent: some View {
        if hasPhoneBar {
            libraryBrowserContent
                .searchable(
                    text: Bindable(bManager.libraryViewModel).searchQuery,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: String(localized: .Library.searchLibrary)
                )
        } else {
            libraryBrowserContent
        }
    }

    /// Shelves are the resting state. The original catalogue list still owns
    /// search results, multi-selection and every catalogue action.
    private var libraryBrowserContent: some View {
        let showsList = libraryShowsList || bManager.libraryViewModel.isSelectionMode
            || !bManager.libraryViewModel.searchQuery.isEmpty
        return NavigationStack {
            Group {
                if showsList {
                    iOSLibraryView()
                        .environment(\.libraryShowsShelves, showShelvesFromMenu)
                } else {
                    MaayanotLibraryHomeView(zoom: readerZoom, zoomSource: $pendingZoomSource)
                }
            }
            .navigationTitle(iOSTab.viewer.title)
            .toolbar {
                if !hasPhoneBar {
                    ToolbarItem(placement: .principal) {
                        LibrarySearchToolbarField(search: librarySearch, width: librarySearchWidth)
                    }
                }
                if !hasPhoneBar, !bManager.libraryViewModel.searchQuery.isEmpty {
                    // A filter set from outside this screen, such as a shortcut.
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { bManager.libraryViewModel.searchQuery = "" } label: {
                            Label(localized("Clear Filter", "ביטול הסינון"), systemImage: "xmark.circle")
                        }
                    }
                }
                if libraryShowsList, !hasPhoneBar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { libraryShowsList = false } label: {
                            Label(localized("Show Shelves", "תצוגת מדפים"), systemImage: "books.vertical")
                        }
                        .accessibilityIdentifier("library-layout-toggle")
                    }
                }
                if !showsList {
                    // The list brings its own toolbar commands.
                    ToolbarItem(placement: .topBarTrailing) {
                        LibraryShelvesOptionsMenu(viewModel: bManager.libraryViewModel) { libraryShowsList = true }
                    }
                }
                if let activeTab = bManager.activeTab {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { resumeReader() } label: {
                            Label(activeTab.book.shownTitle, systemImage: "book.pages")
                                .lineLimit(1)
                        }
                        .accessibilityIdentifier("library-resume-reader")
                    }
                }
            }
            .toolbarGeneral(showSettings: $showSettings, offersSettings: !libraryOnly)
            .background(Color.appBackground.ignoresSafeArea())
            .modifier(NarrowPageColouredBar(isNarrow: hasPhoneBar))
        }
        .toolbarBackground(libraryBarBackground, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .background(Color.appBackground.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library-column")
        .modifier(MaayanotNativeRoutingSurface(kind: .library))
    }

    private var fullScreenReaderContent: some View {
        NavigationSplitView(
            columnVisibility: $tocColumnVisibility,
            preferredCompactColumn: $preferredLibraryCompactColumn
        ) {
            // Two equal native pages: the original catalogue and the open
            // book's table of contents. Both stay mounted while paging.
            ReaderSidebarPager(coordinator: sidebar) { isActive in
                iOSLibraryView()
                    .environment(\.readerSidebarCatalogToolbarHidden, !isActive)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("reader-library-column")
            } contents: { _ in
                activeReaderTableOfContents
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("toc-column")
                    .modifier(MaayanotNativeRoutingSurface(kind: .tableOfContents))
            }
            .environment(\.readerSidebarUsesSharedSearch, true)
            .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 380)
        } detail: {
            iOSReaderTabView(
                columnVisibility: $tocColumnVisibility,
                preferredCompactColumn: $preferredLibraryCompactColumn
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { readerColumnWidth = $0 }
            .environment(\.readerBottomBarInset, readerBottomBarInset)
            .environment(\.readerHasRoomForStudyButtons, readerColumnWidth >= 600)
            .background(readerDetailBackground.ignoresSafeArea())
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .bottomBar)
            .toolbarBackground(.hidden, for: .tabBar)
            .accessibilityElement(children: .contain)
            // VoiceOver's two-finger scrub: there is no stack around the book to answer it.
            .accessibilityAction(.escape, leaveReader)
            .accessibilityIdentifier("reader-detail-column")
            .modifier(MaayanotNativeRoutingSurface(kind: .reader))
            .modifier(Exact9401ViewerToolbar(manager: bManager))
            .environment(\.maayanotReturnToLibrary) { leaveReader() }
            .environment(\.maayanotReaderReturnsToSearch, readerHost == .search)
        }
        .navigationSplitViewStyle(.balanced)
        // The split owns the whole window, so both columns reach behind the
        // status bar as in the original.
        .ignoresSafeArea()
        .background(readerDetailBackground.ignoresSafeArea())
        .environment(\.chavrusaReaderSidebar, sidebar)
        .environment(\.chavrusaReaderNavigationChromeVisible, sidebar.navigationChrome.isVisible)
        .onChange(of: bManager.showingTabsList, initial: true) { _, showing in
            if showing, workspace?.attached == true { sidebar.overview.request() }
        }
        .overlay { studyOverviewPresentation }
    }

    @ViewBuilder
    private var studyOverviewPresentation: some View {
        if let workspace, let id = sidebar.overview.requestID {
            ReaderOverviewPresentation(
                isPresented: Binding(
                    get: { sidebar.overview.requestID == id && sidebar.overview.isRequested },
                    set: { if !$0 { sidebar.overview.requestClose(id) } }
                ),
                lifecycle: .init(
                    id: id,
                    willPresent: { sidebar.overview.canPresent(id) },
                    didPresent: { sidebar.overview.didMount(id) },
                    didDismiss: { finishStudyOverview(id, workspace: workspace, dismantled: false) },
                    didDismantle: { finishStudyOverview(id, workspace: workspace, dismantled: true) }
                )
            ) {
                StudyGroupsOverview(
                    workspace: workspace, manager: bManager,
                    onOpenLibrary: {
                        selectedTab = .viewer
                        bManager.switchToMode(.viewer)
                        isReadingBook = false
                    },
                    onClose: { sidebar.overview.requestClose(id) }
                )
                .environment(\.maayanotNativeRoutingSession, routingSession)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        }
    }

    private func finishStudyOverview(_ id: UUID, workspace: StudyWorkspaceNavigationAdapter, dismantled: Bool) {
        let finished = dismantled
            ? sidebar.overview.didDismantle(id)
            : sidebar.overview.didDismiss(id)
        guard finished else { return }
        bManager.showingTabsList = false
        workspace.synchronize(bManager)
    }

    @ViewBuilder
    private var activeReaderTableOfContents: some View {
        if let tab = activeReaderTab {
            iOSTOCView(
                tocViewModel: tab.viewModel.tocViewModel,
                selectedId: selectedTOCNode(for: tab.viewModel)?.id,
                bookTitle: tab.book.shownTitle,
                onClose: closeTableOfContents,
                onRetry: { tab.viewModel.loadTOC(book: tab.book) },
                embedsNavigationStack: false,
                onSelect: { id in
                    tab.viewModel.didSelectTOCNode(id: id)
                    if horizontalSizeClass == .compact { closeTableOfContents() }
                }
            )
            .onAppear {
                if tab.viewModel.tocViewModel.tocNodes.isEmpty && !tab.viewModel.tocViewModel.isLoading {
                    tab.viewModel.loadTOC(book: tab.book)
                }
            }
        } else {
            ContentUnavailableView(
                String(localized: "No Table of Contents"),
                systemImage: "list.bullet.rectangle",
                description: Text("Select a book to read")
            )
            .background(Color.appBackground.ignoresSafeArea())
        }
    }

    private var activeReaderTab: iOSNavigationManager.ReaderTab? {
        bManager.openTabs.first(where: { $0.id == bManager.activeTabId })
            ?? bManager.openTabs.first
    }

    private func selectedTOCNode(for viewModel: ReaderViewModel) -> TOCNode? {
        if let locator = viewModel.backendSection?.locator {
            if let node = viewModel.tocViewModel.findMatchingNode(for: locator) {
                return node
            }
            if let node = viewModel.tocViewModel.findNode(for: locator) {
                return node
            }
        }
        return viewModel.tocViewModel.findNode(forContentId: viewModel.currentContentId)
    }

    private func closeTableOfContents() {
        preferredLibraryCompactColumn = .detail
        withAnimation(.snappy(duration: 0.30, extraBounce: 0)) {
            tocColumnVisibility = .detailOnly
        }
    }

    @ViewBuilder
    private var searchTabContent: some View {
        NavigationStack {
            SearchModeView()
                .modifier(MaayanotNativeRoutingSurface(kind: .search))
                .navigationTitle(iOSTab.search.title)
                .toolbarGeneral(showSettings: $showSettings, offersSettings: !libraryOnly)
                .background(Color.appBackground.ignoresSafeArea())
                .environment(\.searchResultZoom, readerZoom)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .background(Color.appBackground.ignoresSafeArea())
        .environment(\.globalSearchBookChooser) {
            bManager.unifiedSearchSession.showsBookFilterSheet = true
        }
    }

    @ViewBuilder
    private var authorTabContent: some View {
        NavigationStack {
            AuthorModeView(onOpenBook: { book in
                bManager.openBook(book)
            })
            .navigationTitle(iOSTab.author.title)
            .toolbarGeneral(showSettings: $showSettings)
            .background(Color.appBackground.ignoresSafeArea())
        }
        .searchable(
            text: Bindable(bManager.authorViewModel).searchText,
            placement: .toolbar,
            prompt: String(localized: "Search Narrators")
        )
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .background(Color.appBackground.ignoresSafeArea())
    }

    @ViewBuilder
    private var annotationsTabContent: some View {
        NavigationStack {
            AnnotationListView()
                .modifier(MaayanotNativeRoutingSurface(kind: .annotations))
                .navigationTitle(iOSTab.annotations.title)
                .toolbarGeneral(showSettings: $showSettings)
                .background(Color.appBackground.ignoresSafeArea())
        }
        .searchable(
            text: Bindable(bManager.annotationViewModel).searchText,
            placement: .toolbar,
            prompt: String(localized: .Annotation.searchAnnotations)
        )
        .searchScopes(Bindable(bManager.annotationViewModel).searchScope) {
            ForEach(AnnotationSearchScope.allCases) { scope in
                Text(scope.title).tag(scope)
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .background(Color.appBackground.ignoresSafeArea())
    }

    @ViewBuilder
    private var historyTabContent: some View {
        NavigationStack {
            iOSHistoryView()
                .modifier(MaayanotNativeRoutingSurface(kind: .history))
                .navigationTitle(iOSTab.history.title)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: { showingAddFavorites = true }) {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel(String(localized: "Add Favorite"))
                        .help(String(localized: "Add Favorite"))
                    }
                }
                .toolbarGeneral(showSettings: $showSettings)
                .background(Color.appBackground.ignoresSafeArea())
        }
        .searchable(
            text: Binding(
                get: { historyViewModel.searchText },
                set: { historyViewModel.searchText = $0 }
            ),
            placement: .toolbar,
            prompt: String(localized: "Search History & Favorites")
        )
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .background(Color.appBackground.ignoresSafeArea())
    }
}
