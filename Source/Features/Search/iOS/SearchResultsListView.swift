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

/// One displayed row together with its position in the displayed list.
struct SearchResultListRow: Identifiable {
    let group: SearchResultGroup
    let displayIndex: Int

    var id: String { group.id }
}

/// All loaded passages of one work, in provider order.
struct SearchResultBookSection: Identifiable {
    let id: String
    let title: String
    let usesLegacyStore: Bool
    let rows: [SearchResultListRow]
}

struct SearchResultsListView: View {
    var results: [SearchResultItem] = []
    /// Results of several books are grouped under one header per book.
    /// `false` keeps a flat list, for a search inside a single book.
    var showsBookTitle: Bool = true
    var isLoadingMore: Bool = false
    var hasMore: Bool = false
    var automaticallyLoadsMore: Bool = true
    var nativeContinuation: MaktabahNativeSearchContinuationSource? = nil
    var onLoadMore: (() -> Void)? = nil
    var onSearchInBook: ((SearchResultItem) -> Void)? = nil
    var query: String = ""
    var mode: SearchMode = .phrase
    var nearDistance: Int = 10
    let onSelect: (SearchResultItem) -> Void
    var onDelete: ((SearchResultItem) -> Void)? = nil
    /// Removes a whole row or book in one update; falls back to `onDelete` per item.
    var onDeleteItems: (([SearchResultItem]) -> Void)? = nil

    @State private var expandedResultIDs: Set<String> = []
    @State private var selectedVersionIndex: [String: Int] = [:]

    private var canDelete: Bool { onDelete != nil || onDeleteItems != nil }

    private var groupedResults: [SearchResultGroup] {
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

    private func canonicalKey(for item: SearchResultItem) -> String {
        if let locator = item.backendLocator {
            return locator.persistenceKey
        }
        return "\(item.archive):\(item.tableName):\(item.bookId):\(item.part):\(item.page)"
    }

    /// Books appear in order of their first hit and keep the provider's order
    /// inside each book, so a ranked page is never re-sorted here.
    private func bookSections(of groups: [SearchResultGroup]) -> [SearchResultBookSection] {
        guard showsBookTitle else {
            let rows = groups.enumerated().map { SearchResultListRow(group: $1, displayIndex: $0) }
            return rows.isEmpty ? [] : [SearchResultBookSection(id: "", title: "", usesLegacyStore: false, rows: rows)]
        }
        var nextIndex = 0
        return groups.groupedPreservingOrder { $0.versions[0].bookGroupKey }.map { key, elements in
            let rows = elements.map { group in
                defer { nextIndex += 1 }
                return SearchResultListRow(group: group, displayIndex: nextIndex)
            }
            let first = elements[0].versions[0]
            return SearchResultBookSection(
                id: key, title: first.bookTitle, usesLegacyStore: first.usesLegacyStore, rows: rows)
        }
    }

    var body: some View {
        let groups = groupedResults
        let sections = bookSections(of: groups)
        let keywords = FtsQueryParser.extractKeywords(query: query, mode: mode)
        ScrollViewReader { proxy in
            List {
                ForEach(sections) { section in
                    if showsBookTitle {
                        Section {
                            rowViews(section.rows, total: groups.count, keywords: keywords)
                        } header: {
                            bookHeader(section)
                        }
                    } else {
                        rowViews(section.rows, total: groups.count, keywords: keywords)
                    }
                }
                pagingRow
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .background {
                if let nativeContinuation {
                    MaktabahSearchContinuationListAdapter.host(source: nativeContinuation,
                        results: results, groups: groups,
                        selected: $selectedVersionIndex, expanded: $expandedResultIDs, proxy: proxy)
                }
            }
        }
    }

    // MARK: Book header

    private func bookHeader(_ section: SearchResultBookSection) -> some View {
        Text(section.title)
            .font(section.usesLegacyStore
                ? Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18) : .headline)
            .foregroundStyle(Color.accentColor)
            .textCase(nil)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(Color.appBackground)
            .contentShape(Rectangle())
            .contextMenu {
                if canDelete {
                    Button(String(localized: "Delete Book Results", defaultValue: "מחק את תוצאות הספר"),
                           systemImage: "trash", role: .destructive) {
                        delete(section.rows.map(\.group))
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("search-result-book-\(section.id)")
    }

    // MARK: Rows

    private func rowViews(_ rows: [SearchResultListRow], total: Int, keywords: [String]) -> some View {
        ForEach(rows) { row in
            resultRow(row.group, keywords: keywords)
                .onAppear {
                    if automaticallyLoadsMore, nativeContinuation?.permitsOriginalAutomaticPaging != false,
                       row.displayIndex == total - 5, hasMore, !isLoadingMore {
                        onLoadMore?()
                    }
                }
        }
    }

    private func resultRow(_ group: SearchResultGroup, keywords: [String]) -> some View {
        let activeIdx = selectedVersionIndex[group.id] ?? 0
        let item = group.versions.indices.contains(activeIdx) ? group.versions[activeIdx] : group.primaryItem
        let isExpanded = expandedResultIDs.contains(group.id)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                nativeContinuation?.originalPresentationWillChange()
                withAnimation(.snappy(duration: 0.28, extraBounce: 0)) {
                    if expandedResultIDs.remove(group.id) == nil {
                        expandedResultIDs.insert(group.id)
                    }
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    SearchResultRow(
                        item: item,
                        // The book's section header already names it.
                        showsBookTitle: false,
                        isExpanded: isExpanded,
                        versionCount: group.versions.count,
                        selectedVersionIndex: Binding(
                            get: { selectedVersionIndex[group.id] ?? 0 },
                            set: {
                                nativeContinuation?.originalPresentationWillChange()
                                selectedVersionIndex[group.id] = $0
                            }
                        ),
                        versions: group.versions,
                        keywords: keywords,
                        mode: mode,
                        nearDistance: nearDistance
                    )
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                // A plain button reacts only to drawn content: without this, taps on
                // the empty part of a short result (its centre too) do nothing.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Preview full search result"))
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("search-result-preview-toggle-\(item.stableID)")
            .background {
                if let nativeContinuation {
                    MaktabahSearchContinuationRowHost(source: nativeContinuation,
                        identity: try? MaktabahSearchContinuationIdentity.bytes(item),
                        group: group.id, expanded: isExpanded)
                }
            }

            if isExpanded {
                SearchResultContextPreview(item: resolvedForCopy(item, keywords: keywords), keywords: keywords) {
                    onSelect(item)
                }
                .id(item.stableID)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .contextMenu { rowMenu(item, group: group, keywords: keywords) }
        .swipeActions(edge: .leading) {
            Button(String(localized: "Copy", defaultValue: "העתק"), systemImage: "doc.on.doc") {
                resolvedForCopy(item, keywords: keywords).copyToClipboard()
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
        .listRowBackground(Color.appBackground)
        .listRowSeparator(.visible)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .id(group.id)
    }

    @ViewBuilder
    private func rowMenu(_ item: SearchResultItem, group: SearchResultGroup, keywords: [String]) -> some View {
        Button(String(localized: "Open", defaultValue: "פתח"), systemImage: "book") { onSelect(item) }
        Button(String(localized: "Copy", defaultValue: "העתק"), systemImage: "doc.on.doc") {
            UIPasteboard.general.string = resolvedForCopy(item, keywords: keywords).attributedText.string
        }
        Button(String(localized: "Copy with source", defaultValue: "העתק עם מקור"), systemImage: "text.quote") {
            UIPasteboard.general.string = resolvedForCopy(item, keywords: keywords).formatForClipboard()
        }
        if let onSearchInBook {
            Button(String(localized: "Search in this book", defaultValue: "חפש בספר זה"), systemImage: "magnifyingglass") {
                onSearchInBook(item)
            }
        }
        if canDelete {
            Button(String(localized: "Delete", defaultValue: "מחק"), systemImage: "trash", role: .destructive) {
                delete([group])
            }
        }
    }

    @ViewBuilder
    private var pagingRow: some View {
        if isLoadingMore {
            HStack {
                Spacer()
                ProgressView()
                    .padding(.vertical, 8)
                Spacer()
            }
            .listRowBackground(Color.appBackground)
            .listRowSeparator(.hidden)
        } else if hasMore {
            Button(action: { onLoadMore?() }) {
                HStack {
                    Spacer()
                    Text("Load more results", comment: "Load more search results button")
                        .font(.subheadline)
                        .foregroundStyle(Color.accentColor)
                        .padding(.vertical, 8)
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.appBackground)
            .listRowSeparator(.hidden)
        }
    }

    // MARK: Actions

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
                                remainingBadge(hit.remainingCount)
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
    private func remainingBadge(_ count: Int) -> some View {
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
struct SearchResultContextPreview: View {
    let item: SearchResultItem
    /// Marked when the engine itself did not say which words it found.
    var keywords: [String] = []
    var onOpen: (() -> Void)? = nil
    @State private var fullSegments: [SearchPreviewSegment] = []
    @State private var previewError: String?
    @State private var isLoading = false
    @State private var retryToken = 0
    @State private var activePreviewRequestID: UUID?
    @AppStorage("otzaria_reader_unit_mode") private var otzariaUnitMode = "paragraph"

    private var isHebrewBackend: Bool {
        item.archive == "Otzaria" || item.archive == "Sefaria" || item.archive == "Zayit" || item.backendLocator != nil
    }

    private var readerMode: LibraryReaderTextMode {
        TextViewState.shared.readerTextMode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !fullSegments.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(fullSegments) { segment in
                        let showPrimary = readerMode == .source || readerMode == .both
                            || segment.translation == nil || segment.primary?.hasMarks == true
                        let showTranslation = readerMode == .translation || readerMode == .both
                            || segment.primary == nil || segment.translation?.hasMarks == true

                        VStack(alignment: .leading, spacing: 6) {
                            if showPrimary, let primary = segment.primary {
                                Text(primary.text)
                                    .accessibilityIdentifier("search-preview-source-\(item.stableID)-\(segment.id)")
                                    .font(isHebrewBackend ? .body : ReaderViewModel.kfgqpc)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .environment(\.layoutDirection, primary.isRTL ? .rightToLeft : .leftToRight)
                            }
                            if showTranslation, let translation = segment.translation {
                                Text(translation.text)
                                    .accessibilityIdentifier("search-preview-translation-\(item.stableID)-\(segment.id)")
                                    .font(.body)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .environment(\.layoutDirection, translation.isRTL ? .rightToLeft : .leftToRight)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        // The lines around the match only give it context.
                        .opacity(segment.isMatch ? 1 : 0.6)
                    }
                }
                .textSelection(.enabled)
            } else if isLoading {
                ProgressView(String(localized: "Loading full text…", defaultValue: "טוען טקסט מלא…"))
                    .accessibilityIdentifier("search-preview-loading-\(item.stableID)")
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else if let previewError {
                ContentUnavailableView {
                    Label(String(localized: "Full Text Unavailable", defaultValue: "הטקסט המלא אינו זמין"), systemImage: "exclamationmark.triangle")
                } description: {
                    Text(previewError)
                } actions: {
                    Button(String(localized: "Retry", defaultValue: "נסה שוב")) { retryToken += 1 }
                        .accessibilityIdentifier("search-preview-retry-\(item.stableID)")
                }
                .accessibilityIdentifier("search-preview-error-\(item.stableID)")
            } else if !item.attributedText.string.isEmpty {
                Text(AttributedString(item.attributedText))
                    .font(isHebrewBackend ? .body : ReaderViewModel.kfgqpc)
                    .multilineTextAlignment(.leading)
            } else {
                ProgressView()
            }

            if let onOpen {
                Button(action: onOpen) {
                    Label(String(localized: "Open", defaultValue: "פתח"), systemImage: "book")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("search-result-open-\(item.stableID)")
                .padding(.top, 8)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("search-result-expanded-preview-\(item.stableID)")
                .accessibilityLabel(String(localized: "Expanded search preview", defaultValue: "תצוגה מקדימה מורחבת"))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search-result-expanded-preview-\(item.stableID)")
        .task(id: "\(item.stableID):\(item.backendLocator?.backend == .otzaria ? otzariaUnitMode : ""):\(retryToken)") {
            // Superseded providers may throw an ordinary error after cancellation.
            // Only this still-current task may publish preview or loading state.
            guard !Task.isCancelled else { return }
            let requestID = UUID()
            activePreviewRequestID = requestID
            defer {
                if activePreviewRequestID == requestID, !Task.isCancelled {
                    isLoading = false
                }
            }
            guard let locator = item.backendLocator else {
                if item.attributedText.string.isEmpty {
                    previewError = String(localized: "The full text for this result is empty.", defaultValue: "הטקסט המלא עבור תוצאה זו ריק.")
                }
                return
            }
            isLoading = true
            previewError = nil
            fullSegments = []
            do {
                let section: LibraryTextSection
                if locator.backend == .sefaria, let language = item.resultLanguage,
                   let title = item.versionTitle, !title.isEmpty {
                    section = try await BackendCoordinator.shared.section(at: locator,
                        version: LibraryTextVersionSelection(title: title, language: language))
                } else {
                    section = try await BackendCoordinator.shared.section(at: locator)
                }
                try Task.checkCancellation()
                guard activePreviewRequestID == requestID else { return }
                fullSegments = SearchPreviewSegment.around(
                    locator, in: section.segments, terms: item.highlightTerms ?? keywords)
                if fullSegments.isEmpty {
                    previewError = String(localized: "The full text for this result is empty.", defaultValue: "הטקסט המלא עבור תוצאה זו ריק.")
                }
            } catch is CancellationError {
                return
            } catch {
                guard activePreviewRequestID == requestID, !Task.isCancelled else { return }
                previewError = error.localizedDescription
            }
        }
    }
}

/// A line of the expanded result: the one that was found, or one beside it.
@MainActor
private struct SearchPreviewSegment: Identifiable {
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
    /// line is cut around the first marked word.
    static func around(_ locator: TextLocator, in segments: [LibraryTextSegment], terms: [String]) -> [Self] {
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
                return Line(text: excerpt(text, marking: isMatch ? terms : [], endsAtMatch: index < center),
                            isRTL: text.isParagraphRTL, hasMarks: isMatch && !ranges(of: terms, in: text).isEmpty)
            }
            return Self(id: lines[index].id, primary: line(lines[index].primary),
                        translation: line(lines[index].translation), isMatch: isMatch || found == nil)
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

    private static func excerpt(_ text: String, marking terms: [String], endsAtMatch: Bool) -> AttributedString {
        let limit = terms.isEmpty ? 260 : 900
        let source = text as NSString
        var window = NSRange(location: 0, length: source.length)
        let marks = ranges(of: terms, in: text).sorted { $0.location < $1.location }
        if source.length > limit {
            let start = terms.isEmpty
                ? (endsAtMatch ? source.length - limit : 0)
                : min(max(0, (marks.first?.location ?? 0) - limit / 3), source.length - limit)
            window = source.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: limit))
        }
        var result = AttributedString()
        if window.location > 0 { result += AttributedString("… ") }
        var end = window.location
        for mark in marks where mark.location >= end && NSMaxRange(mark) <= NSMaxRange(window) {
            result += AttributedString(source.substring(with: NSRange(location: end, length: mark.location - end)))
            // The same mark as in the collapsed result.
            var word = AttributedString(source.substring(with: mark))
            word.swiftUI.foregroundColor = Color(uiColor: .systemRed)
            word.inlinePresentationIntent = .stronglyEmphasized
            result += word
            end = NSMaxRange(mark)
        }
        result += AttributedString(source.substring(with: NSRange(location: end, length: NSMaxRange(window) - end)))
        if NSMaxRange(window) < source.length { result += AttributedString(" …") }
        return result
    }
}
#endif
