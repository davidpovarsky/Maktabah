import SwiftUI
import UIKit

// MARK: - SwiftUI View

struct iOSLibraryView: View {
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    @Environment(\.maktabahNativeRoutingSession) private var nativeSession
    @Environment(\.readerSidebarCatalogToolbarHidden) private var sidebarHidesToolbar
    @Environment(\.otzariaHanlinChatOwner) private var studyChatOwner

    var body: some View {
        @Bindable var viewModel = navigationManager.libraryViewModel

        let importErrorBinding = Binding<Bool>(
            get: { viewModel.importErrorMessage != nil },
            set: { if !$0 { viewModel.importErrorMessage = nil } }
        )

        let singleDeleteBinding = Binding<Bool>(
            get: { viewModel.singleBookToDelete != nil },
            set: { if !$0 { viewModel.singleBookToDelete = nil } }
        )

        libraryVC(viewModel: viewModel)
            // A search that matches no book says so instead of an empty list.
            .overlay {
                let query = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                if !query.isEmpty, viewModel.hasLoadedLibrary, viewModel.displayedCategories.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .modifier(MaktabahNativeLibraryComponentContainer(model: viewModel))
            .onChange(of: viewModel.selectedBookIds) { _, _ in
                handleSelectionChange(viewModel: viewModel)
            }
            .toolbar {
                if !sidebarHidesToolbar { toolbarContent(viewModel: viewModel) }
            }
            .sheet(isPresented: $viewModel.showingImportSheet) {
                NavigationStack {
                    OfflineImportFormView { result in
                        switch result {
                        case .success:
                            viewModel.showImportSuccessAlert = true
                            viewModel.showingImportSheet = false
                        case let .failure(error):
                            viewModel.importErrorMessage = error.localizedDescription
                        }
                    }
                }
            }
            .sheet(isPresented: $viewModel.showingUpdateSheet) {
                if MaktabahBookUpdateSafety.isMaktabahActive { UpdateView() }
            }
            .task {
                if MaktabahBookUpdateSafety.isMaktabahActive { viewModel.checkBookUpdatesPeriodically() }
            }
            .alert(.Library.importSuccess, isPresented: $viewModel.showImportSuccessAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(.Library.importSuccessDesc)
            }
            .alert(.Library.importError, isPresented: importErrorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.importErrorMessage ?? "")
            }
            .alert(.Library.deleteDownload, isPresented: $viewModel.showingDeleteConfirmation) {
                Button("Delete", role: .destructive) {
                    viewModel.startBulkDeletion {}
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(LibraryViewModel.deleteConfirmationMessage(for: viewModel.selectedDeleteBooks))
            }
            .alert(.Library.deleteDownload, isPresented: singleDeleteBinding) {
                Button("Delete", role: .destructive) {
                    if let book = viewModel.singleBookToDelete {
                        Task {
                            await viewModel.deleteSingleBook(book)
                            viewModel.singleBookToDelete = nil
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if let book = viewModel.singleBookToDelete {
                    Text(LibraryViewModel.deleteConfirmationMessage(for: [book]))
                }
            }
    }

    private func libraryVC(viewModel: LibraryViewModel) -> some View {
        LibraryViewControllerWrapper(
            navigationManager: navigationManager,
            viewModel: viewModel,
            showOnlyDownloaded: Binding(
                get: { viewModel.showOnlyDownloaded },
                set: { viewModel.showOnlyDownloaded = $0 }
            ),
            onDeleteSingleBook: { book in
                viewModel.singleBookToDelete = book
            },
            onDownloadSingleBook: { book in
                OtzariaLibraryImportActions.handleDownloadSingleBook(
                    book,
                    viewModel: viewModel,
                    navigationManager: navigationManager
                )
            },
            onShowBookInfo: { book in
                navigationManager.selectedBookForInfo = book
            },
            nativeSelection: nativeSession?.librarySelectionBinding,
            nativeQuery: nativeSession?.libraryQueryBinding
        )
        .themeTint()
        .ignoresSafeArea()
        .accessibilityIdentifier("library-contents-list")
        .background { MaktabahNativeLibraryComponentMarker(anchor: .contents, model: viewModel) }
        .overlay {
            if viewModel.state == .loading {
                ProgressView {
                    Text(.Library.loadingLibrary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .themeBackground()
            } else if case let .error(message) = viewModel.state {
                LibraryLoadFailureView(message: message) { await viewModel.refreshLibrary() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .themeBackground()
            }
        }
        .withActiveIntegrationStates()
    }

    private func handleSelectionChange(viewModel: LibraryViewModel) {
        OtzariaLibraryImportActions.handleSelectionChange(
            viewModel: viewModel,
            navigationManager: navigationManager
        )
    }

    @ToolbarContentBuilder
    private func toolbarContent(viewModel: LibraryViewModel) -> some ToolbarContent {
        if viewModel.isSelectionMode {
            selectionToolbarItems(viewModel: viewModel)
        } else {
            standardToolbarItems(viewModel: viewModel)
        }
    }

    @ToolbarContentBuilder
    private func selectionToolbarItems(viewModel: LibraryViewModel) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Done") {
                viewModel.exitSelectionMode()
            }
            .disabled(viewModel.isBulkDownloading)
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                viewModel.showingDeleteConfirmation = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .disabled(viewModel.selectedDeleteCount == 0 || viewModel.isBulkDownloading)
            .tint(.red)
        }
    }

    @ToolbarContentBuilder
    private func standardToolbarItems(viewModel: LibraryViewModel) -> some ToolbarContent {
        if viewModel.supportsAuthorGrouping {
            ToolbarItem(placement: .topBarTrailing) {
                groupByMenu(viewModel: viewModel)
            }
        }

        if viewModel.supportsDownloadedFilter {
            ToolbarItem(placement: .topBarTrailing) {
                downloadedFilterToggle(viewModel: viewModel)
            }
        }

        CustomToolbarSpacer(placement: .topBarTrailing)

        // Without any of these the menu would open empty.
        if viewModel.managesOfflineWorks || viewModel.canImportBooks || studyChatOwner != nil {
            ToolbarItem(placement: .topBarTrailing) {
                optionsMenu(viewModel: viewModel)
            }
        }
    }

    private func groupByMenu(viewModel: LibraryViewModel) -> some View {
        Menu {
            Section("Group By") {
                Button { viewModel.viewMode = .category } label: {
                    Label("Category", systemImage: "folder")
                }
                Button { viewModel.viewMode = .author } label: {
                    Label("Author", systemImage: "person")
                }
            }
        } label: {
            Label(
                "Group By",
                systemImage: viewModel.viewMode == .category ? "folder" : "person"
            )
        }
        .accessibilityIdentifier("library-grouping")
        .background { MaktabahNativeLibraryComponentMarker(anchor: .grouping, model: viewModel) }
    }

    private func downloadedFilterToggle(viewModel: LibraryViewModel) -> some View {
        Toggle(isOn: Binding(
            get: { viewModel.showOnlyDownloaded },
            set: { viewModel.showOnlyDownloaded = $0 }
        )) {
            Label(String(localized: .Library.downloaded), systemImage: "line.3.horizontal.decrease")
        }
        .labelStyle(.iconOnly)
        .toggleStyle(.button)
        .accessibilityIdentifier("library-downloaded-filter")
        .background { MaktabahNativeLibraryComponentMarker(anchor: .downloadedFilter, model: viewModel) }
    }

    private func optionsMenu(viewModel: LibraryViewModel) -> some View {
        Menu {
            LibraryOptionsMenuItems(viewModel: viewModel)
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(String(localized: .Library.libraryOptions))
        .help(String(localized: .Library.libraryOptions))
        .accessibilityIdentifier("library-options")
        .background { MaktabahNativeLibraryComponentMarker(anchor: .options, model: viewModel) }
    }
}

/// The commands of the original options menu, for the list and the shelves.
private struct LibraryOptionsMenuItems: View {
    let viewModel: LibraryViewModel
    /// The sheets belong to the list, so the shelves switch to it first.
    var showList: () -> Void = {}

    var body: some View {
        if viewModel.managesOfflineWorks {
            Button {
                viewModel.enterSelectionMode()
            } label: {
                Label(.Library.select, systemImage: "checkmark.circle")
            }
        }

        if MaktabahBookUpdateSafety.isMaktabahActive {
            Button {
                showList()
                viewModel.showingUpdateSheet = true
            } label: {
                let bookUpdates = String(localized: .Library.booksUpdates)
                Label(
                    viewModel.availableUpdateCount > 0
                        ? "\(bookUpdates) (\(viewModel.availableUpdateCount))"
                        : bookUpdates,
                    systemImage: "arrow.triangle.2.circlepath"
                )
            }
        }

        OtzariaHanlinChatLaunchButton(identifier: "otzaria-hanlin-global-launch")

        if viewModel.canImportBooks {
            Button {
                showList()
                viewModel.showingImportSheet = true
            } label: {
                Label(String(localized: .Library.importBook), systemImage: "plus.viewfinder")
            }
        }
    }
}

/// The list's toolbar commands in one menu, for the shelves. Selecting books
/// opens the list by itself, because only the list can show a selection.
struct LibraryShelvesOptionsMenu: View {
    let viewModel: LibraryViewModel
    let showList: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        Menu {
            Button(action: showList) {
                Label(StudyWorkspaceText(locale: locale)("Show List", "תצוגת רשימה"), systemImage: "list.bullet")
            }
            .accessibilityIdentifier("library-layout-toggle")
            if viewModel.supportsAuthorGrouping {
                Picker("Group By", selection: Binding(
                    get: { viewModel.viewMode },
                    set: { viewModel.viewMode = $0 }
                )) {
                    Label("Category", systemImage: "folder").tag(LibraryViewMode.category)
                    Label("Author", systemImage: "person").tag(LibraryViewMode.author)
                }
                .pickerStyle(.inline)
            }
            if viewModel.supportsDownloadedFilter {
                Toggle(isOn: Binding(
                    get: { viewModel.showOnlyDownloaded },
                    set: { viewModel.showOnlyDownloaded = $0 }
                )) {
                    Label(StudyWorkspaceText(locale: locale)("Downloaded", "ספרים במכשיר"),
                          systemImage: "line.3.horizontal.decrease")
                }
            }
            LibraryOptionsMenuItems(viewModel: viewModel, showList: showList)
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(String(localized: .Library.libraryOptions))
        .help(String(localized: .Library.libraryOptions))
        .accessibilityIdentifier("library-options")
    }
}
