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
    @MaayanotNativeRecordedBinding var selectedTab: iOSTab
    @MaayanotNativeRecordedBinding var showSettings: Bool
    @State private var showingAddFavorites = false
    @AppStorage("lastSelectedTab") private var savedSelectedTab: iOSTab = .viewer
    @StateObject private var backendCoordinator = BackendCoordinator.shared
    @Environment(\.maayanotNativeRoutingSession) private var routingSession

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
    /// Also before the saved book is back, or the bar is drawn first and then leaves.
    private var tabBarUnderReader: Visibility {
        bManager.isReaderRestorePending || readerTab != nil && readerTab == shownTab.wrappedValue ? .hidden : .automatic
    }

    var body: some View {
        TabView(selection: shownTab) {
            Tab(iOSTab.viewer.title, systemImage: iOSTab.viewer.icon, value: .viewer) {
                viewerTabContent
                    .modifier(MaayanotNativeViewerParentSurface(manager: bManager, selectedTab: selectedTab))
                    .overlay {
                        FirstFrameTabBarHider(hides: tabBarUnderReader == .hidden)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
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
            // iOSMainView has chosen the tab, with the restored book in mind. Choosing the last tab
            // again here switched tabs in sight.
            savedSelectedTab = selectedTab.canonical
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
                .modifier(MaayanotNativeRoutingSurface(kind: .library))
                .navigationTitle(iOSTab.viewer.title)
                // Opens large by itself. Only at the largest text, after a book that was open at launch, the system
                // brings it back small until the next visit; asking for the large one, then or later, did not help.
                .pageColouredBar()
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
                .modifier(MaayanotNativeRoutingSurface(kind: .search))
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
                .modifier(MaayanotNativeRoutingSurface(kind: .annotations))
                .navigationTitle(iOSTab.annotations.title)
                .opensWithLargeTitle()
                .pageColouredBar()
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
                .modifier(MaayanotNativeRoutingSurface(kind: .history))
                .navigationTitle(iOSTab.history.title)
                .opensWithLargeTitle()
                .pageColouredBar()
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

extension View {
    /// The bar with the title and the search field has the page's own colour, as in the contents: no band beside
    /// the page, and no rows behind it. The system's edge effects give one or the other.
    /// Not forced visible: the large title lies in the list, under the bar's background, and vanished (app 16).
    func pageColouredBar() -> some View {
        toolbarBackground(Color.appBackground, for: .navigationBar)
    }

    /// With a search field that is always shown, the system opens the bar of a tab small on its first visit, and
    /// large on the next ones. `.navigationBarTitleDisplayMode(.large)` changes nothing there (tried).
    func opensWithLargeTitle() -> some View {
        markerInFrontOfList { LargeTitleOpening() }
    }
}

/// The iPhone's bar in a narrow iPad window; a wide one keeps its own.
struct NarrowPageColouredBar: ViewModifier {
    let isNarrow: Bool

    func body(content: Content) -> some View {
        if isNarrow { content.pageColouredBar() } else { content }
    }
}

private struct LargeTitleOpening: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        private var hasOpened = false

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            // Once: a list scrolled by the reader keeps its small title when he comes back from a book.
            guard !hasOpened else { return }
            hasOpened = true
            navigationController?.navigationBar.sizeToFit()
        }
    }

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}
}

// MARK: - First frame

/// SwiftUI hides the tab bar only after the TabView's first frame has been drawn. At a launch that brings a book
/// back, that frame stays for as long as the reader takes to load. So the bar is hidden as soon as the tab enters
/// the window; from then on `toolbarVisibility` alone decides.
struct FirstFrameTabBarHider: UIViewRepresentable {
    let hides: Bool

    final class Marker: UIView {
        var hides = false
        private var isDone = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !isDone else { return }
            isDone = true
            var responder: UIResponder? = self
            while let next = responder, !(next is UIViewController) { responder = next.next }
            guard hides, let tabs = (responder as? UIViewController)?.tabBarController else { return }
            tabs.setTabBarHidden(true, animated: false)
            DispatchQueue.main.async { [weak self, weak tabs] in
                // No book came back after all. SwiftUI may never have seen the bar hidden, and would leave it so.
                if let self, !self.hides { tabs?.setTabBarHidden(false, animated: false) }
            }
        }
    }

    func makeUIView(context: Context) -> Marker {
        let marker = Marker()
        marker.hides = hides
        return marker
    }

    func updateUIView(_ marker: Marker, context: Context) { marker.hides = hides }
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
