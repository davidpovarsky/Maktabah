//
//  HistoryComponents.swift
//  Maktabah-iOS
//

import SwiftUI

// MARK: - Scroll State

@Observable
final class ScrollState {
    var normalizedOffset: CGFloat = 0 // 0.0 to 1.0
    var lastScrollingRow: Int?
}

// MARK: - Card size

/// A book's card is one line high, as in the original. In large text a name wraps, and the card has room for all
/// of it: at the largest size two lines held only two words of "פניני הלכה, תפילה".
enum HistoryBookCardSize {
    static func nameLines(_ size: DynamicTypeSize) -> Int { size >= .xxxLarge ? 2 : 1 }

    /// `line` is the height of one line of the name in the current text size; `names` are the books that share it.
    static func height(_ size: DynamicTypeSize, line: CGFloat, names: [String]) -> CGFloat {
        guard nameLines(size) > 1 else { return 50 }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traits)
        // The card without its margins, the star and the gap before it.
        let width = maxWidth(size) - 24 - 8 - line
        let lines = names.map { name in
            let box = (name as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                      options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil)
            return Int((box.height / font.lineHeight).rounded(.up))
        }
        return max(50, line * CGFloat(max(nameLines(size), lines.max() ?? 0)) + 20)
    }

    static func maxWidth(_ size: DynamicTypeSize) -> CGFloat { nameLines(size) == 1 ? 250 : 300 }
}

// MARK: - Main Grid View

struct HistoryHorizontalGrid: View {
    let books: [BooksData]
    var viewModel: HistoryViewModel
    @Environment(\.layoutDirection) var layoutDirection
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var nameLine: CGFloat = 23
    private func cardHeight(_ books: [BooksData]) -> CGFloat {
        HistoryBookCardSize.height(typeSize, line: nameLine, names: books.map(\.book))
    }
    private let cardSpacing: CGFloat = 10

    @State private var scrollState = ScrollState()

    // Row: 1 jika ≤4 buku, 2 jika 5-8 buku, 3 jika ≥9 buku
    private var actualRowCount: Int {
        switch books.count {
        case 0 ... 4: 1
        case 5 ... 8: 2
        default: 3
        }
    }

    private var contentHeight: CGFloat {
        guard actualRowCount > 0 else { return 0 }
        return rows.reduce(0) { $0 + cardHeight($1) } + CGFloat(actualRowCount - 1) * cardSpacing
    }

    /// Bagi books ke dalam row secara interleaved
    /// book ke-0 → row 0, book ke-1 → row 1, dst
    private var rows: [[BooksData]] {
        guard actualRowCount > 0 else { return [] }
        var result: [[BooksData]] = Array(repeating: [], count: actualRowCount)
        for (index, book) in books.enumerated() {
            result[index % actualRowCount].append(book)
        }
        return result
    }

    private var isRTL: Bool {
        layoutDirection == .rightToLeft
    }

    var body: some View {
        VStack(spacing: cardSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, rowBooks in
                SyncedScrollRow(
                    rowIndex: rowIndex,
                    rowBooks: rowBooks,
                    viewModel: viewModel,
                    scrollState: scrollState,
                    cardHeight: cardHeight(rowBooks),
                    cardSpacing: cardSpacing,
                    navigationManager: navigationManager,
                    isRTL: isRTL
                )
                .id(rowBooks.hashValue)
            }
        }
        .frame(height: contentHeight)
    }
}

// MARK: - Synced Scroll Row

struct SyncedScrollRow: View {
    let rowIndex: Int
    let rowBooks: [BooksData]
    var viewModel: HistoryViewModel
    var scrollState: ScrollState
    let cardHeight: CGFloat
    let cardSpacing: CGFloat
    let navigationManager: iOSNavigationManager
    var isRTL: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.nativeHistoryRecordScope) private var nativeRecordScope
    @State private var nativeRecordScroll = MaayanotNativeHistoryScrollOwner()

    var body: some View {
        SyncedUIScrollView(
            rowIndex: rowIndex,
            scrollState: scrollState,
            isRTL: isRTL,
            nativeRecordScroll: nativeRecordScroll
        ) {
            HStack(spacing: cardSpacing) {
                ForEach(rowBooks, id: \.id) { book in
                    BookCard(
                        book: book,
                        cardHeight: cardHeight,
                        isFavorite: viewModel.isFavorite(book),
                        viewModel: viewModel,
                        historySection: true
                    ) {
                        let lastId = viewModel.entriesByBookId[book.id]?.lastContentId
                        navigationManager.openBook(book, options: OpenBookOptions(contentId: lastId))
                    }
                    .frame(maxWidth: HistoryBookCardSize.maxWidth(typeSize))
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.nativeHistoryRecordScope, nativeRecordScope)
            .environment(\.nativeHistoryScrollOwner, nativeRecordScroll)
            .environment(navigationManager)
        }
        .frame(height: cardHeight)
    }
}

// MARK: - UIScrollView wrapper dengan offset sync

struct SyncedUIScrollView<Content: View>: UIViewRepresentable {
    let rowIndex: Int
    var scrollState: ScrollState
    var isRTL: Bool
    var nativeRecordScroll: MaayanotNativeHistoryScrollOwner?
    @ViewBuilder let content: Content

    func makeCoordinator() -> Coordinator {
        Coordinator(rowIndex: rowIndex, scrollState: scrollState, isRTL: isRTL)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.delegate = context.coordinator
        scrollView.clipsToBounds = false

        let hosted = UIHostingController(rootView: content)
        hosted.view.backgroundColor = .clear
        hosted.view.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(hosted.view)

        NSLayoutConstraint.activate([
            hosted.view.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            hosted.view.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            hosted.view.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            hosted.view.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            hosted.view.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            // A row shorter than the screen still starts at the reading edge.
            hosted.view.widthAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.widthAnchor),
        ])

        context.coordinator.hostedController = hosted
        context.coordinator.scrollView = scrollView
        context.coordinator.nativeRecordScroll = nativeRecordScroll
        context.coordinator.attachNativeRecordScroll()

        if isRTL {
            DispatchQueue.main.async {
                let maxOffset = max(0, scrollView.contentSize.width - scrollView.bounds.width)
                scrollView.contentOffset = CGPoint(x: maxOffset, y: 0)
            }
        }
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.hostedController?.rootView = content
        context.coordinator.scrollState = scrollState
        context.coordinator.isRTL = isRTL
        context.coordinator.nativeRecordScroll = nativeRecordScroll
        context.coordinator.attachNativeRecordScroll()

        // Sync offset dari row lain
        guard scrollState.lastScrollingRow != rowIndex else { return }

        let maxOffset = max(0, scrollView.contentSize.width - scrollView.bounds.width)

        // Hapus min(..., 1.0) — biarkan normalizedOffset bisa < 0 atau > 1 saat bounce
        let targetOffset = scrollState.normalizedOffset * maxOffset

        let rtlOffset = isRTL ? maxOffset - targetOffset : targetOffset

        if abs(scrollView.contentOffset.x - rtlOffset) > 0.5 {
            scrollView.setContentOffset(CGPoint(x: rtlOffset, y: 0), animated: false)
        }
    }

    static func dismantleUIView(_ scrollView: UIScrollView, coordinator: Coordinator) {
        coordinator.nativeRecordScroll?.detach(scrollView)
    }

    class Coordinator: NSObject, UIScrollViewDelegate {
        let rowIndex: Int
        var scrollState: ScrollState
        var isRTL: Bool
        weak var scrollView: UIScrollView?
        var hostedController: UIHostingController<Content>?
        var nativeRecordScroll: MaayanotNativeHistoryScrollOwner?

        func attachNativeRecordScroll() {
            guard let scrollView, let content = hostedController?.view else { return }
            nativeRecordScroll?.attach(scrollView: scrollView, contentView: content) { [weak self, weak scrollView] rect in
                guard let self, let scrollView, self.scrollView === scrollView else { return }
                self.scrollState.lastScrollingRow = self.rowIndex
                scrollView.scrollRectToVisible(rect, animated: false)
            }
        }

        init(rowIndex: Int, scrollState: ScrollState, isRTL: Bool) {
            self.rowIndex = rowIndex
            self.scrollState = scrollState
            self.isRTL = isRTL
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            scrollState.lastScrollingRow = rowIndex
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard scrollState.lastScrollingRow == rowIndex else { return }
            let maxOffset = max(0, scrollView.contentSize.width - scrollView.bounds.width)

            // Normalize offset: untuk RTL, flip offset sebelum disimpan
            let currentOffset = isRTL ? (maxOffset - scrollView.contentOffset.x) : scrollView.contentOffset.x
            scrollState.normalizedOffset = maxOffset > 0 ? currentOffset / maxOffset : 0
        }
    }
}

// MARK: - Favorite Card

struct BookCard: View {
    let book: BooksData
    let cardHeight: CGFloat
    let isFavorite: Bool
    var viewModel: HistoryViewModel
    let historySection: Bool
    let action: () -> Void

    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showPopover = false
    @State private var isDeleted = false
    @Environment(\.nativeHistoryRecordScope) private var nativeRecordScope
    @Environment(\.nativeHistoryScrollOwner) private var nativeRecordScroll
    private var nativePopover: Binding<Bool> {
        MaayanotNativeHistoryRecordState.binding($showPopover, scope: nativeRecordScope)
    }
    private var nativeDeletion: Binding<Bool> {
        MaayanotNativeHistoryRecordState.binding($isDeleted, scope: nativeRecordScope)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(book.book)
                    .font(book.book.containsArabicCharacters ? ReaderViewModel.kfgqpcList : .headline)
                    .foregroundColor(.primary)
                    .lineLimit(HistoryBookCardSize.nameLines(typeSize) == 1 ? 1 : nil)
                    .multilineTextAlignment(.leading)

                if !historySection {
                    Spacer()
                }

                Button(action: {
                    viewModel.toggleFavorite(book)
                }) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .foregroundColor(isFavorite ? .yellow : .gray)
                }
                .accessibilityLabel(isFavorite ? String(localized: "Remove Favorite") : String(localized: "Add Favorite"))
                .help(isFavorite ? String(localized: "Remove Favorite") : String(localized: "Add Favorite"))
                .buttonStyle(.plain)
            }
            .environment(\.layoutDirection, .rightToLeft)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(height: cardHeight)
            .clipShape(Rectangle())
            .onLongPressGesture(minimumDuration: 0.5) {
                let impact = UIImpactFeedbackGenerator(style: .medium)
                impact.impactOccurred()
                nativePopover.wrappedValue = true
            }
            .popover(isPresented: nativePopover, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        nativePopover.wrappedValue = false
                        navigationManager.selectedBookForInfo = book
                    } label: {
                        BookInfoLabel()
                            .foregroundColor(.primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)

                    if historySection {
                        Divider()

                        Button(role: .destructive) {
                            nativeDeletion.wrappedValue = true
                            nativePopover.wrappedValue = false
                        } label: {
                            Label("Remove from History", systemImage: "clock.badge.xmark")
                                .foregroundColor(.red)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .presentationCompactAdaptation(.popover)
                .onDisappear {
                    if isDeleted {
                        viewModel.removeHistory(for: book)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 30)
                    .fill(Color.appCellBackground)
                    .shadow(color: Color.black.opacity(0.03), radius: 4, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30)
                    .stroke(Color(.secondarySystemFill), lineWidth: 0.3)
            )
        }
        .padding(
            .horizontal, MaayanotApp.isIpad ? 0 : historySection ? 0 : 2
        )
        .buttonStyle(.plain)
        .accessibilityIdentifier(MaayanotNativeHistoryRecords.accessibilityID(
            book: book, kind: historySection ? .history : .favorite, model: viewModel))
        .background(MaayanotNativeHistoryRecordWitness(scope: nativeRecordScope,
            kind: historySection ? .history : .favorite, book: book,
            scroll: nativeRecordScroll, blocked: showPopover || isDeleted))
    }
}

extension BooksData {
    convenience init(id: Int, book: String) {
        self.init(id: id, book: book, archive: 1, muallif: 1)
    }
}

#Preview {
    let mockBooks = [
        BooksData(id: 1, book: "صحيح البخاري (Sahih Al-Bukhari)"),
        BooksData(id: 2, book: "صحيح مسلم (Sahih Muslim)"),
        BooksData(id: 3, book: "سنن التِّرْمِذِي (Sunan At-Tirmidhi)"),
        BooksData(id: 4, book: "سنen أَبِي دَاوُدَ (Sunan Abi Dawud)"),
        BooksData(id: 5, book: "موطأ الإمام مالك (Al-Muwatta)"),
        BooksData(id: 6, book: "رياض الصالحين (Riyad As-Salihin)"),
        BooksData(id: 7, book: "تفسير الجلالين (Tafsir Al-Jalalayn)"),
        BooksData(id: 8, book: "العقيدة الواسطية (Al-Aqidah Al-Wasitiyyah)"),
        BooksData(id: 9, book: "بلوغ المرام (Bulugh Al-Maram)")
    ]

    let mockViewModel = HistoryViewModel.shared
    let mockNavManager = iOSNavigationManager()

    NavigationStack {
        VStack(alignment: .leading) {
            Text("Kitab Favorit")
                .font(.headline)
                .padding(.horizontal)
                .padding(.top)

            HistoryHorizontalGrid(books: mockBooks, viewModel: mockViewModel)

            Spacer()
        }
        .background(Color(.systemGroupedBackground))
        .environment(mockNavManager)
    }
}
