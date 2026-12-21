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

    @Bindable var viewModel: SearchViewModel
    var ftsManager = FtsMigrationManager.shared
    @State private var showFtsMigrationOverlay = false
    @State private var showingSaveResults = false

    private var usesNativeFTS: Bool {
        BackendCoordinator.shared.usesNativeMaktabahDataPath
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
            .navigationTitle(book.book)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SearchToolbar(
                    viewModel: viewModel,
                    onLeadingAction: { dismiss() },
                    conditionalLeadingButton: false,
                    onSaveResults: { showingSaveResults = true }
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
            .safeAreaInset(edge: .top) {
                ftsMigrationBanner()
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
                        showsGlobalHistory: false,
                        isVisible: .constant(true)
                    )
                }
            }
            .searchable(
                text: $viewModel.query,
                placement: .toolbar,
                prompt: "Search"
            )
            .onSubmit(of: .search) {
                Task { await viewModel.startSearch() }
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
                        Text(ftsManager.isOptimizationOnly ? .ftsOptimizationBtn : .ftsMigrationUpdateBtn)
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
