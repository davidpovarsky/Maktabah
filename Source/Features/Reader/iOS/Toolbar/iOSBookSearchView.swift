//
//  iOSBookSearchView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 28/05/26.
//

import SwiftUI

struct iOSBookSearchView: View {
    let book: BooksData
    let onSelect: (SearchResultItem, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(iOSNavigationManager.self) private var navigationManager

    @Bindable var viewModel: SearchViewModel
    var ftsManager = FtsMigrationManager.shared
    @State private var showFtsMigrationOverlay = false
    @State private var showingSaveResults = false

    private var usesNativeFTS: Bool {
        BackendCoordinator.shared.usesNativeMaayanotDataPath
    }

    private func submit() {
        // Return during a search starts the new one instead of pausing the old.
        if viewModel.isSearching { viewModel.stopSearch() }
        Task { await viewModel.startSearch() }
    }

    private func repeatSearch() {
        guard !viewModel.activeQuery.isEmpty,
              !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        submit()
    }

    /// The same words and mode, in every book, in the regular Search tab.
    private func searchEverywhere() {
        let query = viewModel.query
        viewModel.stopSearch()
        dismiss()
        navigationManager.unifiedSearchSession.adopt(
            query: query, mode: viewModel.searchMode, distance: viewModel.nearDistance)
        navigationManager.switchToMode(.search)
    }

    var body: some View {
        NavigationStack {
            SearchResultsListView(
                results: viewModel.results,
                showsBookTitle: false,
                isLoadingMore: viewModel.isLoadingMoreBackendResults,
                hasMore: viewModel.hasMoreBackendResults,
                onLoadMore: {
                    viewModel.loadNextBackendPage()
                },
                query: viewModel.activeQuery,
                mode: viewModel.activeSearchMode,
                nearDistance: viewModel.activeNearDistance
            ) { item in
                onSelect(item, viewModel.activeQuery)
            } onDelete: { item in
                viewModel.removeResults(withIds: [item.id])
            }
            .overlay { outcome }
            .navigationTitle(book.shownTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SearchToolbar(
                    viewModel: viewModel,
                    onLeadingAction: { dismiss() },
                    conditionalLeadingButton: false,
                    onSaveResults: { showingSaveResults = true },
                    onSearchEverywhere: searchEverywhere
                )
            }
            .onAppear {
                viewModel.setSelectedBooks([book.id])
                if usesNativeFTS {
                    ftsManager.checkNeedsMigration()
                } else {
                    showFtsMigrationOverlay = false
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    BookSearchField(text: $viewModel.query,
                                    prompt: viewModel.searchMode.bookSearchName.text,
                                    onSubmit: submit)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                    ftsMigrationBanner()
                }
                .background(Color.appBackground)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    SearchProgressView(
                        viewModel: viewModel,
                        showIntegrationState: false
                    )
                    // These are the original book-search controls. Their
                    // lifetime belongs to this presented search view, not the
                    // search field's focus: tapping Near can resign that field
                    // before its distance editor becomes first responder.
                    // An inset also reserves space in the original result list.
                    SearchHistoryOverlay(
                        viewModel: viewModel,
                        showsGlobalHistory: viewModel.results.isEmpty && !viewModel.isSearching,
                        isVisible: .constant(true)
                    )
                }
            }
            // The mode is part of the search: a new one applies to what is on screen.
            .onChange(of: viewModel.searchMode) { _, _ in repeatSearch() }
            .onChange(of: viewModel.nearDistance) { _, _ in
                if viewModel.searchMode == .near { repeatSearch() }
            }
        }
        .overlay {
            if showFtsMigrationOverlay {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .zIndex(10)
                FtsMigrationProgressView(
                    onCancel: {
                        showFtsMigrationOverlay = false
                    },
                    onUpdate: {
                        try await FtsMigrationManager.shared.migrateArchive(archiveId: book.archive)
                        await MainActor.run { showFtsMigrationOverlay = false }
                    }
                )
                .zIndex(11)
                .transition(.opacity.combined(with: .scale))
            }
        }
        .animation(.easeInOut, value: showFtsMigrationOverlay)
        .sheet(isPresented: $showingSaveResults) {
            iOSResultWriterView(
                results: viewModel.results,
                query: viewModel.activeQuery,
                searchMode: viewModel.activeSearchMode,
                searchViewModel: viewModel
            )
        }
    }

    /// An empty list says why it is empty.
    @ViewBuilder
    private var outcome: some View {
        if viewModel.results.isEmpty, !viewModel.isSearching, !viewModel.activeQuery.isEmpty {
            let text = StudyWorkspaceText(locale: locale)
            if case .error(let message) = viewModel.state {
                ContentUnavailableView(text("Search Failed", "החיפוש נכשל"),
                                       systemImage: "exclamationmark.triangle", description: Text(message))
            } else {
                ContentUnavailableView(text("No Results", "לא נמצאו תוצאות"),
                                       systemImage: "magnifyingglass", description: Text(viewModel.activeQuery))
            }
        }
    }

    @ViewBuilder
    private func ftsMigrationBanner() -> some View {
        if usesNativeFTS, ftsManager.needsMigration {
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "sparkles")
                        .foregroundColor(.yellow)
                    Text(ftsManager.isOptimizationOnly ? .ftsOptimizationAvailableBook : .ftsMigrationAvailableBook)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    Spacer()
                }

                if ftsManager.isMigrating {
                    ProgressView(value: ftsManager.progress)
                        .progressViewStyle(.linear)
                    Text(.ftsMigrationStatusBook(
                        ftsManager.completedBooksCount,
                        max(1, ftsManager.totalBooksToMigrate),
                        Int(ftsManager.progress * 100)
                    ))
                    .font(.caption)
                    .foregroundColor(.secondary)
                } else {
                    Button {
                        showFtsMigrationOverlay = true
                    } label: {
                        Label {
                            Text(ftsManager.isOptimizationOnly ? .ftsOptimizationBtn : .ftsMigrationUpdateBtn)
                        } icon: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                }
            }
            .padding()
            .background(Color(uiColor: .secondarySystemBackground))
            .cornerRadius(10)
            .padding(.horizontal)
            .padding(.top, 8)
            .shadow(radius: 2)
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(.easeInOut, value: ftsManager.isMigrating)
            .animation(.easeInOut, value: ftsManager.needsMigration)
        }
    }
}

#Preview {
    let mockBook = BooksData(
        id: 1,
        book: "Sahih al-Bukhari",
        archive: 0,
        muallif: 1
    )
    let mockViewModel = SearchViewModel()
    return iOSBookSearchView(
        book: mockBook,
        onSelect: { _, _ in },
        viewModel: mockViewModel
    )
}
