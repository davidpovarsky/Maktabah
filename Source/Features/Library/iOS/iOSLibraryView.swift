import OSLog
import SwiftUI
import UIKit

// MARK: - SwiftUI View

struct iOSLibraryView: View {
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    @Environment(\.maayanotNativeRoutingSession) private var nativeSession
    @Environment(\.readerSidebarCatalogToolbarHidden) private var sidebarHidesToolbar
    @Environment(\.otzariaHanlinChatOwner) private var studyChatOwner
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.libraryShowsShelves) private var showsShelves
    @Environment(\.locale) private var locale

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
            // On iPhone the original list filter stays; a chapter or verse is
            // looked up as on iPad and shown above the filtered list.
            .safeAreaInset(edge: .top, spacing: 0) {
                if horizontalSizeClass == .compact {
                    LibraryPassageLookupRow(query: viewModel.searchQuery, manager: navigationManager,
                                            libraryLoading: viewModel.state == .loading,
                                            listIsEmpty: viewModel.displayedCategories.isEmpty)
                }
            }
            .modifier(MaayanotNativeLibraryComponentContainer(model: viewModel))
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
                if MaayanotBookUpdateSafety.isMaayanotActive { UpdateView() }
            }
            .task {
                if MaayanotBookUpdateSafety.isMaayanotActive { viewModel.checkBookUpdatesPeriodically() }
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
        .markerInFrontOfList { MaayanotNativeLibraryComponentMarker(anchor: .contents, model: viewModel) }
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
        if viewModel.managesOfflineWorks || viewModel.canImportBooks || studyChatOwner != nil || showsShelves != nil {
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
        .background { MaayanotNativeLibraryComponentMarker(anchor: .grouping, model: viewModel) }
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
        .background { MaayanotNativeLibraryComponentMarker(anchor: .downloadedFilter, model: viewModel) }
    }

    private func optionsMenu(viewModel: LibraryViewModel) -> some View {
        Menu {
            if let showsShelves {
                Button(action: showsShelves) {
                    Label(StudyWorkspaceText(locale: locale)("Show Shelves", "תצוגת מדפים"), systemImage: "books.vertical")
                }
                .accessibilityIdentifier("library-layout-toggle")
            }
            LibraryOptionsMenuItems(viewModel: viewModel)
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(String(localized: .Library.libraryOptions))
        .help(String(localized: .Library.libraryOptions))
        .accessibilityIdentifier("library-options")
        .background { MaayanotNativeLibraryComponentMarker(anchor: .options, model: viewModel) }
    }
}

extension EnvironmentValues {
    /// Set where the list can give way to the shelves and the bar has no button for it.
    @Entry var libraryShowsShelves: (@MainActor @Sendable () -> Void)?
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

        if MaayanotBookUpdateSafety.isMaayanotActive {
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

/// The exact place for the typed text, with the same three endings as on iPad:
/// the place, "not found", or "could not check".
struct LibraryPassageLookupRow: View {
    let query: String
    let manager: iOSNavigationManager
    /// Right after a first install the catalogue is still loading: the list is
    /// empty and the lookup cannot answer yet, so the row says so and asks
    /// again once it has loaded, without new typing.
    var libraryLoading = false
    /// The filtered book list has nothing for the typed text.
    var listIsEmpty = false
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var match: LibraryPassageMatch?
    @State private var state: Lookup = .idle
    /// What the row draws of the lookup, with its own times.
    @State private var place = LibraryPlaceModel()
    /// Raised by "Try Again", which asks for the same text once more.
    @State private var attempt = 0

    enum Lookup: Equatable { case idle, looking, found, notFound, couldNotCheck, retrying }

    /// The ending a finished lookup shows: the place, "not found", or "could not check".
    static func ending(for outcome: LibraryPassageMatch.Outcome) -> Lookup {
        !outcome.matches.isEmpty ? .found : outcome.couldNotCheck ? .couldNotCheck : .notFound
    }

    /// What the search screen shows besides the book list. Never nothing while
    /// text is typed: loading, looking, the place, or "not found".
    enum Shown: Equatable { case nothing, libraryLoading, lookup, nothingFound }

    static func shown(query: String, libraryLoading: Bool, listIsEmpty: Bool, lookup: Lookup) -> Shown {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .nothing }
        if libraryLoading { return .libraryLoading }
        switch lookup {
        case .idle, .notFound: return listIsEmpty ? .nothingFound : (lookup == .notFound ? .lookup : .nothing)
        default: return .lookup
        }
    }

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        Group {
            switch Self.shown(query: query, libraryLoading: libraryLoading, listIsEmpty: listIsEmpty, lookup: state) {
            case .nothing, .lookup: lookupRow
            case .libraryLoading:
                row(title: text("The library is loading…", "הספרייה נטענת…"), detail: nil, symbol: "books.vertical")
                    .accessibilityIdentifier("library-search-loading")
            case .nothingFound:
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                    Text(text("Not found", "לא נמצא")).font(.headline)
                    Text(text("No book or passage by that name", "אין ספר או מקום בשם הזה"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .background(Color.appBackground)
                .accessibilityIdentifier("library-search-not-found")
            }
        }
        .background { SystemSearchFieldLens(isSearching: state == .looking) }
        .themeTint()
        .task(id: libraryLoading) { if !libraryLoading { LibraryPlaceBookIndex.shared.prepare() } }
        .onChange(of: state, initial: true) { _, new in Self.stateObserver?(new) }
        // Asked again when the catalogue has loaded, with the same text.
        .task(id: LookupKey(query: query, libraryLoading: libraryLoading, attempt: attempt)) {
            let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            match = nil
            guard !libraryLoading, LibraryPassageMatch.mayNamePassage(typed) else { state = .idle; place.reset(); return }
            // Counts and reasons only, never the typed text.
            Logger.app.notice("Library place lookup: start, \(typed.count) characters")
            defer { if Task.isCancelled { Logger.app.notice("Library place lookup: cancelled (text or library state changed)") } }
            state = .looking
            place.begin(typed, reduceMotion: reduceMotion)
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            var outcome = await Self.limitedLookup(typed)
            for _ in 0..<2 where outcome.couldNotCheck && !Task.isCancelled {
                state = .retrying
                place.finish(.couldNotCheck(retrying: true))
                try? await Task.sleep(for: Self.retryDelay)
                guard !Task.isCancelled else { return }
                outcome = await Self.limitedLookup(typed)
            }
            guard !Task.isCancelled else { return }
            let answer = await outcome.matches.first?.answer()
            guard !Task.isCancelled else { return }
            match = outcome.matches.first
            state = Self.ending(for: outcome)
            if let answer { place.found(answer) } else {
                place.finish(outcome.couldNotCheck ? .couldNotCheck(retrying: false) : .notFound)
            }
            Logger.app.notice("Library place lookup: end, \(outcome.matches.count) places, could not check \(outcome.couldNotCheck)")
            if let found = match, let answer, let detail = await found.loadDetail(), !Task.isCancelled {
                place.update(answer.with(detail))
            }
        }
    }

    private struct LookupKey: Equatable { let query: String; let libraryLoading: Bool; let attempt: Int }

    /// The lookup the row asks; tests replace it with one that never answers.
    nonisolated(unsafe) static var lookup: @Sendable (String) async -> LibraryPassageMatch.Outcome = { await LibraryPassageMatch.find($0) }
    /// Every lookup ends within this, also one that never answers ("could not check").
    nonisolated(unsafe) static var lookupLimit: Duration = .seconds(10)
    nonisolated(unsafe) static var retryDelay: Duration = .seconds(3)
    /// Each state the row takes, for tests.
    nonisolated(unsafe) static var stateObserver: ((Lookup) -> Void)?

    private static func limitedLookup(_ typed: String) async -> LibraryPassageMatch.Outcome {
        await LibraryPassageMatch.withTimeLimit(lookupLimit) { await lookup(typed) }
            ?? LibraryPassageMatch.Outcome(couldNotCheck: true)
    }

    @ViewBuilder private var lookupRow: some View {
        Group {
            switch state {
            case .idle:
                // Not EmptyView: a Group holding only EmptyView has no view for
                // `.task` to attach to, so the lookup never started and the
                // iPhone search stayed blank.
                Color.clear.frame(height: 0)
            default:
                // One button in every state: the row then stays the same view, and
                // only what is inside it fades from the path to the place.
                Button(action: activate) {
                    LibraryPlaceRow(progress: place.progress)
                        .padding(.horizontal, 16)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(place.progress.opensPlace || place.progress.offersRetry)
                .accessibilityRemoveTraits(place.progress.opensPlace || place.progress.offersRetry ? [] : .isButton)
                .accessibilityIdentifier("library-passage-row")
                // Last, outside everything that shapes the accessibility element: this colour reaches up
                // under the bars, and before those modifiers it took the row's frame to the top of the screen.
                .background(Color.appBackground)
            }
        }
    }

    private func activate() {
        if place.progress.offersRetry { attempt += 1 }
        else if place.progress.opensPlace { match?.open(using: manager) }
    }

    private func row(title: String, detail: String?, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).lineLimit(1)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        // The app's own paper, not the bar material: that drew a white strip
        // over the beige list and changed the header colour with it.
        .background(Color.appBackground)
        .contentShape(Rectangle())
    }
}
