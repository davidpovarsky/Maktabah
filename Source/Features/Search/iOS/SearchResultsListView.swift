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

struct SearchResultsListView: View {
    var results: [SearchResultItem] = []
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

    @State private var expandedResultIDs: Set<String> = []
    @State private var selectedVersionIndex: [String: Int] = [:]

    private var keywords: [String] {
        FtsQueryParser.extractKeywords(query: query, mode: mode)
    }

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

    var body: some View {
        ScrollViewReader { proxy in
        List {
            let groups = groupedResults
            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                let activeIdx = selectedVersionIndex[group.id] ?? 0
                let item = group.versions.indices.contains(activeIdx) ? group.versions[activeIdx] : group.primaryItem
                let isExpanded = expandedResultIDs.contains(group.id)

                VStack(alignment: .leading, spacing: 0) {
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
                                showsBookTitle: showsBookTitle,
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
                        SearchResultContextPreview(item: item) {
                            onSelect(item)
                        }
                        .id(item.stableID)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .contextMenu {
                    Button(String(localized: "Open", defaultValue: "פתח"), systemImage: "book") { onSelect(item) }
                    Button(String(localized: "Copy", defaultValue: "העתק"), systemImage: "doc.on.doc") {
                        #if canImport(UIKit)
                        UIPasteboard.general.string = item.attributedText.string
                        #endif
                    }
                    Button(String(localized: "Copy with source", defaultValue: "העתק עם מקור"), systemImage: "text.quote") {
                        let source = item.bookTitle
                        let body = item.attributedText.string
                        let combined = [body, source].filter { !$0.isEmpty }.joined(separator: "\n")
                        #if canImport(UIKit)
                        UIPasteboard.general.string = combined
                        #endif
                    }
                    if let onSearchInBook {
                        Button(String(localized: "Search in this book", defaultValue: "חפש בספר זה"), systemImage: "magnifyingglass") {
                            onSearchInBook(item)
                        }
                    }
                }
                .listRowBackground(Color.appBackground)
                .listRowSeparator(.visible)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .id(group.id)
                .onAppear {
                    if automaticallyLoadsMore, nativeContinuation?.permitsOriginalAutomaticPaging != false,
                       index == groups.count - 5, hasMore, !isLoadingMore {
                        onLoadMore?()
                    }
                }
            }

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
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .background {
            if let nativeContinuation {
                MaktabahSearchContinuationListAdapter.host(source: nativeContinuation,
                    results: results, groups: groupedResults,
                    selected: $selectedVersionIndex, expanded: $expandedResultIDs, proxy: proxy)
            }
        }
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
                SearchHitResolver.shared.cachedSnippet(
                    for: item, keywords: keywords, mode: mode, nearDistance: distance)
            },
            resolve: { item, keywords, mode, distance in
                await SearchHitResolver.shared.resolveSnippet(
                    for: item, keywords: keywords, mode: mode, nearDistance: distance)
            }
        )
    }
}
#endif

/// Original-engine snippet loading. The app retains its existing query-bound
/// request identity and cache; resolved extension hits need no app singleton.
@MainActor
struct SearchResultSnippetProvider {
    let requestID: (SearchResultItem, [String], SearchMode, Int) -> AnyHashable
    let cached: (SearchResultItem, [String], SearchMode, Int) -> NSAttributedString?
    let resolve: (SearchResultItem, [String], SearchMode, Int) async -> NSAttributedString?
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
    @State private var resolvedSnippet: NSAttributedString?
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
            return "ص: \(item.page)".convertToArabicDigits() +
                " -" + "ج: \(item.part)".convertToArabicDigits()
        }
    }

    private var locationText: String {
        Self.locationText(for: item)
    }

    var body: some View {
        #if MAKTABAH_EXTENSION
        let resolver = snippetProvider
        #else
        let resolver = snippetProvider ?? .original
        #endif
        let requestID = resolver?.requestID(item, keywords, mode, nearDistance)
        let currentSnippet = resolvedRequestID == requestID ? resolvedSnippet : nil
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if showsBookTitle {
                    Text(item.bookTitle)
                        .font(isHebrewBackend ? .headline : Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18))
                        .foregroundColor(Color.accentColor)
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

            if let snippet = (item.hasResolvedSnippet ? item.attributedText : nil) ?? currentSnippet ?? resolver?.cached(item, keywords, mode, nearDistance) {
                if !isExpanded {
                    Text(AttributedString(snippet))
                        .font(isHebrewBackend || !snippet.string.containsArabicCharacters ? .body : Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 16))
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
            resolvedSnippet = nil
            resolvedRequestID = nil
            guard let resolver, let requestID, !item.hasResolvedSnippet, !keywords.isEmpty else { return }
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
                resolvedSnippet = resolved
            }
        }
    }
}


#if !MAKTABAH_EXTENSION
struct SearchResultContextPreview: View {
    let item: SearchResultItem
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
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if !fullSegments.isEmpty {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(fullSegments) { segment in
                            let hasTranslation = segment.translation?.isEmpty == false
                            let showPrimary = readerMode == .source || readerMode == .both
                                || (readerMode == .translation && !hasTranslation)
                            let showTranslation = hasTranslation
                                && (readerMode == .translation || readerMode == .both
                                    || (readerMode == .source && segment.primary.isEmpty))

                            VStack(alignment: .leading, spacing: 6) {
                                if showPrimary && !segment.primary.isEmpty {
                                    Text(segment.primary)
                                        .accessibilityIdentifier("search-preview-source-\(item.stableID)-\(segment.id)")
                                        .font(isHebrewBackend ? .body : ReaderViewModel.kfgqpc)
                                        .multilineTextAlignment(.leading)
                                        .environment(\.layoutDirection, segment.primary.isParagraphRTL ? .rightToLeft : .leftToRight)
                                }
                                if showTranslation, let translation = segment.translation, !translation.isEmpty {
                                    Text(translation)
                                        .accessibilityIdentifier("search-preview-translation-\(item.stableID)-\(segment.id)")
                                        .font(.body)
                                        .multilineTextAlignment(.leading)
                                        .environment(\.layoutDirection, translation.isParagraphRTL ? .rightToLeft : .leftToRight)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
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
        }
        .frame(maxWidth: .infinity, minHeight: 180, alignment: .leading)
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
                fullSegments = section.segments.compactMap { segment in
                    let primary = segment.primaryText.readerPlainText
                    let translation = segment.translation?.readerPlainText
                    guard !primary.isEmpty || translation?.isEmpty == false else { return nil }
                    return SearchPreviewSegment(
                        id: segment.locator.persistenceKey,
                        primary: primary,
                        translation: translation
                    )
                }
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

private struct SearchPreviewSegment: Identifiable {
    let id: String
    let primary: String
    let translation: String?
}
#endif
