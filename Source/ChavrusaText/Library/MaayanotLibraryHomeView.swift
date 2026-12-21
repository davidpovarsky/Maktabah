#if os(iOS)
import SwiftUI

/// The Library tab requested by the owner: recently opened books first, then
/// one shelf per original top-level category. The covers and shelves are the
/// owner's explicit choice; background, tint and folders stay the original's.
struct MaayanotLibraryHomeView: View {
    @Environment(iOSNavigationManager.self) private var navigationManager
    @Environment(\.locale) private var locale
    @State private var shelves: [MaayanotShelf] = []
    /// Top-level category of every book, for its cover colour.
    @State private var categories: [Int: (name: String, palette: MaayanotCoverPalette)] = [:]
    let zoomNamespace: Namespace.ID
    @Binding var zoomSource: String?
    var history = HistoryViewModel.shared

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var library: LibraryViewModel { navigationManager.libraryViewModel }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 30) {
                if !history.historyBooks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(text(.recentlyOpened))
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, MaayanotShelfMetrics.margin)
                        recentCards
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("library-recent-shelf")
                }
                ForEach(shelves) { MaayanotShelfRow(shelf: $0, zoomNamespace: zoomNamespace, open: open) }
                if library.hasMoreAuthors {
                    // Authors arrive a page at a time; the list has a "load more" row.
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .id(library.displayedCategories.count)
                        .onAppear { library.loadMoreAuthors() }
                }
            }
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .themeBackground()
        .themeTint()
        .overlay { placeholder }
        .navigationDestination(for: MaayanotCategoryRoute.self) {
            MaayanotCategoryView(category: $0.category, palette: $0.palette, rootName: $0.rootName, zoomNamespace: zoomNamespace, open: open)
        }
        .task { await library.loadLibrary() }
        .onChange(of: library.displayedCategories.map(ObjectIdentifier.init), initial: true) { _, _ in
            shelves = library.displayedCategories.compactMap(MaayanotShelf.init)
            var places: [Int: (name: String, palette: MaayanotCoverPalette)] = [:]
            for shelf in shelves { shelf.category.visitBooks { places[$0.id] = (shelf.category.name, shelf.palette) } }
            categories = places
        }
        .withActiveIntegrationStates()
        .accessibilityIdentifier("library-home")
    }

    private var recentCards: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(history.historyBooks.prefix(12)) { book in
                    let place = categories[book.id]
                    MaayanotRecentCard(book: book, category: place?.name, palette: place?.palette ?? .forCategory(book.book),
                                       zoomNamespace: zoomNamespace, open: open)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, MaayanotShelfMetrics.margin)
            .padding(.vertical, 6)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var placeholder: some View {
        if shelves.isEmpty {
            if case let .error(message) = library.state {
                LibraryLoadFailureView(message: message) { await library.refreshLibrary() }
            } else if library.state == .loading {
                ProgressView { Text(.Library.loadingLibrary) }
            } else if library.showOnlyDownloaded {
                ContentUnavailableView(text("No Downloaded Books", "אין ספרים במכשיר"), systemImage: "arrow.down.circle")
            }
        }
    }

    private func open(_ book: BooksData, from source: String) {
        zoomSource = source
        library.selectBook(book, using: navigationManager)
    }
}

/// Shown by the shelves and by the original list when the library did not load.
struct LibraryLoadFailureView: View {
    let message: String
    let retry: @MainActor () async -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let text = StudyWorkspaceText(locale: locale)
        ContentUnavailableView {
            Label(text("Library Unavailable", "הספרייה אינה זמינה"), systemImage: "books.vertical")
        } description: { Text(message) } actions: {
            Button(text("Try Again", "ניסיון נוסף")) { Task { await retry() } }
        }
    }
}

// MARK: - Shelf data

/// A projection of one original category; order and identity are unchanged.
private struct MaayanotShelf: Identifiable {
    static let previewCount = 14
    let category: CategoryData
    let books: [BooksData]
    let bookCount: Int
    let palette: MaayanotCoverPalette
    var id: ObjectIdentifier { ObjectIdentifier(category) }

    init?(category: CategoryData) {
        var preview: [BooksData] = []
        var count = 0
        category.visitBooks { book in
            count += 1
            if preview.count < Self.previewCount { preview.append(book) }
        }
        guard count > 0 else { return nil }
        self.category = category
        books = preview
        bookCount = count
        palette = .forCategory(category.name)
    }
}

private struct MaayanotCategoryRoute: Hashable {
    let category: CategoryData
    let palette: MaayanotCoverPalette
    let rootName: String
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.category === rhs.category }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(category)) }
}

extension CategoryData {
    func visitBooks(_ body: (BooksData) -> Void) {
        for child in children {
            if let book = child as? BooksData { body(book) }
            else if let nested = child as? CategoryData { nested.visitBooks(body) }
        }
    }

    var totalBookCount: Int {
        var count = 0
        visitBooks { _ in count += 1 }
        return count
    }
}

// MARK: - Shelf and category page

private enum MaayanotShelfMetrics {
    static let margin: CGFloat = 16
    static let cardWidth: CGFloat = 122
    static let cardHeight: CGFloat = 172
}

private struct MaayanotShelfRow: View {
    let shelf: MaayanotShelf
    let zoomNamespace: Namespace.ID
    let open: (BooksData, String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: MaayanotCategoryRoute(category: shelf.category, palette: shelf.palette, rootName: shelf.category.name)) {
                HStack(spacing: 6) {
                    Text(shelf.category.name).font(.title2.bold())
                    Image(systemName: "chevron.forward").font(.subheadline.bold()).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    MaayanotBookCount(count: shelf.bookCount)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, MaayanotShelfMetrics.margin)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .bottom, spacing: 16) {
                        ForEach(shelf.books) { book in
                            MaayanotBookCard(book: book, source: "shelf-\(shelf.category.id)-\(book.id)",
                                             palette: shelf.palette, categoryName: shelf.category.name,
                                             zoomNamespace: zoomNamespace, open: open)
                                .frame(width: MaayanotShelfMetrics.cardWidth)
                                .modifier(MaayanotShelfDepth())
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, MaayanotShelfMetrics.margin + 6)
                    .padding(.top, 6)
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                MaayanotShelfLedge().padding(.horizontal, MaayanotShelfMetrics.margin)
            }
        }
    }
}

private struct MaayanotCategoryView: View {
    let category: CategoryData
    let palette: MaayanotCoverPalette
    let rootName: String
    let zoomNamespace: Namespace.ID
    let open: (BooksData, String) -> Void

    private var folders: [CategoryData] {
        category.children.compactMap { $0 as? CategoryData }.filter { $0.totalBookCount > 0 }
    }
    private var books: [BooksData] { category.children.compactMap { $0 as? BooksData } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !folders.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                        ForEach(folders, id: \.id) { folder in
                            NavigationLink(value: MaayanotCategoryRoute(category: folder, palette: palette, rootName: rootName)) { folderCard(folder) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                if !books.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: MaayanotShelfMetrics.cardWidth, maximum: 150), spacing: 18)], spacing: 22) {
                        ForEach(books) { book in
                            MaayanotBookCard(book: book, source: "category-\(category.id)-\(book.id)",
                                             palette: palette, categoryName: rootName,
                                             zoomNamespace: zoomNamespace, open: open)
                        }
                    }
                }
            }
            .padding(MaayanotShelfMetrics.margin)
        }
        .themeBackground()
        .themeTint()
        .navigationTitle(category.name)
        .navigationBarTitleDisplayMode(.large)
        // A download started from a cover here is confirmed and followed here.
        .withActiveIntegrationStates()
    }

    private func folderCard(_ folder: CategoryData) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "books.vertical.fill").font(.title3).foregroundStyle(palette.ink)
                .frame(width: 44, height: 44)
                .background(LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name).font(.headline).lineLimit(2)
                MaayanotBookCount(count: folder.totalBookCount)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .modifier(MaayanotPaperCard())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Cards

private struct MaayanotBookCount: View {
    let count: Int
    @Environment(\.locale) private var locale

    var body: some View {
        Text(StudyWorkspaceText(locale: locale)(count == 1 ? "1 book" : "\(count) books",
                                                count == 1 ? "ספר אחד" : "\(count) ספרים"))
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}

private struct MaayanotBookCard: View {
    let book: BooksData
    let source: String
    let palette: MaayanotCoverPalette
    let categoryName: String?
    let zoomNamespace: Namespace.ID
    let open: (BooksData, String) -> Void

    var body: some View {
        Button { open(book, source) } label: {
            MaayanotBookCover(title: book.book, palette: palette)
                .frame(height: MaayanotShelfMetrics.cardHeight)
        }
        .buttonStyle(MaayanotCoverPressStyle())
        .matchedTransitionSource(id: source, in: zoomNamespace) {
            $0.clipShape(.rect(cornerRadius: 10))
        }
        .modifier(MaayanotBookMenu(book: book, palette: palette, categoryName: categoryName) { open(book, source) })
        .accessibilityLabel(book.book)
    }
}

/// A recently opened book with its place, ready to continue.
private struct MaayanotRecentCard: View {
    let book: BooksData
    let category: String?
    let palette: MaayanotCoverPalette
    let zoomNamespace: Namespace.ID
    let open: (BooksData, String) -> Void
    @Environment(\.locale) private var locale

    private var source: String { "recent-\(book.id)" }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        Button { open(book, source) } label: {
            HStack(spacing: 14) {
                MaayanotBookCover(title: book.book, palette: palette, isThumbnail: true).frame(width: 58, height: 82)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.book).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    if let detail = [category, MaayanotReadingPlace.label(for: book.backendLocator)].compactMap({ $0 }).nonEmpty {
                        Text(detail.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Label(text("Continue", "המשך קריאה"), systemImage: "book.pages")
                        .font(.footnote.weight(.semibold)).foregroundStyle(palette.text)
                }
                .padding(.vertical, 4)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(width: 250, height: 106)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.appCellBackground)
                    .overlay(LinearGradient(colors: [palette.colors[0].opacity(0.20), .clear], startPoint: .leading, endPoint: .trailing)
                        .clipShape(.rect(cornerRadius: 20)))
                    .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
            }
        }
        .buttonStyle(MaayanotCoverPressStyle())
        .matchedTransitionSource(id: source, in: zoomNamespace) {
            $0.background(.appCellBackground).clipShape(.rect(cornerRadius: 20))
        }
        .modifier(MaayanotBookMenu(book: book, palette: palette, categoryName: category) { open(book, source) })
        .accessibilityElement(children: .combine)
    }
}

private extension Array {
    var nonEmpty: Self? { isEmpty ? nil : self }
}

/// The system's long-press menu with a preview of the book itself.
struct MaayanotBookMenu: ViewModifier {
    let book: BooksData
    let palette: MaayanotCoverPalette
    let categoryName: String?
    let open: () -> Void
    @Environment(iOSNavigationManager.self) private var navigationManager
    @Environment(\.locale) private var locale
    @State private var confirmsDeletion = false
    private var history: HistoryViewModel { .shared }
    private var library: LibraryViewModel { navigationManager.libraryViewModel }
    /// A recent book may belong to another engine, which cannot download it.
    private var isDownloadable: Bool {
        library.managesOfflineWorks
            && book.backendLocator?.backend == BackendCoordinator.shared.activeBackendID
    }

    func body(content: Content) -> some View {
        content.contextMenu {
            Button(action: open) {
                Label(StudyWorkspaceText(locale: locale)("Open", "פתיחה"), systemImage: "book")
            }
            Button { history.toggleFavorite(book) } label: {
                if history.isFavorite(book) { Label(String(localized: "Remove Favorite"), systemImage: "star.slash") }
                else { Label(String(localized: "Add Favorite"), systemImage: "star") }
            }
            Button { navigationManager.selectedBookForInfo = book } label: { BookInfoLabel() }
            if isDownloadable {
                if library.isBookDownloaded(book) {
                    Button(role: .destructive) { confirmsDeletion = true } label: {
                        Label(.Library.deleteDownload, systemImage: "trash")
                    }
                } else {
                    Button {
                        OtzariaLibraryImportActions.handleDownloadSingleBook(
                            book, viewModel: library, navigationManager: navigationManager)
                    } label: {
                        Label(String(localized: "Download"), systemImage: "icloud.and.arrow.down")
                    }
                }
            }
        } preview: {
            MaayanotBookPreview(book: book, palette: palette, categoryName: categoryName)
                .environment(\.locale, locale)
        }
        .alert(.Library.deleteDownload, isPresented: $confirmsDeletion) {
            Button("Delete", role: .destructive) { Task { await library.deleteSingleBook(book) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(LibraryViewModel.deleteConfirmationMessage(for: [book]))
        }
    }
}

/// Books settle back slightly as they leave the shelf's ends.
private struct MaayanotShelfDepth: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.scrollTransition(.interactive, axis: .horizontal) { view, phase in
                view.scaleEffect(phase.isIdentity ? 1 : 0.88, anchor: .bottom)
                    .opacity(phase.isIdentity ? 1 : 0.7)
            }
        }
    }
}

/// Fill, hairline and shadow of the original history and favourites cards.
private struct MaayanotPaperCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.appCellBackground)
                    .shadow(color: .black.opacity(0.03), radius: 4, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color(.secondarySystemFill), lineWidth: 0.3)
            )
            .contentShape(.rect(cornerRadius: 20))
    }
}

/// While a book is open, a sideways swipe turns the sidebar's pages or the
/// book's; closing the book belongs to its own back button.
struct MaayanotReaderBackSwipeGuard: UIViewControllerRepresentable {
    enum Scope {
        /// Every swipe that closes the book.
        case all
        /// Only the zoom's pull down, which here turns to the previous
        /// chapter; swiping back from the edge still closes the book.
        case pullDown
    }

    var scope = Scope.all
    var closing: MaayanotReaderClosing?

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.scope = scope
        closing?.controller = controller
        controller.suspend()
    }

    final class Controller: UIViewController {
        var scope = Scope.all
        private weak var owner: UINavigationController?

        /// Drops the zoom from the pushed screen, so it leaves by the plain pop.
        func usesStandardTransition() { owner?.topViewController?.preferredTransition = nil }

        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); suspend() }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); suspend() }
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); set(true) }

        func suspend() {
            if owner == nil { owner = navigationController }
            set(false)
        }

        private func set(_ enabled: Bool) {
            if scope == .all {
                owner?.interactivePopGestureRecognizer?.isEnabled = enabled
                if #available(iOS 26.0, *) { owner?.interactiveContentPopGestureRecognizer?.isEnabled = enabled }
            }
            // The zoom adds its own ways to close: a pull down, which here
            // turns to the previous chapter, and a drag from the edge, which
            // opens the sidebar. They sit on the pushed screen's own view.
            var next: UIView? = view
            while let current = next, current !== owner?.view {
                for gesture in current.gestureRecognizers ?? [] {
                    guard let name = gesture.name, name.contains("ZoomInteractiveDismiss"), !name.contains("Pinch") else { continue }
                    if scope == .pullDown, name.contains("Edge") { continue }
                    gesture.isEnabled = enabled
                }
                next = current.superview
            }
        }
    }
}

/// Lets the layout choose how the open book leaves the screen.
@MainActor
final class MaayanotReaderClosing {
    weak var controller: MaayanotReaderBackSwipeGuard.Controller?
    func usesStandardTransition() { controller?.usesStandardTransition() }
}

extension EnvironmentValues {
    /// Set by the stack that shows a book over the search results.
    @Entry var searchResultZoomNamespace: Namespace.ID?
}

/// The system zoom from the tapped card into the book, and back again.
/// Reduce Motion and books opened without a card keep the standard push.
struct MaayanotReaderZoom: ViewModifier {
    let source: String?
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if let source, !reduceMotion {
            content
                .navigationTransition(.zoom(sourceID: source, in: namespace))
        } else {
            content
        }
    }
}
#endif
