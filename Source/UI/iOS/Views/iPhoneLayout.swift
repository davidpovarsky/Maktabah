//
//  iPhoneLayout.swift
//  Maktabah-iOS
//
//  Created by Ghoys Mawahib on 03/05/26.
//

import SwiftUI

// MARK: - iPhone Layout

struct iPhoneLayout: View {
    @Bindable var bManager: iOSNavigationManager
    @MaktabahNativeRecordedBinding var selectedTab: iOSTab
    @MaktabahNativeRecordedBinding var showSettings: Bool
    @State private var showingAddFavorites = false
    @AppStorage("lastSelectedTab") private var savedSelectedTab: iOSTab = .viewer
    @StateObject private var backendCoordinator = BackendCoordinator.shared
    @Environment(\.maktabahNativeRoutingSession) private var routingSession

    var libraryOnly = false

    /// A result's book lies over the search tab, while its own mode stays
    /// `.viewer`, which routes and menu commands rely on.
    private var readerIsOverSearch: Bool {
        bManager.readerHost == .search && bManager.selectedBookPresentationMode == .viewer && bManager.selectedBook != nil
    }

    private var shownTab: Binding<iOSTab> {
        Binding(
            get: { selectedTab == .viewer && readerIsOverSearch ? .search : selectedTab },
            set: { tab in
                if selectedTab == .viewer, readerIsOverSearch {
                    // Choosing a tab closes the book over the results.
                    bManager.readerHost = .viewer
                    bManager.selectedBook = nil
                }
                selectedTab = tab
            }
        )
    }

    /// Asked by every tab: when the first book opens together with a change of tab, SwiftUI
    /// ignores the reader's own request and goes on showing the bar of the tab it leaves.
    private var tabBarUnderReader: Visibility {
        readerTab != nil && readerTab == shownTab.wrappedValue ? .hidden : .automatic
    }

    var body: some View {
        TabView(selection: shownTab) {
            Tab(iOSTab.viewer.title, systemImage: iOSTab.viewer.icon, value: .viewer) {
                viewerTabContent
                    .modifier(MaktabahNativeViewerParentSurface(manager: bManager, selectedTab: selectedTab))
                    .toolbarVisibility(tabBarUnderReader, for: .tabBar)
            }

            if iOSTab.search.isAvailable(for: backendCoordinator.activeCapabilities) {
                Tab(iOSTab.search.title, systemImage: iOSTab.search.icon, value: .search) {
                    searchTabContent
                        .toolbarVisibility(tabBarUnderReader, for: .tabBar)
                }
            }

            if !libraryOnly {
                if iOSTab.author.isAvailable(for: backendCoordinator.activeCapabilities) {
                    Tab(iOSTab.author.title, systemImage: iOSTab.author.icon, value: .author) {
                        authorTabContent
                            .toolbarVisibility(tabBarUnderReader, for: .tabBar)
                    }
                }

                Tab(iOSTab.annotations.title, systemImage: iOSTab.annotations.icon, value: .annotations) {
                    annotationsTabContent
                        .toolbarVisibility(tabBarUnderReader, for: .tabBar)
                }

                Tab(iOSTab.history.title, systemImage: iOSTab.history.icon, value: .history) {
                    historyTabContent
                        .toolbarVisibility(tabBarUnderReader, for: .tabBar)
                }
            }
        }
        .themeTint()
        .onChange(of: bManager.selectedBook != nil && selectedTab == .viewer, initial: true) { _, isOnScreen in
            bManager.isReaderOnScreen = isOnScreen
        }
        .sheet(isPresented: $showingAddFavorites) {
            iOSAddFavoriteSheet(viewModel: HistoryViewModel.shared)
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
        }
        .onReceive(NotificationCenter.default.publisher(for: .activeLibraryBackendDidChange)) { _ in
            if !selectedTab.isAvailable(for: backendCoordinator.activeCapabilities) {
                selectedTab = .viewer
                if !libraryOnly { savedSelectedTab = .viewer }
            }
        }
        .onChange(of: selectedTab) { _, newValue in
            let canonical = newValue.canonical
            if !libraryOnly { savedSelectedTab = canonical }
            if selectedTab != canonical {
                selectedTab = canonical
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
    }

    // Each NavigationStack presents a book only when it owns that Reader.
    private func readerSelection(in tab: iOSTab) -> Binding<BooksData?> {
        Binding(
            get: { readerTab == tab ? bManager.selectedBook : nil },
            set: { book in
                guard readerTab == tab else { return }
                let returnsToResults = book == nil && readerIsOverSearch
                bManager.selectedBook = book
                if returnsToResults {
                    bManager.readerHost = .viewer
                    if selectedTab == .viewer { selectedTab = .search }
                }
            }
        )
    }

    private var readerTab: iOSTab? {
        readerIsOverSearch ? .search : bManager.selectedBookPresentationMode.map(iOSTab.init(appMode:))
    }

    // MARK: - Tab Contents

    private var viewerTabContent: some View {
        NavigationStack {
            iOSLibraryView()
                .modifier(MaktabahNativeRoutingSurface(kind: .library))
                .navigationTitle(iOSTab.viewer.title)
                .adaptiveReaderPush(
                    item: readerSelection(in: .viewer),
                    manager: bManager
                )
                .toolbarGeneral(showSettings: $showSettings)
        }
        .searchable(
            text: Bindable(bManager.libraryViewModel).searchQuery,
            // The bar follows the list, and with an automatic field that starts with the field hidden.
            // Always shown, as in the notes and history tabs.
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: String(localized: .Library.searchLibrary)
        )
    }

    private var searchTabContent: some View {
        NavigationStack {
            SearchModeView()
                .modifier(MaktabahNativeRoutingSurface(kind: .search))
                .navigationTitle(iOSTab.search.title)
                // No zoom on iPhone: when the book closes, UIKit asserts that the
                // zoom's source is in a window, and here the search screen that
                // holds it is not, even with the source outside the list.
                .adaptiveReaderPush(
                    item: readerSelection(in: .search),
                    manager: bManager
                )
                .toolbarGeneral(showSettings: $showSettings)
        }
    }

    private var authorTabContent: some View {
        NavigationStack {
            AuthorModeView()
                .navigationTitle(iOSTab.author.title)
                .adaptiveReaderPush(
                    item: readerSelection(in: .author),
                    manager: bManager
                )
                .toolbarGeneral(showSettings: $showSettings)
        }
        .searchable(
            text: Bindable(bManager.authorViewModel).searchText,
            placement: .toolbar,
            prompt: String(localized: "Search Narrators")
        )
    }

    private var annotationsTabContent: some View {
        NavigationStack {
            AnnotationListView()
                .modifier(MaktabahNativeRoutingSurface(kind: .annotations))
                .navigationTitle(iOSTab.annotations.title)
                .adaptiveReaderPush(
                    item: readerSelection(in: .annotations),
                    manager: bManager
                )
                .toolbarGeneral(showSettings: $showSettings)
        }
    }

    private var historyTabContent: some View {
        NavigationStack {
            iOSHistoryView()
                .modifier(MaktabahNativeRoutingSurface(kind: .history))
                .navigationTitle(iOSTab.history.title)
                .adaptiveReaderPush(
                    item: readerSelection(in: .history),
                    manager: bManager
                )
                .toolbar {
                    HomeToolbarItems(
                        showSettings: $showSettings,
                        showingAddFavorites: $showingAddFavorites
                    )
                }
        }
        .searchable(
            text: Binding(
                get: { HistoryViewModel.shared.searchText },
                set: { HistoryViewModel.shared.searchText = $0 }
            ),
            // Launched on this tab, the system folded its automatic field to no height, as in AnnotationListView.
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: String(localized: "Search History & Favorites")
        )
    }
}

// MARK: - Shared Home Toolbar Items

struct HomeToolbarItems: ToolbarContent {
    @Binding var showSettings: Bool
    @Binding var showingAddFavorites: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            MaayanotHanlinToolbarButton()
        }
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gear")
            }
            .accessibilityLabel(MaayanotName.settings.text)
            .help(MaayanotName.settings.text)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: { showingAddFavorites = true }) {
                Image(systemName: "plus")
            }
            .accessibilityLabel(String(localized: "Add Favorite"))
            .help(String(localized: "Add Favorite"))
        }
    }
}
