import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct HighlightDescriptor: Equatable, Sendable {
    enum Engine: String, Sendable { case otzaria, sefaria, zayit }
    let literalTerms: [String]
    let matchedTerms: [String]
    let upstreamPattern: String?
    let engine: Engine
    let fallbackQuery: String

    var readerFallback: String {
        let terms = matchedTerms.isEmpty ? literalTerms : matchedTerms
        return terms.isEmpty ? fallbackQuery : terms.joined(separator: ",")
    }
}

struct UnifiedSearchResult: Identifiable {
    enum Payload {
        case library(SearchResultItem, OtzariaEngineSearchResult?)
        case zayit(ZayitSearchHit)
    }

    let id: String
    let engine: HighlightDescriptor.Engine
    let stableBookIdentity: String
    let title: String
    let reference: String
    let snippet: [SearchInlineSegment]
    let highlight: HighlightDescriptor
    let payload: Payload

    var plainText: String { snippet.map(\.text).joined() }
    var copyWithSource: String {
        [plainText, [title, reference].filter { !$0.isEmpty }.joined(separator: " — ")]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

struct UnifiedSearchWorkspaceView: View {
    @Environment(iOSNavigationManager.self) private var navigationManager
    @ObservedObject private var backendCoordinator = BackendCoordinator.shared
    @StateObject private var otzaria = OtzariaTextSearchViewModel()
    @EnvironmentObject private var zayitSession: ZayitSearchSessionController
    @State private var scope: UnifiedSearchScope = .advanced
    @State private var query = ""
    @State private var showsAdvanced = false
    @State private var showsSearchData = false
    @State private var showsBookFilters = false
    @State private var hasSubmitted = false
    @State private var customSpacingText = ""
    @State private var alternativeWordsText = ""
    @State private var enablesPrefixes = false
    @State private var enablesSuffixes = false
    @State private var enablesSpellingVariants = false
    @State private var enablesAramaic = false
    @State private var ignoresQuotes = false

    let openLibrary: (SearchResultItem, HighlightDescriptor) -> Void
    let openZayit: (ZayitSearchHit, HighlightDescriptor) -> Void

    var body: some View {
        Group {
            switch contentState {
            case .results:
                List {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                        resultButton(result)
                            .onAppear {
                                if isSefaria {
                                    let model = navigationManager.searchViewModel
                                    if index >= max(0, results.count - 10),
                                       model.hasMoreBackendResults,
                                       !model.isLoadingMoreBackendResults {
                                        model.loadNextBackendPage()
                                    }
                                } else if index >= max(0, results.count - 10) {
                                    if scope == .zayit { zayitSession.model.loadNextPage() }
                                    else { otzaria.loadNextPage() }
                                }
                            }
                    }

                    if (isSefaria && navigationManager.searchViewModel.isLoadingMoreBackendResults)
                        || (!isSefaria && (scope == .zayit ? zayitSession.model.isLoadingMore : otzaria.isLoadingMore)) {
                        HStack {
                            Spacer()
                            ProgressView()
                                .padding(.vertical, 8)
                            Spacer()
                        }
                    }
                    if !isSefaria, let message = searchErrorMessage {
                        Text(message).foregroundStyle(.secondary)
                        Button("נסה לטעון שוב") {
                            if scope == .zayit { zayitSession.model.loadNextPage() }
                            else { otzaria.loadNextPage() }
                        }
                    }
                }
                .listStyle(.plain)
            case .loading:
                VStack(spacing: 12) {
                    ProgressView()
                    Text("מחפש…").foregroundStyle(.secondary)
                }
            case .error(let message):
                ContentUnavailableView(
                    "החיפוש נכשל",
                    systemImage: "exclamationmark.triangle",
                    description: Text(message)
                )
            case .missingIndex:
                ContentUnavailableView {
                    Label("נתוני החיפוש אינם מותקנים", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("ניתן להתקין או לתקן את רכיב החיפוש במסך נתוני החיפוש.")
                } actions: {
                    Button("פתח \(MaayanotName.searchData.hebrew)") { showsSearchData = true }
                        .buttonStyle(.borderedProminent)
                }
            case .empty:
                ContentUnavailableView(
                    "לא נמצאו תוצאות",
                    systemImage: "magnifyingglass",
                    description: Text("נסו לשנות את מילות החיפוש או את האפשרויות.")
                )
            case .notSearched:
                ContentUnavailableView(
                    "חיפוש בספרייה",
                    systemImage: "text.magnifyingglass",
                    description: Text("הקלידו שאילתה ולחצו חיפוש.")
                )
            }
        }
        .navigationTitle(MaayanotName.search.hebrew)
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: MaayanotName.searchAllBooks.hebrew
        )
        .searchScopes($scope) {
            ForEach(availableScopes) { item in Text(item.title).tag(item) }
        }
        .onSubmit(of: .search, runSearch)
        .onAppear {
            if query.isEmpty && !navigationManager.searchViewModel.query.isEmpty {
                query = navigationManager.searchViewModel.query
                runSearch()
            }
        }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 8) {
                if scope == .advanced {
                    DisclosureGroup("אפשרויות חיפוש מתקדם", isExpanded: $showsAdvanced) {
                        if isSefaria {
                            sefariaAdvancedControls(navigationManager.searchViewModel)
                        } else {
                            advancedControls
                        }
                    }
                }
                HStack {
                    Text(statusText).font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    if isLoading { ProgressView().controlSize(.small) }
                    if !results.isEmpty { Text("\(results.count)").font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .sheet(isPresented: $showsSearchData) {
            NavigationStack { SearchDataView() }
        }
        .sheet(isPresented: $showsBookFilters) {
            SefariaBookFilterSheet()
        }
        .task {
            if !isSefaria {
                otzaria.refreshStatus()
                await zayitSession.restoreIfNeeded(existingSeforimDB: ZayitSearchExistingDatabaseProvider.currentURL)
            }
        }
        .onChange(of: backendCoordinator.activeBackendID) { _, _ in
            scope = .advanced
            hasSubmitted = false
        }
    }

    private var isSefaria: Bool { !backendCoordinator.usesNativeMaktabahDataPath }

    private var availableScopes: [UnifiedSearchScope] {
        isSefaria ? [.exact, .advanced] : UnifiedSearchScope.allCases
    }

    private func sefariaAdvancedControls(_ viewModel: SearchViewModel) -> some View {
        @Bindable var viewModel = viewModel
        return VStack(alignment: .leading, spacing: 12) {
            Picker("התאמת מילים", selection: $viewModel.backendSearchOptions.matchMode) {
                Text("מדויק").tag(LibrarySearchMatchMode.exact)
                Text("הטיות עבריות").tag(LibrarySearchMatchMode.hebrewLemmatized)
            }
            Stepper(
                "מרחק בין מילים: \(viewModel.backendSearchOptions.wordDistance)",
                value: $viewModel.backendSearchOptions.wordDistance,
                in: 0...20
            )
            Picker("סדר תוצאות", selection: $viewModel.backendSearchOptions.sortOrder) {
                Text("רלוונטיות").tag(LibrarySearchSortOrder.relevance)
                Text("סדר הספרים").tag(LibrarySearchSortOrder.canonical)
                Text("כרונולוגי").tag(LibrarySearchSortOrder.chronological)
            }
            Toggle("סדר הפוך", isOn: $viewModel.backendSearchOptions.reverseSort)
            Button {
                showsBookFilters = true
            } label: {
                Label(
                    viewModel.selectedBookIds.isEmpty
                        ? "\(MaayanotName.filterByBooks.hebrew)"
                        : "ספרים שנבחרו: \(viewModel.selectedBookIds.count)",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
            }
        }
        .pickerStyle(.menu)
        .padding(.top, 6)
    }

    private var advancedControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("סדר תוצאות", selection: $otzaria.order) {
                Text("סדר הספרים").tag(OtzariaSearchOrder.catalogue)
                Text("רלוונטיות").tag(OtzariaSearchOrder.relevance)
            }
            TextField("שאילתה שלילית", text: $otzaria.negativeQuery)
                .textFieldStyle(.roundedBorder)
            HStack {
                Picker("תחום חיובי", selection: $otzaria.scope) {
                    Text("מרחק מילים").tag(OtzariaSearchScope.wordDistance)
                    Text("אותה פסקה").tag(OtzariaSearchScope.sameParagraph)
                    Text("אותו סעיף").tag(OtzariaSearchScope.sameSection)
                }
                Picker("מילים נדרשות", selection: $otzaria.wordMatchMode) {
                    Text("כולן").tag(OtzariaWordMatchMode.all)
                    Text("מילה כלשהי").tag(OtzariaWordMatchMode.anyWord)
                    Text("רוב המילים").tag(OtzariaWordMatchMode.mostWords)
                    Text("לפחות…").tag(OtzariaWordMatchMode.atLeast)
                }
            }
            if otzaria.wordMatchMode == .atLeast {
                Stepper("לפחות \(otzaria.wordMatchCount) מילים", value: $otzaria.wordMatchCount, in: 1...100)
            }
            Stepper("מרחק חיובי: \(otzaria.distance)", value: $otzaria.distance, in: 0...20)
            if !otzaria.negativeQuery.isEmpty {
                Picker("תחום השאילתה השלילית", selection: $otzaria.negativeScope) {
                    Text("מרחק מילים").tag(OtzariaSearchScope.wordDistance)
                    Text("אותה פסקה").tag(OtzariaSearchScope.sameParagraph)
                    Text("אותו סעיף").tag(OtzariaSearchScope.sameSection)
                }
                Stepper("מרחק שלילי: \(otzaria.negativeDistance)", value: $otzaria.negativeDistance, in: 0...20)
            }
            Picker("קיבוץ", selection: $otzaria.grouping) {
                Text("ללא").tag(nil as OtzariaResultGrouping?)
                Text("אותו סעיף").tag(OtzariaResultGrouping.sameSection as OtzariaResultGrouping?)
                Text("טקסט זהה").tag(OtzariaResultGrouping.identicalText as OtzariaResultGrouping?)
            }
            HStack {
                Toggle("ניקוד", isOn: $otzaria.matchNikud)
                Toggle("טעמים", isOn: $otzaria.matchTaamim)
            }
            HStack {
                Toggle("קידומות", isOn: $enablesPrefixes)
                Toggle("סיומות", isOn: $enablesSuffixes)
                Toggle("כתיב מלא/חסר", isOn: $enablesSpellingVariants)
            }
            HStack {
                Toggle("ארמית", isOn: $enablesAramaic)
                Toggle("התעלם מגרשיים", isOn: $ignoresQuotes)
            }
            TextField("מרווחים מותאמים (למשל 0,2,1)", text: $customSpacingText)
                .textFieldStyle(.roundedBorder)
            TextField("מילים חלופיות לפי מיקום; פסיק בין מילים ונקודה־פסיק בין מיקומים", text: $alternativeWordsText)
                .textFieldStyle(.roundedBorder)
        }
        .pickerStyle(.menu)
        .padding(.top, 6)
    }

    private var results: [UnifiedSearchResult] {
        if isSefaria {
            return navigationManager.searchViewModel.results.enumerated().map { offset, item in
                let locator = item.backendLocator
                let descriptor = HighlightDescriptor(
                    literalTerms: query.split(whereSeparator: \.isWhitespace).map(String.init),
                    matchedTerms: [],
                    upstreamPattern: nil,
                    engine: .sefaria,
                    fallbackQuery: query
                )
                return UnifiedSearchResult(
                    id: "sefaria:\(locator?.persistenceKey ?? String(item.bookId)):\(offset)",
                    engine: .sefaria,
                    stableBookIdentity: locator?.workKey ?? "book:\(item.bookId)",
                    title: locator?.workKey ?? item.bookTitle,
                    reference: item.bookTitle,
                    snippet: SearchInlineMarkupSanitizer.segments(from: item.attributedText.string),
                    highlight: descriptor,
                    payload: .library(item, nil)
                )
            }
        }
        if scope == .zayit {
            return zayitSession.model.hits.map { hit in
                let descriptor = HighlightDescriptor(
                    literalTerms: query.split(whereSeparator: \.isWhitespace).map(String.init),
                    matchedTerms: hit.matchedTerms,
                    upstreamPattern: nil,
                    engine: .zayit,
                    fallbackQuery: query
                )
                return UnifiedSearchResult(
                    id: "zayit:\(hit.lineId)", engine: .zayit,
                    stableBookIdentity: hit.stableBookKey, title: hit.bookTitle,
                    reference: hit.reference,
                    snippet: SearchInlineMarkupSanitizer.segments(from: hit.snippetHtml),
                    highlight: descriptor, payload: .zayit(hit)
                )
            }
        }
        return otzaria.searchRecords.map { record in
            let item = record.item
            let engine: OtzariaEngineSearchResult? = record.metadata
            let descriptor = HighlightDescriptor(
                literalTerms: (try? OtzariaSearchEngineBridge.splitQueryWords(query)) ?? [query],
                matchedTerms: [], upstreamPattern: highlightPattern,
                engine: .otzaria, fallbackQuery: query
            )
            let snippet = engine.map { SearchInlineMarkupSanitizer.segments(from: $0.text) }
                ?? [.init(text: item.attributedText.string, highlighted: false)]
            return UnifiedSearchResult(
                id: item.stableID, engine: .otzaria,
                stableBookIdentity: engine?.filePath ?? "book:\(item.bookId)",
                title: item.bookTitle, reference: engine?.reference ?? "",
                snippet: snippet,
                highlight: descriptor, payload: .library(item, engine)
            )
        }
    }

    private var highlightPattern: String? {
        let request = OtzariaSearchRequest(
            query: query, mode: otzaria.mode, distance: otzaria.distance,
            scope: otzaria.scope, wordMatchMode: otzaria.wordMatchMode,
            customSpacing: otzaria.customSpacing, alternativeWords: otzaria.alternativeWords,
            searchOptions: otzaria.searchOptions
        )
        return try? OtzariaSearchEngineBridge.highlightPattern(for: request)?.combinedPattern
    }

    private var packageMissing: Bool {
        if isSefaria { return false }
        if scope == .zayit { return zayitSession.state != .ready }
        return switch otzaria.status {
        case .ready: false
        case .checkingPackage, .building, .finalizing, .downloadingPackage, .installingPackage: false
        default: true
        }
    }

    private var contentState: UnifiedSearchPresentationState {
        UnifiedSearchPresentationPolicy.resolve(
            resultCount: results.count,
            isLoading: isLoading,
            errorMessage: searchErrorMessage,
            hasSubmitted: hasSubmitted,
            indexReady: !packageMissing
        )
    }

    private var searchErrorMessage: String? {
        if isSefaria, case .error(let message) = navigationManager.searchViewModel.state { return message }
        if scope == .zayit, case .failed(let message) = zayitSession.state { return message }
        return scope == .zayit ? zayitSession.model.errorMessage : otzaria.errorMessage
    }

    private var isLoading: Bool {
        if isSefaria { return navigationManager.searchViewModel.isSearching }
        return scope == .zayit ? (zayitSession.model.isLoading || zayitSession.state == .restoring) : otzaria.isSearching
    }
    private var statusText: String {
        if isSefaria {
            let model = navigationManager.searchViewModel
            let backendName = backendCoordinator.activeBackendID.maayanotName.hebrew
            if model.isSearching { return "מחפש ב־\(backendName)…" }
            if !model.results.isEmpty { return "\(model.results.count) מתוך \(model.totalTables) תוצאות" }
            return model.selectedBookIds.isEmpty ? backendName : "סינון ל־\(model.selectedBookIds.count) ספרים"
        }
        if scope == .zayit {
            if let error = zayitSession.model.errorMessage { return error }
            return zayitSession.model.hits.isEmpty ? MaayanotName.zayit.hebrew : "תוצאות \(MaayanotName.zayit.hebrew)"
        }
        return otzaria.status.label
    }

    private func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        hasSubmitted = true
        if isSefaria {
            let viewModel = navigationManager.searchViewModel
            viewModel.query = trimmed
            if scope == .exact {
                viewModel.backendSearchOptions.matchMode = .exact
                viewModel.backendSearchOptions.wordDistance = 0
            }
            viewModel.addToHistory(trimmed)
            Task { await viewModel.startSearch() }
            return
        }
        if scope == .zayit {
            Task {
                await zayitSession.restoreIfNeeded(existingSeforimDB: ZayitSearchExistingDatabaseProvider.currentURL)
                guard scope == .zayit, zayitSession.state == .ready,
                      query.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else { return }
                zayitSession.model.query = trimmed
                zayitSession.model.runSearch()
            }
        } else {
            otzaria.query = trimmed
            otzaria.mode = {
                switch scope {
                case .exact: .exact
                case .advanced: .advanced
                case .fuzzy: .fuzzy
                case .zayit: .advanced
                }
            }()
            if scope == .advanced { applyAdvancedWordOptions(to: trimmed) }
            otzaria.search()
        }
    }

    private func applyAdvancedWordOptions(to text: String) {
        let words = (try? OtzariaSearchEngineBridge.splitQueryWords(text))
            ?? text.split(whereSeparator: \.isWhitespace).map(String.init)
        var options: [String: [String: Bool]] = [:]
        for (index, word) in words.enumerated() {
            options["\(word)_\(index)"] = [
                "קידומות": enablesPrefixes,
                "סיומות": enablesSuffixes,
                "קידומות דקדוקיות": enablesPrefixes,
                "סיומות דקדוקיות": enablesSuffixes,
                "כתיב מלא/חסר": enablesSpellingVariants,
                "קידומות ארמיות": enablesAramaic,
                "סיומות ארמיות": enablesAramaic,
                "תרגום ארמי": enablesAramaic,
                "ראשי תיבות": ignoresQuotes,
                "התעלם מגרשיים": ignoresQuotes,
            ]
        }
        otzaria.searchOptions = options
        otzaria.customSpacing = Dictionary(uniqueKeysWithValues: customSpacingText
            .split(separator: ",", omittingEmptySubsequences: false)
            .enumerated()
            .map { ("\($0.offset)-\($0.offset + 1)", String($0.element).trimmingCharacters(in: .whitespaces)) })
        otzaria.alternativeWords = Dictionary(uniqueKeysWithValues: alternativeWordsText
            .split(separator: ";", omittingEmptySubsequences: false)
            .enumerated()
            .map {
                (String($0.offset), $0.element.split(separator: ",")
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty })
            })
    }

    private func resultButton(_ result: UnifiedSearchResult) -> some View {
        Button { open(result) } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(result.title).font(.headline)
                if !result.reference.isEmpty {
                    Text(result.reference).font(.caption).foregroundStyle(.secondary)
                }
                highlightedText(result.snippet).lineLimit(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open", systemImage: "book") { open(result) }
            Button("Copy", systemImage: "doc.on.doc") { copy(result.plainText) }
            Button("Copy with source", systemImage: "text.quote") { copy(result.copyWithSource) }
            ShareLink(item: result.copyWithSource)
            Button("Search in book", systemImage: "magnifyingglass") { open(result) }
        } preview: {
            VStack(alignment: .leading, spacing: 10) {
                Text(result.title).font(.headline)
                if !result.reference.isEmpty { Text(result.reference).font(.caption).foregroundStyle(.secondary) }
                highlightedText(result.snippet)
            }
            .padding().frame(width: 360)
        }
    }

    private func open(_ result: UnifiedSearchResult) {
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
        switch result.payload {
        case .library(let item, _): openLibrary(item, result.highlight)
        case .zayit(let hit): openZayit(hit, result.highlight)
        }
    }

    private func highlightedText(_ segments: [SearchInlineSegment]) -> Text {
        segments.reduce(Text("")) { partial, segment in
            partial + (segment.highlighted ? Text(segment.text).bold() : Text(segment.text))
        }
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}

private struct SefariaBookFilterSheet: View {
    @Environment(iOSNavigationManager.self) private var navigationManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var viewModel = navigationManager.searchViewModel
        NavigationStack {
            SearchFilterUIKitView(
                viewModel: viewModel,
                displayedCategories: viewModel.displayedCategories,
                updateTrigger: viewModel.updateTrigger,
                onTap: {}
            )
            .themeTint()
            .navigationTitle(MaayanotName.filterByBooks.hebrew)
            .searchable(text: $viewModel.filterText, prompt: "חיפוש ספר")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("סיום") { dismiss() }
                }
            }
        }
    }
}

struct SearchDataView: View {
    /// Settings has its own way back; the search screen opens this page alone.
    var showsCloseButton = true
    @Environment(\.dismiss) private var dismiss
    @StateObject private var otzaria = OtzariaTextSearchViewModel()
    @StateObject private var zayit = ZayitSearchDataController.shared
    @State private var isInstallingAll = false
    @State private var installMessage: String?
    @State private var installFailed = false
    @State private var removal: Removal?

    private enum Removal: Identifiable { case otzaria, zayit; var id: Self { self } }

    var body: some View {
        ThemeForm {
            ThemeSection {
                componentRow(title: .Setting.searchDataBooks, status: status(isReady: hasBooks),
                             statusIdentifier: "search-data-books-status")
                componentRow(title: .Setting.searchDataDictionary, status: status(isReady: hasDictionary),
                             statusIdentifier: "search-data-lexical-status")
                componentRow(title: .Setting.searchDataIndex(MaayanotName.otzaria.text), status: otzariaLabel,
                             statusIdentifier: "search-data-otzaria-status")
                componentRow(title: .Setting.searchDataIndex(MaayanotName.zayit.text), status: zayitLabel,
                             statusIdentifier: "search-data-zayit-status")
            } footer: {
                Text(.Setting.searchDataFooter)
            }
            if !isComplete || isInstallingAll || installMessage != nil {
                ThemeSection {
                    Button {
                        isInstallingAll = true
                        Task {
                            installMessage = nil
                            installFailed = false
                            do {
                                var ready: Set<SearchDataComponent> = []
                                if OtzariaMaktabahBridge.shared.databaseURL != nil { ready.insert(.database) }
                                if OtzariaMagicDictionaryManager.shared.validatedDatabaseURL != nil { ready.insert(.lexicalDatabase) }
                                if otzaria.isReady { ready.insert(.otzariaIndex) }
                                if zayit.state.isReady { ready.insert(.zayitIndex) }
                                for component in SearchDataInstallPlanner.missingComponents(ready: ready) {
                                    switch component {
                                    case .database:
                                        try await OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase { _ in }
                                    case .lexicalDatabase:
                                        _ = try await OtzariaMagicDictionaryManager.shared.refreshIfNeeded(force: false)
                                    case .otzariaIndex:
                                        otzaria.refreshStatus()
                                        if !otzaria.isReady, !(await otzaria.installManagedArtifactAndWait()) {
                                            throw SearchDataInstallError.component(String(localized: .Setting.searchDataIndex(MaayanotName.otzaria.text)), otzaria.errorMessage)
                                        }
                                    case .zayitIndex:
                                        await zayit.refresh(discover: true)
                                        if !zayit.state.isReady {
                                            await zayit.install()
                                            guard zayit.state.isReady else {
                                                throw SearchDataInstallError.component(String(localized: .Setting.searchDataIndex(MaayanotName.zayit.text)), zayitLabel)
                                            }
                                        }
                                    }
                                }
                                installMessage = String(localized: .Setting.searchDataAllReady)
                            } catch {
                                installFailed = true
                                installMessage = error.localizedDescription
                            }
                            isInstallingAll = false
                        }
                    } label: {
                        HStack {
                            Text(.Setting.searchDataInstallMissing)
                            if isInstallingAll {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isInstallingAll || isComplete)
                    .accessibilityIdentifier("search-data-install-missing")
                    if let installMessage {
                        Text(installMessage)
                            .accessibilityIdentifier("search-data-install-message")
                            .font(.footnote)
                            .foregroundStyle(installFailed ? Color.red : Color.secondary)
                    }
                }
            }
            if !zayit.state.isReady, hasBooks {
                ThemeSection {
                    NavigationLink {
                        ZayitSearchView(
                            existingSeforimDB: { ZayitSearchExistingDatabaseProvider.currentURL },
                            openResult: { _ in }
                        )
                    } label: {
                        Text(.Setting.searchDataImportFolder(MaayanotName.zayit.text))
                    }
                }
            }
            // Repair appears only when something is wrong, removal only when there is something to remove.
            if needsOtzariaRepair || needsZayitRepair || otzaria.isReady || zayit.state.isReady {
                ThemeSection {
                    if needsOtzariaRepair {
                        Button { Task { _ = await otzaria.installManagedArtifactAndWait() } } label: {
                            Text(.Setting.searchDataRepair(MaayanotName.otzaria.text))
                        }
                        .accessibilityIdentifier("search-data-repair-otzaria")
                    }
                    if needsZayitRepair {
                        Button { Task { await zayit.refresh(discover: true); await zayit.install() } } label: {
                            Text(.Setting.searchDataRepair(MaayanotName.zayit.text))
                        }
                        .accessibilityIdentifier("search-data-repair-zayit")
                    }
                    if otzaria.isReady || needsOtzariaRepair {
                        Button(role: .destructive) { removal = .otzaria } label: {
                            Text(.Setting.searchDataRemove(MaayanotName.otzaria.text))
                        }
                        .accessibilityIdentifier("search-data-remove-otzaria")
                    }
                    if zayit.state.isReady || needsZayitRepair {
                        Button(role: .destructive) { removal = .zayit } label: {
                            Text(.Setting.searchDataRemove(MaayanotName.zayit.text))
                        }
                        .accessibilityIdentifier("search-data-remove-zayit")
                    }
                }
            }
        }
        .alert(Text(.Setting.searchDataRemoveQuestion), isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }
        ), presenting: removal) { choice in
            Button(role: .destructive) { remove(choice) } label: { Text(.Setting.searchDataRemoveConfirm) }
                .accessibilityIdentifier("search-data-remove-confirm")
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(.Setting.searchDataRemoveDesc)
        }
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier("search-data-close")
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("search-data-screen")
        .navigationTitle(MaayanotName.searchData.text)
        .task {
            otzaria.refreshStatus()
            await zayit.refresh(discover: true)
        }
    }

    private var hasBooks: Bool { OtzariaMaktabahBridge.shared.databaseURL != nil }
    private var hasDictionary: Bool { OtzariaMagicDictionaryManager.shared.validatedDatabaseURL != nil }
    private var isComplete: Bool { hasBooks && hasDictionary && otzaria.isReady && zayit.state.isReady }

    private var needsOtzariaRepair: Bool {
        switch otzaria.status {
        case .repairRequired, .incompatible, .rebuildRequired, .failed: true
        default: false
        }
    }

    private var needsZayitRepair: Bool {
        switch zayit.state {
        case .repairRequired, .failed: true
        // Without books there is nothing to repair yet; installing them comes first.
        case .incompatible: hasBooks
        default: false
        }
    }

    private func remove(_ choice: Removal) {
        switch choice {
        case .zayit: zayit.remove()
        case .otzaria:
            let selection = OtzariaDatabaseAccessController.shared.selectionObservation()
            Task { await otzaria.removeManagedIndex(selection: selection) }
        }
    }

    private func componentRow(title: LocalizedStringResource, status: String, statusIdentifier: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title)
                Spacer()
                statusText(status, identifier: statusIdentifier).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                statusText(status, identifier: statusIdentifier)
            }
        }
    }

    private func statusText(_ status: String, identifier: String) -> some View {
        Text(status).font(.caption).foregroundStyle(.secondary)
            .accessibilityIdentifier(identifier)
    }

    private func status(isReady: Bool) -> String {
        isReady ? String(localized: .Setting.searchDataReady) : String(localized: .Setting.searchDataMissing)
    }

    private func bytes(_ value: Int64) -> String { value.formatted(.byteCount(style: .file)) }

    private var otzariaLabel: String {
        switch otzaria.status {
        case .unavailable, .notBuilt: String(localized: .Setting.searchDataMissing)
        case .checkingPackage: String(localized: .Setting.searchDataChecking)
        case .packageAvailable(let download, _, _): String(localized: .Setting.searchDataDownloadSize(bytes(download)))
        case .updateAvailable: String(localized: .Setting.searchDataUpdate)
        case .downloadingPackage(let completed, let total), .installingPackage(let completed, let total):
            String(localized: .Setting.searchDataProgress(bytes(completed), bytes(total)))
        case .ready: String(localized: .Setting.searchDataReady)
        case .repairRequired(let reason), .incompatible(let reason), .rebuildRequired(let reason):
            String(localized: .Setting.searchDataRepairNeeded(reason))
        case .failed(let reason), .packageUnavailable(let reason):
            String(localized: .Setting.searchDataFailed(reason))
        case .building, .paused, .finalizing: otzaria.status.label
        }
    }

    private var zayitLabel: String {
        switch zayit.state {
        case .notInstalled: String(localized: .Setting.searchDataMissing)
        case .discovering: String(localized: .Setting.searchDataChecking)
        case .available(let download, _): String(localized: .Setting.searchDataDownloadSize(bytes(download)))
        case .downloading(let completed, let total), .installing(let completed, let total):
            String(localized: .Setting.searchDataProgress(bytes(completed), bytes(total)))
        case .ready: String(localized: .Setting.searchDataReady)
        case .updateAvailable: String(localized: .Setting.searchDataUpdate)
        case .repairRequired(let detail): String(localized: .Setting.searchDataRepairNeeded(detail))
        case .incompatible(let detail):
            hasBooks ? String(localized: .Setting.searchDataRepairNeeded(detail)) : String(localized: .Setting.searchDataMissing)
        case .failed(let detail): String(localized: .Setting.searchDataFailed(detail))
        }
    }
}

private enum SearchDataInstallError: LocalizedError {
    case component(String, String?)
    var errorDescription: String? {
        switch self {
        case .component(let name, let detail):
            return String(localized: .Setting.searchDataInstallFailed(name, detail ?? String(localized: .Setting.searchDataTryAgain)))
        }
    }
}

#if DEBUG
/// Technical details for development builds; users share the problem report instead.
struct SearchDiagnosticsView: View {
    @State private var report = "Loading…"

    var body: some View {
        ThemeForm {
            ThemeSection {
                Text(report)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            }
            ThemeSection {
                Button("Copy diagnostics", systemImage: "doc.on.doc") {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = report
                    #endif
                }
            }
        }
        .navigationTitle("Search Diagnostics")
        .task { report = buildReport() }
    }

    private func buildReport() -> String {
        let bundle = Bundle.main
        var values: [(String, String)] = [
            ("app.version", bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"),
            ("app.build", bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"),
        ]
        if let storage = try? OtzariaDatabaseStorage(),
           let data = try? Data(contentsOf: storage.installationManifestURL),
           let manifest = try? JSONDecoder().decode(OtzariaDatabaseInstallationManifest.self, from: data) {
            values += [
                ("database.release", manifest.releaseTag),
                ("database.assetDigest", manifest.digest ?? "unknown"),
                ("database.bytes", String(manifest.databaseFileSize)),
            ]
        }
        if let build = try? OtzariaSearchEngineBridge.buildInfo() {
            values += [
                ("otzaria.engineCommit", build.upstreamCommit),
                ("otzaria.schema", String(build.indexSchemaVersion)),
                ("semantic.compiled", String(build.semanticEnabled)),
            ]
            let path = OtzariaMaktabahBridge.shared.databasePath
            let semanticInstalled = path.map {
                FileManager.default.fileExists(atPath: OtzariaSearchIndexManager.shared.semanticArtifactURL(for: $0).path)
            } ?? false
            values += [
                ("semantic.artifactInstalled", String(semanticInstalled)),
                ("semantic.inferenceReady", "false"),
                ("hybrid.available", "false"),
            ]
        }
        if let storage = try? ZayitSearchArtifactStorage(),
           let data = try? Data(contentsOf: storage.installedManifest),
           let manifest = try? JSONDecoder().decode(ZayitSearchArtifactManifest.self, from: data) {
            values += [
                ("zayit.schema", String(manifest.engine.indexSchemaVersion)),
                ("zayit.builder", "\(manifest.engine.builderVersion)@\(manifest.engine.builderCommit)"),
                ("zayit.upstream", manifest.engine.upstreamCommit),
                ("zayit.artifactIdentity", manifest.artifactIdentity),
            ]
        }
        if let lexical = OtzariaMagicDictionaryManager.shared.validatedDatabaseURL,
           let attributes = try? FileManager.default.attributesOfItem(atPath: lexical.path) {
            values.append(("lexical.bytes", String((attributes[.size] as? NSNumber)?.int64Value ?? 0)))
            values.append(("lexical.ready", "true"))
        } else {
            values.append(("lexical.ready", "false"))
        }
        values += [
            ("otzaria.log", OtzariaIndexFileLogger.logFileURL()?.path ?? "unavailable"),
            ("privacy", "No query text, document content, bookmarks, or user paths are included beyond managed log locations."),
        ]
        return values.map { "\($0.0)=\($0.1)" }.joined(separator: "\n")
    }
}
#endif

/// Native feedback mounted by the existing search screen's narrow empty-state hook.
struct UnifiedSearchFeedbackView: View {
    let session: UnifiedSearchSessionController

    var body: some View {
        Group {
            switch session.feedbackState {
            case .loading:
                ProgressView("מחפש…")
            case .error(let message):
                ContentUnavailableView {
                    Label("החיפוש נכשל", systemImage: "exclamationmark.magnifyingglass")
                } description: {
                    Text(message)
                } actions: {
                    Button("נסה שוב") { session.runSearch() }
                    Button(MaayanotName.searchData.hebrew) { session.showsSearchDataSheet = true }
                }
            case .missingIndex:
                ContentUnavailableView {
                    Label("נתוני החיפוש אינם מוכנים", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text(session.statusText)
                } actions: {
                    Button(MaayanotName.searchData.hebrew) { session.showsSearchDataSheet = true }
                    Button("נסה שוב") { session.runSearch() }
                }
            case .empty:
                ContentUnavailableView {
                    Label("לא נמצאו תוצאות", systemImage: "magnifyingglass")
                } description: {
                    Text("נסו לשנות את מילות החיפוש או את מסנן הספרים.")
                } actions: {
                    if !session.selectedBookIds.isEmpty {
                        Button("חפש בכל הספרים") {
                            session.clearFilter()
                            session.runSearch()
                        }
                    }
                }
            case .results, .notSearched:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: session.showsSearchDataSheet) { _, isPresented in
            if !isPresented { session.refreshSearchData() }
        }
    }
}

struct UnifiedSearchPagingFeedbackView: View {
    let session: UnifiedSearchSessionController

    var body: some View {
        if !session.isSefaria, session.hasMore, !session.isSearching,
           !session.isLoadingMore, let message = session.errorMessage {
            VStack(spacing: 8) {
                Text(message).font(.footnote).foregroundStyle(.secondary)
                Button("נסה לטעון שוב") { session.loadNextPage() }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }
}
