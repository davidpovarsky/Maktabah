import SwiftUI

#if !MAKTABAH_EXTENSION
struct SearchResultGroup: Identifiable {
    let id: String
    var versions: [SearchResultItem]

    var primaryItem: SearchResultItem {
        versions.first(where: { $0.resultLanguage == "he" || $0.resultLanguage == nil })
            ?? versions[0]
    }
}

/// All loaded passages of one work, in provider order.
struct SearchResultBookSection: Identifiable {
    /// A book with more places than this shows the first `foldedCount`, so a
    /// single extra place is never hidden alone.
    static let foldingThreshold = 4
    static let foldedCount = 3

    let id: String
    let title: String
    let usesLegacyStore: Bool
    let groups: [SearchResultGroup]

    func isFolded(_ unfolded: Set<String>) -> Bool {
        !id.isEmpty && groups.count > Self.foldingThreshold && !unfolded.contains(id)
    }

    func visibleGroups(_ unfolded: Set<String>) -> ArraySlice<SearchResultGroup> {
        isFolded(unfolded) ? groups.prefix(Self.foldedCount) : groups[...]
    }
}

/// The books of the current results. They are computed when the results change,
/// not each time a row opens.
@MainActor
final class SearchResultSectionCache {
    private var results: [SearchResultItem] = []
    private var showsBookTitle: Bool?
    private(set) var groups: [SearchResultGroup] = []
    private(set) var sections: [SearchResultBookSection] = []
    /// What each place has loaded; kept for the places still in the results.
    let states = SearchResultPlaceStates()

    func update(_ results: [SearchResultItem], showsBookTitle: Bool) -> [SearchResultBookSection] {
        // Holding the array keeps its storage alive, so equal storage means equal results.
        let isSame = self.showsBookTitle == showsBookTitle && self.results.count == results.count
            && self.results.withUnsafeBufferPointer { old in
                results.withUnsafeBufferPointer { $0.baseAddress == old.baseAddress }
            }
        guard !isSame else { return sections }
        self.results = results
        self.showsBookTitle = showsBookTitle
        groups = Self.grouped(results)
        sections = Self.books(of: groups, showsBookTitle: showsBookTitle)
        states.keep(only: Set(groups.map(\.id)))
        return sections
    }

    private static func grouped(_ results: [SearchResultItem]) -> [SearchResultGroup] {
        var groups: [SearchResultGroup] = []
        var indexByKey: [String: Int] = [:]

        for item in results {
            let key = canonicalKey(for: item)
            if let idx = indexByKey[key] {
                if !groups[idx].versions.contains(where: { $0.stableID == item.stableID }) {
                    groups[idx].versions.append(item)
                }
            } else {
                indexByKey[key] = groups.count
                groups.append(SearchResultGroup(id: key, versions: [item]))
            }
        }
        return groups
    }

    private static func canonicalKey(for item: SearchResultItem) -> String {
        if let locator = item.backendLocator {
            return locator.persistenceKey
        }
        return "\(item.archive):\(item.tableName):\(item.bookId):\(item.part):\(item.page)"
    }

    /// Books appear in order of their first hit and keep the provider's order
    /// inside each book, so a ranked page is never re-sorted here.
    private static func books(of groups: [SearchResultGroup], showsBookTitle: Bool) -> [SearchResultBookSection] {
        guard showsBookTitle else {
            return groups.isEmpty ? [] : [SearchResultBookSection(id: "", title: "", usesLegacyStore: false, groups: groups)]
        }
        return groups.groupedPreservingOrder { $0.versions[0].bookGroupKey }.map { key, elements in
            let first = elements[0].versions[0]
            return SearchResultBookSection(
                id: key, title: first.bookTitle, usesLegacyStore: first.usesLegacyStore, groups: elements)
        }
    }
}

struct SearchResultsListView: View {
    var results: [SearchResultItem] = []
    /// Results of several books are shown as one card per book.
    /// `false` keeps one untitled card, for a search inside a single book.
    var showsBookTitle: Bool = true
    var isLoadingMore: Bool = false
    var hasMore: Bool = false
    var automaticallyLoadsMore: Bool = true
    var nativeContinuation: MaayanotNativeSearchContinuationSource? = nil
    /// Registers each row as the place a book zooms out of.
    var zoom: MaayanotReaderZoom? = nil
    var onLoadMore: (() -> Void)? = nil
    var onSearchInBook: ((SearchResultItem) -> Void)? = nil
    var query: String = ""
    var mode: SearchMode = .phrase
    var nearDistance: Int = 10
    let onSelect: (SearchResultItem) -> Void
    /// Opens and names the tapped row, for a screen that zooms the book out of it.
    var onOpenRow: ((SearchResultItem, String) -> Void)? = nil
    var onDelete: ((SearchResultItem) -> Void)? = nil
    /// Removes a whole row or book in one update; falls back to `onDelete` per item.
    var onDeleteItems: (([SearchResultItem]) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    @State private var listWidth: CGFloat = 375
    @State private var expandedResultIDs: Set<String> = []
    @State private var selectedVersionIndex: [String: Int] = [:]
    @State private var unfoldedBookIDs: Set<String> = []
    @State private var cache = SearchResultSectionCache()
    /// Not private, so that a test can open a place.
    @State var actions = SearchResultCardActions()
    @State private var rowFrames = SearchRowFrames()
    /// Rows on screen when the last page was requested without a tap.
    @State private var automaticPageRowCount: Int?
    @State private var showsPagingRow = false

    private var canDelete: Bool { onDelete != nil || onDeleteItems != nil }
    private var text: StudyWorkspaceText { .appLanguage }
    private var motion: Animation? { reduceMotion ? nil : SearchCardMotion.toggle }

    var body: some View {
        let sections = cache.update(results, showsBookTitle: showsBookTitle)
        let keywords = FtsQueryParser.extractKeywords(query: query, mode: mode)
        let _ = updateActions(keywords: keywords)
        let rowCount = sections.reduce(0) { $0 + $1.visibleGroups(unfoldedBookIDs).count }
        ScrollViewReader { proxy in
            List {
                ForEach(sections) { section in
                    Section {
                        if showsBookTitle { bookTitle(section, keywords: keywords) }
                        let shown = section.visibleGroups(unfoldedBookIDs)
                        ForEach(shown) { group in
                            placeRows(group, bookTitle: section.title, keywords: keywords,
                                      startsCard: !showsBookTitle && group.id == shown.first?.id,
                                      endsCard: group.id == shown.last?.id && !section.isFolded(unfoldedBookIDs))
                        }
                        if section.isFolded(unfoldedBookIDs) { unfoldRow(section) }
                    }
                }
                pagingSection(rowCount: rowCount)
            }
            .searchCardList()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rowFrames.list = $0 }
            .background {
                if let nativeContinuation {
                    MaayanotSearchContinuationListAdapter.host(source: nativeContinuation,
                        results: results, groups: cache.groups,
                        selected: $selectedVersionIndex, expanded: $expandedResultIDs,
                        unfold: { unfoldBook(containing: $0, in: sections) }, proxy: proxy)
                }
            }
            .onChange(of: isLoadingMore) { _, isLoading in
                if !isLoading, showsPagingRow { loadNextPageAutomatically(rowCount: rowCount) }
            }
        }
    }

    // MARK: Book

    private func bookTitle(_ section: SearchResultBookSection, keywords: [String]) -> some View {
        let name = Text(section.title)
            .font(section.usesLegacyStore
                ? Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18) : .headline)
            .foregroundStyle(.primary)
            .lineLimit(2)
        let count = section.groups.count > 1
            ? Text(text("\(section.groups.count) places", "\(section.groups.count) מקומות"))
                .font(.subheadline)
                .foregroundStyle(Color.primary.opacity(0.7))
            : nil
        let title = Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) { name; count }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    name
                    Spacer(minLength: 0)
                    count?.fixedSize()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
        // A lower row gets smaller corners than the card's bottom. The room this adds to a one-line title is
        // shared above and below it; a taller title keeps its height.
        .frame(minHeight: SearchCardFoundBackground.minimumEndRowHeight)
        .contentShape(Rectangle())
        return Group {
            if section.groups.count == 1, let only = section.groups.first {
                // One place: its name belongs to it, with the same menu and preview.
                title.modifier(SearchResultPlaceMenu(
                    place: place(only, bookTitle: section.title, keywords: keywords, startsCard: false),
                    state: cache.states.state(for: only.id), actions: actions))
            } else {
                title.contextMenu {
                    if canDelete {
                        Button(String(localized: "Delete Book Results", defaultValue: "מחק את תוצאות הספר"),
                               systemImage: "trash", role: .destructive) {
                            delete(section.groups)
                        }
                    }
                }
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.appCellBackground)
        .listRowSeparator(.hidden)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("search-result-book-\(section.id)")
    }

    private func unfoldRow(_ section: SearchResultBookSection) -> some View {
        let hidden = section.groups.count - SearchResultBookSection.foldedCount
        return Button {
            nativeContinuation?.originalPresentationWillChange()
            withAnimation(motion) { _ = unfoldedBookIDs.insert(section.id) }
        } label: {
            Label(text("\(hidden) more places in this book", "עוד \(hidden) מקומות בספר"), systemImage: "chevron.down")
                .font(.subheadline)
                .foregroundStyle(SearchCardTint())
                .padding(.horizontal, 16)
                // The card's last row: a lower one gets smaller corners than the card's top.
                .frame(maxWidth: .infinity, minHeight: SearchCardFoundBackground.minimumEndRowHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.appCellBackground)
        .modifier(SearchCardSeparator())
        .accessibilityIdentifier("search-result-unfold-\(section.id)")
    }

    private func unfoldBook(containing groupID: String, in sections: [SearchResultBookSection]) {
        guard let section = sections.first(where: { $0.groups.contains { $0.id == groupID } }),
              section.isFolded(unfoldedBookIDs) else { return }
        unfoldedBookIDs.insert(section.id)
    }

    // MARK: Row

    /// About as many characters as fill the folded found line: three lines of
    /// body text across the card (five at the largest text sizes). The line
    /// has no line limit, so a short guess only makes it shorter.
    private var charactersShown: Int {
        let width = min(720, max(200, listWidth - 64))
        let perLine = max(16, Int(width / (bodySize * 0.5)))
        return perLine * (typeSize.isAccessibilitySize ? 5 : 3)
    }

    private func place(_ group: SearchResultGroup, bookTitle: String, keywords: [String],
                       startsCard: Bool) -> SearchResultPlace {
        let activeIdx = selectedVersionIndex[group.id] ?? 0
        return SearchResultPlace(
            group: group, item: group.versions.indices.contains(activeIdx) ? group.versions[activeIdx] : group.primaryItem,
            versionIndex: activeIdx, isExpanded: expandedResultIDs.contains(group.id),
            bookTitle: showsBookTitle ? bookTitle : "", keywords: keywords, mode: mode, nearDistance: nearDistance,
            canDelete: canDelete, canSearchInBook: onSearchInBook != nil, charactersShown: charactersShown,
            startsCard: startsCard)
    }

    /// The rows of one place (`SearchResultPlacePart`), in one card.
    @ViewBuilder
    private func placeRows(_ group: SearchResultGroup, bookTitle: String, keywords: [String],
                           startsCard: Bool, endsCard: Bool) -> some View {
        let place = self.place(group, bookTitle: bookTitle, keywords: keywords, startsCard: startsCard)
        let item = place.item
        let isExpanded = place.isExpanded
        let state = cache.states.state(for: group.id)
        ForEach(SearchResultPlacePart.allCases, id: \.self) { part in
            SearchResultPlaceRow(place: place, part: part, state: state, actions: actions)
                .equatable()
                // UIKit does not measure a section's last row again while it has no height, so it never opened
                // before a scroll. Any height above none, which is drawn as one pixel, is enough.
                .frame(minHeight: part == .below && endsCard ? SearchCardGrowth.lastRowHeight : nil, alignment: .top)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                    rowFrames.parts[group.id, default: [:]][part] = $0
                    if part == .below {
                        let height = min($0.height, SearchCardFoundBackground.cornerRadius)
                        if state.heightBelow != height { state.heightBelow = height }
                    }
                }
                .background {
                    if part == .found, let nativeContinuation {
                        MaayanotSearchContinuationRowHost(source: nativeContinuation,
                            identity: try? MaayanotSearchContinuationIdentity.bytes(item),
                            group: group.id, expanded: isExpanded)
                    }
                }
                .accessibilityElement(children: .contain)
                .swipeActions(edge: .leading) {
                    Button(String(localized: "Copy", defaultValue: "העתק"), systemImage: "doc.on.doc") {
                        actions.copy(item)
                    }
                    .tint(Color(uiColor: .header))
                }
                .swipeActions(edge: .trailing) {
                    if canDelete {
                        Button(String(localized: "Delete", defaultValue: "מחק"), systemImage: "trash", role: .destructive) {
                            delete([group])
                        }
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Group {
                    if part == .found {
                        SearchCardFoundBackground(endsCard: endsCard, state: state)
                    } else if part == .below {
                        SearchCardBelowBackground(state: state)
                    } else {
                        Color.appCellBackground
                    }
                })
                // One line between places, under the last row of each; none
                // between the rows of one place.
                // The line needs both rows to allow it, so the head keeps its top edge.
                .listRowSeparator(.hidden, edges: part == .head ? .bottom : part == .below ? .top : .all)
                .modifier(SearchCardSeparator())
                // The top of the place, where the list scrolls to it.
                .id(part == .head ? group.id : "\(group.id)#\(part)")
        }
    }

    // MARK: Paging

    @ViewBuilder
    private func pagingSection(rowCount: Int) -> some View {
        if isLoadingMore || hasMore {
            Section {
                Group {
                    if isLoadingMore {
                        SearchPlaceholderCard(title: 0.28, lines: [0.96, 0.58])
                            .transition(.opacity)
                    } else {
                        Button(action: { onLoadMore?() }) {
                            Label {
                                Text("Load more results", comment: "Load more search results button")
                            } icon: {
                                Image(systemName: "ellipsis.circle")
                            }
                                .font(.subheadline)
                                .foregroundStyle(SearchCardTint())
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(isLoadingMore ? Color.appCellBackground : .clear)
                .listRowSeparator(.hidden)
                .onAppear {
                    showsPagingRow = true
                    loadNextPageAutomatically(rowCount: rowCount)
                }
                .onDisappear {
                    showsPagingRow = false
                    // Scrolling back to the end may ask for one more page.
                    if !isLoadingMore { automaticPageRowCount = nil }
                }
            }
        }
    }

    /// One page each time the end is reached. A page that adds only hidden
    /// places leaves the row count unchanged and does not start another.
    private func loadNextPageAutomatically(rowCount: Int) {
        guard automaticallyLoadsMore, nativeContinuation?.permitsOriginalAutomaticPaging != false,
              hasMore, !isLoadingMore, automaticPageRowCount != rowCount else { return }
        automaticPageRowCount = rowCount
        onLoadMore?()
    }

    // MARK: Actions

    private func updateActions(keywords: [String]) {
        actions.open = { item, group in
            guard let onOpenRow else { return onSelect(item) }
            zoom?.place(SearchResultZoom.source(group.id)) { [rowFrames] in rowFrames.windowFrame(of: group.id) }
            onOpenRow(item, SearchResultZoom.source(group.id))
        }
        actions.toggle = { group in
            nativeContinuation?.originalPresentationWillChange()
            // Animated again: a place opens by growing its rows above and below
            // the found line, whose own row never changes (SearchResultPlacePart).
            // Reduce Motion opens it at once.
            withAnimation(motion) {
                if expandedResultIDs.remove(group.id) == nil {
                    expandedResultIDs.insert(group.id)
                }
            }
        }
        actions.selectVersion = { index, group in
            nativeContinuation?.originalPresentationWillChange()
            withAnimation(motion) { selectedVersionIndex[group.id] = index }
        }
        actions.copy = { resolvedForCopy($0, keywords: keywords).copyToClipboard() }
        actions.copyText = {
            UIPasteboard.general.string = resolvedForCopy($0, keywords: keywords).attributedText.string
        }
        actions.searchInBook = onSearchInBook
        actions.delete = canDelete ? { delete($0) } : nil
    }

    private func resolvedForCopy(_ item: SearchResultItem, keywords: [String]) -> SearchResultItem {
        item.resolvedForCopy(keywords: keywords, mode: mode, nearDistance: nearDistance)
    }

    /// A row stands for every version of its passage, so all of them go together.
    private func delete(_ groups: [SearchResultGroup]) {
        nativeContinuation?.originalPresentationWillChange()
        for group in groups {
            expandedResultIDs.remove(group.id)
            selectedVersionIndex[group.id] = nil
        }
        let items = groups.flatMap(\.versions)
        if let onDeleteItems {
            onDeleteItems(items)
        } else if let onDelete {
            items.forEach(onDelete)
        }
    }
}

/// Where the rows of each place are, kept without redrawing the list.
@MainActor
final class SearchRowFrames {
    /// The list in the window, as are its rows. Measured from the list's corner they came out lower by the
    /// height of what stands above it, and the book opened from, and closed onto, a card further down.
    var list: CGRect = .zero
    var parts: [String: [SearchResultPlacePart: CGRect]] = [:]

    /// The whole place: its rows together.
    func frame(of id: String) -> CGRect? {
        parts[id]?.values.reduce(nil as CGRect?) { $0?.union($1) ?? $1 }
    }

    /// The same in the window, or nil when the place is not on screen.
    func windowFrame(of id: String) -> CGRect? {
        // A recycled row keeps the frame it had, and after a rotation that no longer fits the list, whose rows
        // stand in its middle.
        guard let row = frame(of: id), abs(row.midX - list.midX) < 2, row.maxY > list.minY, row.minY < list.maxY else { return nil }
        return row
    }
}

/// Names the place a book zooms out of and closes back onto. Its frame is taken
/// at the tap: the list's recycled cells may be gone when the book closes.
enum SearchResultZoom {
    /// Prefixed, so a row never shares an identifier with a library shelf.
    static func source(_ id: String) -> String { "search-\(id)" }
    static func isResult(_ source: String?) -> Bool { source?.hasPrefix("search-") == true }
}

/// The system separator, inset by the text margin on both sides.
private struct SearchCardSeparator: ViewModifier {
    func body(content: Content) -> some View {
        content
            .alignmentGuide(.listRowSeparatorLeading) { _ in 16 }
            .alignmentGuide(.listRowSeparatorTrailing) { $0.width - 16 }
    }
}

extension SearchResultSnippetProvider {
    static var original: Self {
        Self(
            requestID: { item, keywords, mode, distance in
                AnyHashable(SearchHitResolver.shared.requestID(
                    for: item, keywords: keywords, mode: mode, nearDistance: distance))
            },
            cached: { item, keywords, mode, distance in
                SearchHitResolver.shared.cachedHit(
                    for: item, keywords: keywords, mode: mode, nearDistance: distance)
            },
            resolve: { item, keywords, mode, distance in
                await SearchHitResolver.shared.resolveHit(
                    for: item, keywords: keywords, mode: mode, nearDistance: distance)
            }
        )
    }
}
#endif

/// Original-engine snippet and chapter loading. The app retains its existing query-bound
/// request identity and cache; resolved extension hits need no app singleton.
@MainActor
struct SearchResultSnippetProvider {
    let requestID: (SearchResultItem, [String], SearchMode, Int) -> AnyHashable
    let cached: (SearchResultItem, [String], SearchMode, Int) -> CachedSearchHit?
    let resolve: (SearchResultItem, [String], SearchMode, Int) async -> CachedSearchHit?
}

// MARK: - SearchResultRow

struct SearchResultRow: View {
    let item: SearchResultItem
    var showsBookTitle: Bool = true
    var isExpanded: Bool = false
    var versionCount: Int = 1
    var selectedVersionIndex: Binding<Int>? = nil
    var versions: [SearchResultItem] = []
    var keywords: [String] = []
    var mode: SearchMode = .phrase
    var nearDistance: Int = 10
    var snippetProvider: SearchResultSnippetProvider? = nil
    var autoResolve: Bool = true
    var cachedHit: CachedSearchHit? = nil

    @State private var resolvedHit: CachedSearchHit?
    @State private var resolvedRequestID: AnyHashable?

    private var isHebrewBackend: Bool {
        item.archive == "Otzaria" || item.archive == "Sefaria" || item.archive == "Zayit" || item.backendLocator != nil
    }

    static func locationText(for item: SearchResultItem) -> String {
        if let locationDisplayText = item.locationDisplayText, !locationDisplayText.isEmpty {
            return locationDisplayText
        }
        let isHebrew = item.archive == "Otzaria" || item.archive == "Sefaria" || item.archive == "Zayit" || item.backendLocator != nil
        if isHebrew {
            var parts: [String] = []
            if item.part > 0 {
                parts.append(String(format: NSLocalizedString("search.result.volume", value: "כרך %d", comment: ""), item.part))
            }
            if item.page > 0 {
                parts.append(String(format: NSLocalizedString("search.result.page", value: "עמ' %d", comment: ""), item.page))
            }
            return parts.joined(separator: " • ")
        } else {
            if item.page <= 0 && item.part <= 0 {
                return ""
            }
            return "\(String(localized: "Page")): \(item.page)".convertToArabicDigits() +
                " -" + "\(String(localized: "Part")): \(item.part)".convertToArabicDigits()
        }
    }

    private var locationText: String {
        Self.locationText(for: item)
    }

    var body: some View {
        #if MAKTABAH_EXTENSION
        let resolver = snippetProvider
        #else
        let resolver: SearchResultSnippetProvider? = snippetProvider ?? .original
        #endif
        let requestID = resolver?.requestID(item, keywords, mode, nearDistance)
        let currentHit = resolvedRequestID == requestID ? resolvedHit : nil
        let hit = cachedHit ?? currentHit ?? resolver?.cached(item, keywords, mode, nearDistance)
        let snippet = item.hasResolvedSnippet ? item.attributedText : hit?.snippet
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if showsBookTitle {
                    Text(item.bookTitle)
                        .font(isHebrewBackend ? .headline : Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18))
                        .foregroundColor(Color.accentColor)
                }

                if let chapterTitle = item.chapterTitle ?? hit?.chapterTitle, chapterTitle != "-" {
                    Text(chapterTitle)
                        .font(Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18))
                        .foregroundStyle(.secondary)
                }

                if !locationText.isEmpty {
                    Text(locationText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                if let versionTitle = item.versionTitle, !versionTitle.isEmpty {
                    Text(versionTitle)
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.12))
                        .clipShape(Capsule())
                        .foregroundColor(.secondary)
                }

                Spacer()

                if versionCount > 1, let selectedVersionIndex, !versions.isEmpty {
                    Menu {
                        ForEach(Array(versions.enumerated()), id: \.offset) { idx, ver in
                            Button {
                                selectedVersionIndex.wrappedValue = idx
                            } label: {
                                HStack {
                                    Text(ver.versionTitle ?? ver.resultLanguage?.uppercased() ?? "v\(idx + 1)")
                                    if selectedVersionIndex.wrappedValue == idx {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                            .accessibilityIdentifier("search-result-version-\(ver.stableID)")
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(item.resultLanguage?.uppercased() ?? "\(versionCount)v")
                                .font(.caption2.bold())
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .foregroundColor(Color.accentColor)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("search-result-versions-\(item.backendLocator?.persistenceKey ?? item.stableID)")
                    .accessibilityValue("\(versionCount)")
                }
            }
            .lineLimit(1)
            .multilineTextAlignment(.leading)

            if let snippet {
                if !isExpanded {
                    Text(AttributedString(snippet))
                        .font(isHebrewBackend || !snippet.string.containsArabicCharacters ? .body : Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 16))
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottomTrailing) {
                            if let hit, hit.remainingCount > 0 {
                                Self.remainingBadge(hit.remainingCount)
                            }
                        }
                }
            } else {
                Text("...")
                    .font(isHebrewBackend ? .body : Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 16))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: requestID) {
            resolvedHit = nil
            resolvedRequestID = nil
            guard autoResolve, let resolver, let requestID, !item.hasResolvedSnippet, !keywords.isEmpty else { return }
            do {
                try await Task.sleep(for: .seconds(0.05))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            if let resolved = await resolver.resolve(item, keywords, mode, nearDistance) {
                guard !Task.isCancelled,
                      resolver.requestID(item, keywords, mode, nearDistance) == requestID else { return }
                resolvedRequestID = requestID
                resolvedHit = resolved
            }
        }
    }

    /// Matches of the query in this passage beyond those the snippet shows.
    static func remainingBadge(_ count: Int) -> some View {
        Text("+ " + String(count).convertToArabicDigits())
            .font(.caption)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.appCellBackground)
            .foregroundColor(.primary)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primary.opacity(0.3), lineWidth: 1)
            )
    }
}


#if !MAKTABAH_EXTENSION
/// A line of the expanded result: the one that was found, or one beside it.
@MainActor
struct SearchPreviewSegment: Identifiable {
    struct Line {
        let text: AttributedString
        let isRTL: Bool
        /// The found words are shown also when the reader hides this language.
        let hasMarks: Bool
    }

    nonisolated let id: String
    let primary: Line?
    let translation: Line?
    let isMatch: Bool

    /// The found line with two lines on each side. A page kept as one long
    /// line is cut around the place that the folded card shows (SearchFoundSpot).
    static func around(_ locator: TextLocator, in segments: [LibraryTextSegment], terms: [String],
                       passage: String? = nil, searched: [String] = []) -> [Self] {
        let lines = segments.map { segment in
            (id: segment.locator.persistenceKey, locator: segment.locator, primary: segment.primaryText.readerPlainText,
             translation: segment.translation?.readerPlainText ?? "")
        }.filter { !$0.primary.isEmpty || !$0.translation.isEmpty }
        guard !lines.isEmpty else { return [] }
        let found = position(of: locator, in: lines.map(\.locator))
            ?? lines.firstIndex { !ranges(of: terms, in: $0.primary).isEmpty || !ranges(of: terms, in: $0.translation).isEmpty }
        let center = found ?? 0
        return (max(0, center - 2)...min(lines.count - 1, center + 2)).map { index in
            let isMatch = index == found
            @MainActor func line(_ text: String) -> Line? {
                guard !text.isEmpty else { return nil }
                return Line(text: excerpt(text, marking: isMatch ? terms : [], endsAtMatch: index < center,
                                          passage: passage, searched: searched),
                            isRTL: text.isParagraphRTL, hasMarks: isMatch && !ranges(of: terms, in: text).isEmpty)
            }
            return Self(id: lines[index].id, primary: line(lines[index].primary),
                        translation: line(lines[index].translation), isMatch: isMatch)
        }
    }

    private static func position(of locator: TextLocator, in lines: [TextLocator]) -> Int? {
        if let exact = lines.firstIndex(of: locator) { return exact }
        guard locator.backend != .otzaria, case .canonicalRef(let ref) = locator.position else { return nil }
        return LibraryCanonicalAddress.index(of: ref, in: lines.map(\.position.description))
    }

    private static func ranges(of terms: [String], in text: String) -> [NSRange] {
        guard !terms.isEmpty, !text.isEmpty else { return [] }
        return NSMutableAttributedString(string: text).highlightSearchText(
            searchText: "", mode: nil, baseColor: .highlightText, highlightTerms: terms)
    }

    private static func excerpt(_ text: String, marking terms: [String], endsAtMatch: Bool,
                                passage: String?, searched: [String]) -> AttributedString {
        let limit = terms.isEmpty ? 260 : 900
        let source = text as NSString
        var window = NSRange(location: 0, length: source.length)
        let marks = ranges(of: terms, in: text).sorted { $0.location < $1.location }
        if source.length > limit {
            let found = terms.isEmpty ? nil : SearchFoundSpot.find(in: text, marks: marks, passage: passage, searched: searched)
            let start = terms.isEmpty
                ? (endsAtMatch ? source.length - limit : 0)
                : min(max(0, (found?.location ?? 0) - limit / 3), source.length - limit)
            window = source.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: limit))
        }
        var result = AttributedString()
        if window.location > 0 { result += AttributedString("… ") }
        var end = window.location
        for mark in marks where mark.location >= end && NSMaxRange(mark) <= NSMaxRange(window) {
            result += AttributedString(source.substring(with: NSRange(location: end, length: mark.location - end)))
            // The same mark as in the collapsed result.
            result += SearchMatchStyle.marked(source.substring(with: mark))
            end = NSMaxRange(mark)
        }
        result += AttributedString(source.substring(with: NSRange(location: end, length: NSMaxRange(window) - end)))
        if NSMaxRange(window) < source.length { result += AttributedString(" …") }
        return result
    }
}
#endif
