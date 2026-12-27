//
//  iOSHistoryView.swift
//  Maktabah-iOS
//

import SwiftUI

struct iOSHistoryView: View {
    var viewModel = HistoryViewModel.shared
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let filteredFavorites = viewModel.filteredFavorites
        let filteredHistory = viewModel.filteredHistory
        let bookmarks = LibraryStudyBookmarks.shared.matching(viewModel.searchText,
                                                              in: BackendCoordinator.shared.activeBackendID)

        ScrollViewReader { nativeRecordScroll in
        ThemeList {
            if !filteredHistory.isEmpty {
                HistorySection(books: filteredHistory, viewModel: viewModel)
                    .id(MaayanotNativeHistoryRecords.originalGridID)
            }

            if !filteredFavorites.isEmpty {
                FavoritesSection(
                    books: filteredFavorites,
                    viewModel: viewModel,
                    onOpen: { book in
                        let lastId = viewModel.entriesByBookId[book.id]?.lastContentId
                        navigationManager.openBook(book, options: OpenBookOptions(contentId: lastId))
                    }
                )
            } else if filteredHistory.isEmpty, bookmarks.isEmpty {
                HistoryEmptyState(searchText: viewModel.searchText)
            }

            if !bookmarks.isEmpty {
                CommentaryBookmarksSection(bookmarks: bookmarks) {
                    navigationManager.openTorahInspectorLocationInNewTab($0.locator)
                }
            }
        }
        .refreshable {
            CloudKitSyncManager.shared.fetchChanges()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        .withActiveIntegrationStates()
        .navigationTitle(Text(.Library.historyAndFavorites))
        .toolbar {
            // The system's large title neither wraps nor shrinks: at the largest text sizes it was cut. The bar offers
            // this one too little height, and it shrank to fit that (build 19). So it keeps its own height, at the
            // first accessibility size, and only the width of the screen makes it smaller.
            if !MaayanotApp.isIpad, typeSize.isAccessibilitySize {
                ToolbarItem(placement: .largeTitle) {
                    Text(.Library.historyAndFavorites)
                        .font(.largeTitle.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .fixedSize(horizontal: false, vertical: true)
                        .dynamicTypeSize(.accessibility1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .modifier(MaayanotNativeHistoryRecordContainer(model: viewModel, proxy: nativeRecordScroll))
        }
    }
}

// MARK: - iOSAddFavoriteSheet

struct iOSAddFavoriteSheet: View {
    @Environment(\.dismiss) private var dismiss
    var viewModel: HistoryViewModel
    @State private var searchText = ""
    @State private var searchViewModel = SearchViewModel()

    var body: some View {
        NavigationStack {
            SearchFilterUIKitView(
                viewModel: searchViewModel,
                displayedCategories: searchViewModel.displayedCategories,
                updateTrigger: searchViewModel.updateTrigger
            )
            .ignoresSafeArea(edges: [.vertical])
            .navigationTitle("Select Favorites")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search Books")
            .onChange(of: searchText) { _, newValue in
                searchViewModel.filterText = newValue
                searchViewModel.updateDisplayedCategories()
            }
            .onAppear {
                searchViewModel.setSelectedBooks(Set(viewModel.favoriteBooks.map(\.id)))
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        let newFavs = searchViewModel.selectedBookIds
                        let currentFavs = Set(viewModel.favoriteBooks.map(\.id))
                        // By book, not by number: online libraries have no row
                        // in the local database for a number to match.
                        for book in LibraryCatalogStore.shared.getBook(Array(newFavs.symmetricDifference(currentFavs))) {
                            viewModel.toggleFavorite(book)
                        }
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .themeTint()
    }
}
