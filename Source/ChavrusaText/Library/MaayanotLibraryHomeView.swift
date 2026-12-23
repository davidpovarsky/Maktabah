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
    let zoom: MaayanotReaderZoom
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
                ForEach(shelves) { MaayanotShelfRow(shelf: $0, zoom: zoom, open: open) }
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
            MaayanotCategoryView(category: $0.category, palette: $0.palette, rootName: $0.rootName, zoom: zoom, open: open)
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
                                       zoom: zoom, open: continueReading)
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

    private func continueReading(_ book: BooksData, from source: String) {
        zoomSource = source
        library.continueReading(book, using: navigationManager)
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
    let zoom: MaayanotReaderZoom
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
                                             zoom: zoom, open: open)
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
    let zoom: MaayanotReaderZoom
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
                                             zoom: zoom, open: open)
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
    let zoom: MaayanotReaderZoom
    let open: (BooksData, String) -> Void

    var body: some View {
        Button { open(book, source) } label: {
            MaayanotBookCover(title: book.book, palette: palette)
                .frame(height: MaayanotShelfMetrics.cardHeight)
        }
        .buttonStyle(MaayanotCoverPressStyle())
        .modifier(MaayanotReaderZoomSource(id: source, zoom: zoom))
        .modifier(MaayanotBookMenu(book: book, palette: palette, categoryName: categoryName) { open(book, source) })
        .accessibilityLabel(book.book)
    }
}

/// A recently opened book with its place, ready to continue.
private struct MaayanotRecentCard: View {
    let book: BooksData
    let category: String?
    let palette: MaayanotCoverPalette
    let zoom: MaayanotReaderZoom
    let open: (BooksData, String) -> Void
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .headline) private var typeScale: CGFloat = 1

    private var source: String { "recent-\(book.id)" }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        Button { open(book, source) } label: {
            HStack(spacing: 14) {
                MaayanotBookCover(title: book.shownTitle, palette: palette, isThumbnail: true).frame(width: 58, height: 82)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.shownTitle).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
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
            // Grows with the text size, or large text cuts the title; the width still fits a narrow iPhone.
            .frame(width: min(max(250, 250 * typeScale), 340), height: min(max(106, 106 * typeScale), 170))
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.appCellBackground)
                    .overlay(LinearGradient(colors: [palette.colors[0].opacity(0.20), .clear], startPoint: .leading, endPoint: .trailing)
                        .clipShape(.rect(cornerRadius: 20)))
                    .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
            }
        }
        .buttonStyle(MaayanotCoverPressStyle())
        .modifier(MaayanotReaderZoomSource(id: source, zoom: zoom))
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

// MARK: - The open book on iPad

/// Where the cards on screen are, and which of them opened the current book.
/// Not observed: a frame is only read when a book opens or closes.
@MainActor
final class MaayanotReaderZoom {
    /// Nil opens and closes the book with the standard sideways slide.
    var source: String?
    fileprivate var frames: [String: CGRect] = [:]
    fileprivate var sourceFrame: CGRect? { source.flatMap { frames[$0] } }
    /// For a card whose view may be recycled while the book is open.
    func place(_ id: String, at frame: CGRect?) { frames[id] = frame }
}

extension EnvironmentValues {
    /// Set by the screen that shows a book over the search results, on iPad only.
    @Entry var searchResultZoom: MaayanotReaderZoom?
}

/// A card the open book grows out of and returns to.
struct MaayanotReaderZoomSource: ViewModifier {
    let id: String
    let zoom: MaayanotReaderZoom

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { zoom.frames[id] = $0 }
            .onDisappear { zoom.frames[id] = nil }
    }
}

/// The open book stands above the whole tab view, beside the screens'
/// NavigationStacks and never pushed into one: the reader is a
/// NavigationSplitView, and SwiftUI can lay out a split view inside a stack
/// endlessly on a busy device (docs/FORK_DECISIONS.md, "The iPad reader is
/// never pushed"). The screens stay below, so their place and pages are kept,
/// and the tab bar is covered: hiding it moved the library by a row for a frame.
struct MaayanotReaderStage<Screens: View, Reader: View>: View {
    let isOpen: Bool
    let zoom: MaayanotReaderZoom
    @ViewBuilder let screens: Screens
    @ViewBuilder let reader: () -> Reader
    @State private var showsReader = false
    @State private var hasLanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        ZStack {
            screens
                .allowsHitTesting(!isOpen)
                .accessibilityHidden(isOpen)
            if showsReader {
                reader()
                    .environment(\.maayanotReaderHasLanded, hasLanded)
                    .transition(MaayanotReaderTransition(zoom: zoom, reduceMotion: reduceMotion, rightToLeft: layoutDirection == .rightToLeft))
                    .zIndex(1)
            }
        }
        .onChange(of: isOpen, initial: true) { wasOpen, open in
            // A book restored at launch is there at once.
            guard wasOpen != open else { showsReader = open; hasLanded = open; return }
            // The screen below stays in the window, so its search field would keep the keyboard over the book.
            if open { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            hasLanded = false
            withAnimation(.smooth(duration: 0.45)) { showsReader = open } completion: { hasLanded = showsReader }
        }
    }
}

extension EnvironmentValues {
    /// False while the book is still on its way. The routing surfaces inside it
    /// measure themselves again when it lands; no layout pass would tell them.
    @Entry var maayanotReaderHasLanded = true
}

/// Grows the book out of its card and back. It only scales and moves the
/// finished page, so the text is not laid out again on every frame.
private struct MaayanotReaderTransition: Transition {
    let zoom: MaayanotReaderZoom
    let reduceMotion: Bool
    let rightToLeft: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let away = !phase.isIdentity && !reduceMotion
        let card = away ? zoom.sourceFrame : nil
        let slides = away && card == nil
        let fades = !phase.isIdentity && !slides
        // The page is solid while it is large, and gives way to the card near its size.
        let fade: Animation = phase == .didDisappear ? .easeIn(duration: 0.18).delay(0.2) : .easeOut(duration: 0.18)
        content
            .visualEffect { [rightToLeft] page, proxy in
                let full = proxy.frame(in: .global)
                let scale = card.map { max(0.05, $0.width / max(1, full.width)) } ?? 1
                let slide = slides ? full.width * (rightToLeft ? -1 : 1) : 0
                return page
                    .scaleEffect(scale)
                    .offset(x: card.map { $0.midX - full.midX } ?? slide, y: card.map { $0.midY - full.midY } ?? 0)
            }
            .animation(fade) { $0.opacity(fades ? 0 : 1) }
    }
}
#endif
