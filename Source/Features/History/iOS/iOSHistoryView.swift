//
//  iOSHistoryView.swift
//  Maktabah-iOS
//

import SwiftUI

struct iOSHistoryView: View {
    var viewModel = HistoryViewModel.shared
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    var donationManager = DonationManager.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let filteredFavorites = viewModel.filteredFavorites
        let filteredHistory = viewModel.filteredHistory

        ScrollViewReader { nativeRecordScroll in
        ThemeList {
            if !filteredHistory.isEmpty {
                HistorySection(books: filteredHistory, viewModel: viewModel)
                    .id(MaktabahNativeHistoryRecords.originalGridID)
            }

            if donationManager.shouldShowDonation {
                donationCard(topPad: 26, btmPad: 4)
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
            } else if filteredHistory.isEmpty {
                HistoryEmptyState(searchText: viewModel.searchText)
            }

            #if DEBUG
            donationCard(topPad: 12, btmPad: 24)
            #else
            if filteredHistory.count > 10,
               filteredFavorites.count > 5,
               !donationManager.shouldShowDonation
            {
                donationCard(topPad: 12, btmPad: 24)
            }
            #endif
        }
        // As in the library and the notes, which stand under the same title and search field.
        .scrollEdgeEffectStyle(MaktabahApp.isIpad ? .automatic : .hard, for: .top)
        .refreshable {
            CloudKitSyncManager.shared.fetchChanges()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        .withActiveIntegrationStates()
        .navigationTitle(Text(.Library.historyAndFavorites))
        .toolbar {
            // The system's large title neither wraps nor shrinks: at the largest text sizes it was cut.
            if !MaktabahApp.isIpad, typeSize.isAccessibilitySize {
                ToolbarItem(placement: .largeTitle) {
                    Text(.Library.historyAndFavorites)
                        .font(.largeTitle.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .modifier(MaktabahNativeHistoryRecordContainer(model: viewModel, proxy: nativeRecordScroll))
        }
    }

    private func donationCard(
        topPad: CGFloat,
        btmPad: CGFloat
    ) -> some View {
        Section {
            DonationHistoryButton {
                donationManager.showDonationSheet = true
            }
        }
        .listRowInsets(.init(
            top: topPad, leading: 16, bottom: btmPad, trailing: 16
        ))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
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
