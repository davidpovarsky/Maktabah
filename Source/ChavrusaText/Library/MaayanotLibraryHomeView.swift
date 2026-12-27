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
                MaayanotPDFShelf()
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
            LibrarySearchBookIndex.shared.prepare(library.displayedCategories)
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
                ContentUnavailableView(text("No Downloaded Books", "אין ספרים במכשיר"), icon: .downloads)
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
            Label(text("Library Unavailable", "הספרייה אינה זמינה"), icon: .library)
        } description: { Text(message) } actions: {
            Button(text("Try Again", "ניסיון נוסף"), icon: .retry) { Task { await retry() } }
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
                    Image(icon: .forward).font(.subheadline.bold()).foregroundStyle(.secondary)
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
            Image(icon: .libraryFilled).font(.title3).foregroundStyle(palette.ink)
                .frame(width: 44, height: 44)
                .background(LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name).font(.headline).lineLimit(2)
                MaayanotBookCount(count: folder.totalBookCount)
            }
            Spacer(minLength: 0)
            Image(icon: .forward).font(.footnote.bold()).foregroundStyle(.secondary)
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

enum MaayanotRecentCardSize {
    /// Two lines of the largest names leave no room for the place and the button.
    static func titleLines(for size: DynamicTypeSize) -> Int { size >= .accessibility2 ? 1 : 2 }

    /// The row is lazy and takes one height for all its cards, so the height is worked out from the lines.
    static func height(for size: DynamicTypeSize, scale: CGFloat) -> CGFloat {
        let ordinary = min(max(106, 106 * scale), 170)
        guard size.isAccessibilitySize else { return ordinary }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        func line(_ style: UIFont.TextStyle) -> CGFloat { UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).lineHeight }
        let lines = CGFloat(titleLines(for: size)) * line(.headline) + line(.subheadline) + line(.footnote)
        // 44 are the paddings and the gaps; the button's icon is a little taller than its line.
        return max(ordinary, (lines + 44 + 0.2 * line(.footnote)).rounded(.up))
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var typeScale: CGFloat = 1

    private var source: String { "recent-\(book.id)" }
    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        Button { open(book, source) } label: {
            HStack(spacing: 14) {
                MaayanotBookCover(title: book.shownTitle, palette: palette, isThumbnail: true).frame(width: 58, height: 82)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.shownTitle).font(.headline).lineLimit(MaayanotRecentCardSize.titleLines(for: typeSize)).minimumScaleFactor(0.8)
                    if let detail = [category, MaayanotReadingPlace.label(for: book.backendLocator)].compactMap({ $0 }).nonEmpty {
                        Text(detail.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Label(text("Continue", "המשך קריאה"), icon: .continueReading)
                        .font(.footnote.weight(.semibold)).foregroundStyle(palette.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.vertical, 4)
                Spacer(minLength: 0)
            }
            .padding(12)
            // Grows with the text size, or large text cuts the title; the width still fits a narrow iPhone.
            .frame(width: min(max(250, 250 * typeScale), 340), height: MaayanotRecentCardSize.height(for: typeSize, scale: typeScale))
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
    private var library: LibraryViewModel { navigationManager.libraryViewModel }

    func body(content: Content) -> some View {
        content.contextMenu {
            MaayanotBookMenuRows(book: book, navigationManager: navigationManager, locale: locale, open: open) { confirmsDeletion = true }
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

/// The menu's rows, a view of their own so that they are made when the menu opens
/// and not for every cover that scrolls in.
private struct MaayanotBookMenuRows: View {
    let book: BooksData
    let navigationManager: iOSNavigationManager
    let locale: Locale
    let open: () -> Void
    let delete: () -> Void
    private var history: HistoryViewModel { .shared }
    private var library: LibraryViewModel { navigationManager.libraryViewModel }
    /// A recent book may belong to another engine, which cannot download it.
    private var isDownloadable: Bool {
        library.managesOfflineWorks
            && book.backendLocator?.backend == BackendCoordinator.shared.activeBackendID
    }

    var body: some View {
        Button(action: open) {
            Label(StudyWorkspaceText(locale: locale)("Open", "פתיחה"), icon: .openBook)
        }
        Button { history.toggleFavorite(book) } label: {
            if history.isFavorite(book) { Label(String(localized: "Remove Favorite"), icon: .removeFavorite) }
            else { Label(String(localized: "Add Favorite"), icon: .addFavorite) }
        }
        Button { navigationManager.selectedBookForInfo = book } label: { BookInfoLabel() }
        if isDownloadable {
            if library.isBookDownloaded(book) {
                Button(role: .destructive) { delete() } label: {
                    Label(.Library.deleteDownload, icon: .delete)
                }
            } else {
                Button {
                    OtzariaLibraryImportActions.handleDownloadSingleBook(
                        book, viewModel: library, navigationManager: navigationManager)
                } label: {
                    Label(String(localized: "Download"), icon: .download)
                }
            }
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
    /// Where the fingers left the page that is now closing; nil for the Back button.
    fileprivate var pinch: MaayanotReaderPinch?
    /// How to ask each card on screen where it is. Written down by the cards themselves
    /// it was new for every card on every frame of a scroll.
    fileprivate var frames: [String: () -> CGRect] = [:]
    /// The card's place when the book last began to open or close.
    fileprivate private(set) var sourceFrame: CGRect?
    private var placed: (id: String, frame: () -> CGRect?)?
    /// Asked as the book sets off, outside any drawing.
    fileprivate func findSource() {
        guard let source else { sourceFrame = nil; return }
        let card = frames[source]?() ?? .zero
        sourceFrame = card.isEmpty ? (placed?.id == source ? placed?.frame() : nil) : card
    }
    /// For a card whose view may be recycled while the book is open. Asked again
    /// on closing: after a rotation the card stands elsewhere, or is not on screen.
    func place(_ id: String, at frame: @escaping () -> CGRect?) { placed = (id, frame) }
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
            .background {
                GeometryReader { card in
                    Color.clear.onAppear { zoom.frames[id] = { card.frame(in: .global) } }
                }
            }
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
    /// The colour of the page, drawn to the window's edges while it moves.
    var paper: Color = .clear
    /// Pinching in leaves the book, as the Back button does. Nil where it must not.
    var onPinchBack: (() -> Void)?
    /// The book covers the screens completely.
    var onLanded: () -> Void = {}
    @ViewBuilder let screens: Screens
    @ViewBuilder let reader: () -> Reader
    @State private var showsReader = false
    @State private var hasLanded = false
    /// How far the window reaches above and below this view.
    @State private var insets = EdgeInsets()
    /// `isOpen` as last seen, for work that runs after the update that changed it.
    @State private var isWanted = false
    @State private var pinch: MaayanotReaderPinch?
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
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The reader ignores the safe area, but until it stood exactly in place it ended above the
                    // home indicator, and the library showed below it. This padding does not depend on the motion.
                    .background { paper.padding(.top, -insets.top).padding(.bottom, -insets.bottom) }
                    .modifier(MaayanotReaderPinchEffect(pinch: pinch, reduceMotion: reduceMotion))
                    .transition(MaayanotReaderTransition(zoom: zoom, reduceMotion: reduceMotion, rightToLeft: layoutDirection == .rightToLeft,
                                                         insets: insets))
                    .zIndex(1)
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { insets = $0 }
        .background {
            MaayanotReaderPinchGesture(isEnabled: onPinchBack != nil && isOpen && (hasLanded || pinch != nil),
                                       changed: follow, ended: release)
        }
        .onChange(of: isOpen, initial: true) { wasOpen, open in
            isWanted = open
            // A book restored at launch is there at once.
            guard wasOpen != open else { showsReader = open; hasLanded = open; return }
            // The screen below stays in the window, so its search field would keep the keyboard over the book.
            if open { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            guard !open, hasLanded else { return move(open) }
            hasLanded = false
            // One update later: a view being removed no longer hears of changes,
            // and the bottom bar would keep its buttons over the screen below.
            Task { if !isWanted { move(false) } }
        }
        .onChange(of: hasLanded) { _, landed in if landed { onLanded() } }
    }

    private func move(_ open: Bool) {
        hasLanded = false
        zoom.pinch = open ? nil : pinch
        zoom.findSource()
        // Not a spring: its tail left a strip of the screen below beside the page for up to 0.6 s.
        // This motion reaches the edges and stops.
        var transaction = Transaction(animation: .easeOut(duration: 0.4))
        transaction.addAnimationCompletion(criteria: .removed) {
            guard isWanted == open else { return }
            hasLanded = open
            pinch = nil
            zoom.pinch = nil
        }
        withTransaction(transaction) {
            showsReader = open
            // A closing page is taken on from where the fingers left it.
            if open { pinch = nil }
        }
    }

    private func follow(_ fingers: MaayanotReaderPinch) {
        guard isOpen else { return }
        hasLanded = false
        pinch = fingers
    }

    private func release(_ closes: Bool) {
        guard isOpen, pinch != nil else { return }
        if closes, let onPinchBack { return onPinchBack() }
        withAnimation(.easeOut(duration: 0.25)) { pinch = nil } completion: {
            if isWanted, pinch == nil { hasLanded = true }
        }
    }
}

extension EnvironmentValues {
    /// False while the book is on its way or between the fingers. The routing
    /// surfaces inside it measure themselves again when it lands (no layout pass
    /// would tell them). UIKit draws the reader's bottom bar outside the moving
    /// page, so its buttons too come only now, and go before the page leaves.
    @Entry var maayanotReaderHasLanded = true
}

/// Two fingers holding the page: how small it is, and where they took it.
struct MaayanotReaderPinch: Equatable {
    static let gestureName = "reader-pinch-back"
    static let none = MaayanotReaderPinch(scale: 1, start: .zero, now: .zero)
    var scale: CGFloat
    /// The middle of the fingers, in the window.
    var start: CGPoint
    var now: CGPoint

    /// Never larger than the screen: spreading further only returns the page.
    static func pageScale(_ fingers: CGFloat) -> CGFloat { min(1, max(0.25, fingers)) }

    /// On release: leaves when the page is small or on its way there, and stays
    /// when the fingers were spreading again.
    static func leaves(scale: CGFloat, velocity: CGFloat) -> Bool {
        let velocity = velocity.isFinite ? velocity : 0
        return velocity < 0.3 && scale + velocity * 0.2 < 0.75
    }

    /// Where the middle of the page went.
    func center(of page: CGRect) -> CGPoint {
        CGPoint(x: now.x + scale * (page.midX - start.x), y: now.y + scale * (page.midY - start.y))
    }

    /// What is still to be done to the page so that it ends on the card. A result
    /// is almost as wide as the window, so a pinched page fitted to its width grew
    /// back under the fingers' last move: it shrinks into the card's height instead.
    func landing(on card: CGRect, page: CGRect) -> (scale: CGFloat, offset: CGSize) {
        let wide = card.width / max(1, page.width), high = card.height / max(1, page.height)
        let rest = max(0.05, self == .none ? wide : min(wide, high, scale)) / scale
        let held = center(of: page)
        return (rest, CGSize(width: card.midX - page.midX - rest * (held.x - page.midX),
                             height: card.midY - page.midY - rest * (held.y - page.midY)))
    }
}

private struct MaayanotReaderPinchEffect: ViewModifier {
    let pinch: MaayanotReaderPinch?
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let held = pinch ?? .none
        let moves = reduceMotion ? .none : held
        content
            .visualEffect { page, proxy in
                let full = proxy.frame(in: .global), center = moves.center(of: full)
                return page
                    .scaleEffect(moves.scale)
                    .offset(x: center.x - full.midX, y: center.y - full.midY)
            }
            .opacity(reduceMotion ? held.scale : 1)
    }
}

/// UIKit's own pinch, on the window. A gesture set on the stage in SwiftUI got
/// no touches: they go to the split view's UIKit views (seen on iOS 27.2).
private struct MaayanotReaderPinchGesture: UIViewRepresentable {
    let isEnabled: Bool
    let changed: (MaayanotReaderPinch) -> Void
    let ended: (_ closes: Bool) -> Void

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.changed = changed
        anchor.ended = ended
        // Turning it off cancels a pinch under way, so only when that is meant.
        if anchor.pinch.isEnabled != isEnabled { anchor.pinch.isEnabled = isEnabled }
    }

    /// An empty view that follows the stage in and out of its window.
    final class Anchor: UIView, UIGestureRecognizerDelegate {
        let pinch = UIPinchGestureRecognizer()
        var changed: (MaayanotReaderPinch) -> Void = { _ in }
        var ended: (Bool) -> Void = { _ in }
        private var start = CGPoint.zero
        private var now = CGPoint.zero
        private var startScale: CGFloat = 1
        /// The fingers have come closer, so the page is theirs.
        private var holdsPage = false
        /// Scrolls that may be running under the same fingers.
        private let pans = NSHashTable<UIPanGestureRecognizer>.weakObjects()

        override init(frame: CGRect) {
            super.init(frame: frame)
            pinch.name = MaayanotReaderPinch.gestureName
            pinch.isEnabled = false
            pinch.delegate = self
            pinch.addTarget(self, action: #selector(pinched))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            pinch.view?.removeGestureRecognizer(pinch)
            window?.addGestureRecognizer(pinch)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // On the book itself, not on a sheet or popover above it. SwiftUI often names its whole
            // hosting view as the touched one, so the split view cannot be asked for here.
            guard let root = window?.rootViewController?.viewIfLoaded else { return false }
            return touch.view?.isDescendant(of: root) == true
        }

        /// With two fingers: three are the system's Copy. The scale is still 1
        /// here, so whether they come closer is only known in `pinched`.
        override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard recognizer === pinch, pinch.numberOfTouches == 2 else { return false }
            holdsPage = false
            return true
        }

        /// A picture or web page that zooms keeps its own pinch.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            (other.view as? UIScrollView).map { $0.pinchGestureRecognizer === other && $0.maximumZoomScale > $0.minimumZoomScale } ?? false
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            // One finger often moves first and starts a scroll, which must not cost the pinch.
            guard let pan = other as? UIPanGestureRecognizer else { return false }
            pans.add(pan)
            return true
        }

        @objc private func pinched() {
            switch pinch.state {
            case .changed:
                if !holdsPage {
                    guard pinch.scale < 0.97, pinch.numberOfTouches >= 2 else { return }
                    holdsPage = true
                    start = pinch.location(in: nil)
                    startScale = pinch.scale
                    stopScrolling()
                }
                // With one finger lifted the middle jumps to the other finger.
                if pinch.numberOfTouches >= 2 { now = pinch.location(in: nil) }
                changed(MaayanotReaderPinch(scale: MaayanotReaderPinch.pageScale(pinch.scale / startScale), start: start, now: now))
            case .ended:
                if holdsPage { ended(MaayanotReaderPinch.leaves(scale: pinch.scale / startScale, velocity: pinch.velocity)) }
            case .cancelled, .failed:
                if holdsPage { ended(false) }
            default:
                break
            }
        }

        /// Ends a scroll these fingers started, so the text stays still in the shrinking page.
        private func stopScrolling() {
            for pan in pans.allObjects where pan.isEnabled && (pan.state == .began || pan.state == .changed) {
                pan.isEnabled = false
                pan.isEnabled = true
            }
            pans.removeAllObjects()
        }
    }
}

/// Grows the book out of its card and back. It only scales and moves the
/// finished page, so the text is not laid out again on every frame.
private struct MaayanotReaderTransition: Transition {
    let zoom: MaayanotReaderZoom
    let reduceMotion: Bool
    let rightToLeft: Bool
    /// How far the page's paper reaches above and below it.
    let insets: EdgeInsets

    func body(content: Content, phase: TransitionPhase) -> some View {
        let away = !phase.isIdentity && !reduceMotion
        let card = away ? zoom.sourceFrame : nil
        let held = zoom.pinch
        // A pinched page whose card is not on screen shrinks a little more and fades.
        let shrinks = away && card == nil && held != nil
        let slides = away && card == nil && held == nil
        let fades = !phase.isIdentity && !slides
        // The page is solid while it is large, and gives way to the card near its size.
        let fade: Animation = phase == .didDisappear ? .easeIn(duration: 0.18).delay(shrinks ? 0 : 0.2) : .easeOut(duration: 0.18)
        // A white page over the brown results stood out until its last moment. On the way it takes the colour
        // of the result's card, and on opening it grows out of that colour.
        let blends = card != nil && SearchResultZoom.isResult(zoom.source)
        let blend: Animation = phase == .didDisappear ? .easeOut(duration: 0.16) : .easeOut(duration: 0.3)
        content
            .overlay {
                Color.appCellBackground
                    .padding(.top, -insets.top)
                    .padding(.bottom, -insets.bottom)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .animation(blend) { $0.opacity(blends ? 1 : 0) }
            }
            .visualEffect { [rightToLeft] page, proxy in
                let full = proxy.frame(in: .global)
                let landing = card.map { (held ?? .none).landing(on: $0, page: full) }
                let slide = slides ? full.width * (rightToLeft ? -1 : 1) : 0
                return page
                    .scaleEffect(landing?.scale ?? (shrinks ? 0.8 : 1))
                    .offset(x: landing?.offset.width ?? slide, y: landing?.offset.height ?? 0)
            }
            .animation(fade) { $0.opacity(fades ? 0 : 1) }
    }
}
#endif
