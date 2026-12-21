//
//  iPadLayout.swift
//  Maktabah-iOS
//
//

import SwiftUI
import UIKit

struct iPadLayout: View {
    @Bindable var bManager: iOSNavigationManager
    @Binding var selectedTab: iOSTab
    @Binding var columnVisibility: NavigationSplitViewVisibility
    @Binding var showSettings: Bool
    @Bindable var sidebar: ReaderSidebarPageCoordinator

    @State private var showingAddFavorites = false
    @State private var showingProfilesSheet = false
    @State private var preferredLibraryCompactColumn: NavigationSplitViewColumn = .detail
    @State private var tocColumnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State private var isReadingBook = false
    @State private var sidebarPresented = false
    @State private var windowWidth: CGFloat = 0
    @State private var librarySearch = ReaderSidebarPageCoordinator()
    @State private var tabCustomization = TabViewCustomization()
    @StateObject private var rootTabBar = MaayanotRootTabBarVisibility()
    @AppStorage("lastSelectedTab") private var savedSelectedTab: iOSTab = .viewer
    @StateObject private var historyViewModel = HistoryViewModel.shared
    @StateObject private var backendCoordinator = BackendCoordinator.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.exact9401Workspace) private var workspace
    @Environment(\.maktabahNativeRoutingSession) private var routingSession
    @Environment(\.locale) private var locale

    private var localized: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    private var readerIsActive: Bool {
        selectedTab == .viewer && isReadingBook && bManager.activeTab != nil
    }

    private var readerDetailBackground: Color {
        bManager.activeTab == nil ? Color.appBackground : TextViewState.shared.backgroundColor.color
    }

    private var windowBackground: Color {
        readerIsActive ? readerDetailBackground : Color.appBackground
    }

    private var librarySearchWidth: CGFloat {
        if horizontalSizeClass == .compact { return min(260, max(130, windowWidth - 190)) }
        return min(280, max(130, (windowWidth - 500) / 2))
    }

    var libraryOnly = false

    private var selectedRoute: Binding<MaayanotSidebarRoute> {
        Binding(
            get: { .primary(selectedTab.canonical) },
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
                isReadingBook = true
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
            selectedTab = .annotations
        case .annotationsHighlights:
            bManager.annotationViewModel.searchScope = .tag
            selectedTab = .annotations
        case .annotationsNotes:
            bManager.annotationViewModel.searchScope = .note
            selectedTab = .annotations
        case .historyRecent:
            selectedTab = .history
        case .historyFavorites:
            selectedTab = .history
        case .settings:
            showSettings = true
        }
    }

    var body: some View {
        TabView(selection: selectedRoute) {
            Tab(iOSTab.viewer.title, systemImage: iOSTab.viewer.icon, value: MaayanotSidebarRoute.primary(.viewer)) {
                viewerTabContent
                    .modifier(MaktabahNativeViewerParentSurface(manager: bManager, selectedTab: selectedTab))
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
                TabSection(iOSTab.viewer.title) {
                    Tab(localized("All Books", "כל הספרים"), systemImage: "books.vertical", value: MaayanotSidebarRoute.libraryAll) {
                        viewerTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                    }
                    .defaultVisibility(.hidden, for: .tabBar)
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                    .tabPlacement(.sidebarOnly)

                    Tab(localized("Downloaded", "ספרים במכשיר"), systemImage: "arrow.down.circle", value: MaayanotSidebarRoute.libraryDownloaded) {
                        viewerTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                    }
                    .defaultVisibility(.hidden, for: .tabBar)
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                    .tabPlacement(.sidebarOnly)

                    if !bManager.openTabs.isEmpty {
                        Tab(localized("Open Tabs", "לשוניות פתוחות"), systemImage: "square.on.square", value: MaayanotSidebarRoute.libraryOpenTabs) {
                            viewerTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .badge(bManager.openTabs.count)
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)
                    }

                    if workspace != nil {
                        Tab(localized("Study Profiles", "פרופילי לימוד"), systemImage: "person.crop.circle", value: MaayanotSidebarRoute.libraryProfiles) {
                            viewerTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)
                    }
                }
                .defaultVisibility(.hidden, for: .tabBar)
                .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                .tabPlacement(.sidebarOnly)

                if iOSTab.search.isAvailable(for: backendCoordinator.activeCapabilities) {
                    TabSection(iOSTab.search.title) {
                        Tab(localized("Search Library", "חיפוש בכל הספרים"), systemImage: "magnifyingglass", value: MaayanotSidebarRoute.searchAll) {
                            searchTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)

                        Tab(localized("Filter by Books", "סינון לפי ספרים"), systemImage: "book", value: MaayanotSidebarRoute.searchBookFilter) {
                            searchTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .badge(bManager.unifiedSearchSession.selectedBookIds.count)
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)
                    }
                    .defaultVisibility(.hidden, for: .tabBar)
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                    .tabPlacement(.sidebarOnly)
                }

                if !libraryOnly {
                    TabSection(iOSTab.annotations.title) {
                        Tab(localized("All Annotations", "כל ההערות"), systemImage: "quote.closing", value: MaayanotSidebarRoute.annotationsAll) {
                            annotationsTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)

                        Tab(localized("Highlights", "סימונים"), systemImage: "highlighter", value: MaayanotSidebarRoute.annotationsHighlights) {
                            annotationsTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)

                        Tab(localized("Notes", "הערות אישיות"), systemImage: "note.text", value: MaayanotSidebarRoute.annotationsNotes) {
                            annotationsTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)
                    }
                    .defaultVisibility(.hidden, for: .tabBar)
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                    .tabPlacement(.sidebarOnly)

                    TabSection(iOSTab.history.title) {
                        Tab(localized("Reading History", "היסטוריית קריאה"), systemImage: "clock", value: MaayanotSidebarRoute.historyRecent) {
                            historyTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)

                        Tab(localized("Favorites", "מועדפים"), systemImage: "star", value: MaayanotSidebarRoute.historyFavorites) {
                            historyTabContent.background { MaayanotRootTabBarHider(visibility: rootTabBar) }
                        }
                        .defaultVisibility(.hidden, for: .tabBar)
                        .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                        .tabPlacement(.sidebarOnly)
                    }
                    .defaultVisibility(.hidden, for: .tabBar)
                    .customizationBehavior(.disabled, for: .tabBar, .sidebar)
                    .tabPlacement(.sidebarOnly)
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
        .tabViewCustomization($tabCustomization)
        .tabViewSidebarFooter {
            MaayanotSidebarFooter(showSettings: $showSettings, sidebarPresented: $sidebarPresented)
        }
        .overlay(alignment: .topLeading) {
            MaayanotRootTabSidebarGate(visibility: rootTabBar)
        }
        .overlay {
            if selectedTab == .viewer, !readerIsActive {
                ReaderLibrarySearchMorph(manager: bManager, sidebar: librarySearch, sharesCatalogueQuery: false)
            }
        }
        .environment(\.maayanotRootTabBarVisibility, rootTabBar)
        .themeTint()
        .background(windowBackground.ignoresSafeArea())
        .sheet(isPresented: $showingAddFavorites) {
            iOSAddFavoriteSheet(viewModel: historyViewModel)
        }
        .sheet(isPresented: $showingProfilesSheet) {
            if let workspace {
                StudyProfileManagementView(workspace: workspace, manager: bManager)
                    .environment(\.maktabahNativeRoutingSession, routingSession)
            }
        }
        .onAppear {
            guard !libraryOnly else { return }
            if savedSelectedTab == .textSearch || savedSelectedTab == .zayitSearch {
                selectedTab = .search
                savedSelectedTab = .search
            } else {
                selectedTab = savedSelectedTab.canonical
            }
            if !selectedTab.isAvailable(for: backendCoordinator.activeCapabilities) {
                selectedTab = .viewer
                savedSelectedTab = .viewer
            }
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
            selectedTab = .viewer
            tocColumnVisibility = .detailOnly
            isReadingBook = true
        }
        .onChange(of: bManager.activeTabId) { _, newTabId in
            if newTabId == nil {
                isReadingBook = false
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
            MaktabahNativeViewerModePublication.perform(host: routingSession?.viewerParentHost,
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

    @ViewBuilder
    private var viewerTabContent: some View {
        if readerIsActive {
            fullScreenReaderContent
                .maayanotHidesRootTabBar(true)
                .maayanotKeepsRootTabSidebarAway(true)
        } else {
            libraryBrowserContent
                .maayanotHidesRootTabBar(false)
                .maayanotKeepsRootTabSidebarAway(false)
        }
    }

    private var libraryBrowserContent: some View {
        NavigationStack {
            iOSLibraryView()
                .navigationTitle(iOSTab.viewer.title)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        LibrarySearchToolbarField(search: librarySearch, width: librarySearchWidth)
                    }
                    .readerSourceGlassBackground()
                    if !bManager.libraryViewModel.searchQuery.isEmpty {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Clear Search", systemImage: "xmark") { bManager.libraryViewModel.searchQuery = "" }
                                .labelStyle(.iconOnly)
                        }
                    }
                    if let activeTab = bManager.activeTab {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                tocColumnVisibility = .detailOnly
                                isReadingBook = true
                            } label: {
                                Label(activeTab.book.book, systemImage: "book.pages")
                                    .lineLimit(1)
                            }
                            .accessibilityIdentifier("library-resume-reader")
                        }
                    }
                }
                .toolbarGeneral(showSettings: $showSettings)
                .background(Color.appBackground.ignoresSafeArea())
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .background(Color.appBackground.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library-column")
        .modifier(MaktabahNativeRoutingSurface(kind: .library))
    }

    private var fullScreenReaderContent: some View {
        NavigationSplitView(
            columnVisibility: $tocColumnVisibility,
            preferredCompactColumn: $preferredLibraryCompactColumn
        ) {
            activeReaderTableOfContents
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("toc-column")
                .modifier(MaktabahNativeRoutingSurface(kind: .tableOfContents))
        } detail: {
            iOSReaderTabView(
                columnVisibility: $tocColumnVisibility,
                preferredCompactColumn: $preferredLibraryCompactColumn
            )
            .background(readerDetailBackground.ignoresSafeArea())
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .bottomBar)
            .toolbarBackground(.hidden, for: .tabBar)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("reader-detail-column")
            .modifier(MaktabahNativeRoutingSurface(kind: .reader))
            .modifier(Exact9401ViewerToolbar(manager: bManager))
            .environment(\.maayanotReturnToLibrary) {
                tocColumnVisibility = .detailOnly
                isReadingBook = false
            }
        }
        .navigationSplitViewStyle(.balanced)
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
                .environment(\.maktabahNativeRoutingSession, routingSession)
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
                bookTitle: tab.book.book,
                onClose: closeTableOfContents,
                onRetry: { tab.viewModel.loadTOC(book: tab.book) },
                embedsNavigationStack: true,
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
            NavigationStack {
                ContentUnavailableView(
                    String(localized: "No Table of Contents"),
                    systemImage: "list.bullet.rectangle",
                    description: Text("Select a book to read")
                )
                .navigationTitle(String(localized: "Table of Contents"))
                .navigationBarTitleDisplayMode(.inline)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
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
                .modifier(MaktabahNativeRoutingSurface(kind: .search))
                .navigationTitle(iOSTab.search.title)
                .toolbarGeneral(showSettings: $showSettings)
                .background(Color.appBackground.ignoresSafeArea())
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
                .modifier(MaktabahNativeRoutingSurface(kind: .annotations))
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
                .modifier(MaktabahNativeRoutingSurface(kind: .history))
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
