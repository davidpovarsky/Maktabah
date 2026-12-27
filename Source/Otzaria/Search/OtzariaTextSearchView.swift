import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct OtzariaTextSearchView: View {
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager
    @StateObject private var viewModel = OtzariaTextSearchViewModel()
    @State private var didCopyIndexLog = false
    @State private var showsAdvancedOptions = false
    @FocusState private var searchFocused: Bool
    private let onOpenResult: ((SearchResultItem, String) -> Void)?

    init(onOpenResult: ((SearchResultItem, String) -> Void)? = nil) {
        self.onOpenResult = onOpenResult
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .environment(\.layoutDirection, .rightToLeft)
        .task {
            viewModel.refreshStatus()
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if viewModel.isIndexing {
                    Button(role: .cancel) {
                        viewModel.cancelIndexing()
                    } label: {
                        Label("Cancel", icon: .cancel)
                    }
                }

                Button {
                    viewModel.rebuildIndex()
                } label: {
                    Label(indexActionTitle, icon: .rebuildIndex)
                }
                .disabled(viewModel.isIndexing || viewModel.isSearching)

                Button {
                    copyIndexLog()
                } label: {
                    Label("העתק לוג אינדוקס", icon: .copy)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("חפש בכל טקסטי \(MaayanotName.otzaria.hebrew)", text: $viewModel.query)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .onSubmit { viewModel.search() }

                Button {
                    viewModel.search()
                    searchFocused = false
                } label: {
                    Label("חפש", icon: .search)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSearching || viewModel.isIndexing)
            }

            HStack(spacing: 12) {
                Picker("מצב", selection: $viewModel.mode) {
                    ForEach(OtzariaSearchMode.allCases) { mode in
                        Text(UnifiedSearchScope(mode).title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("סדר", icon: .sort, selection: $viewModel.order) {
                    Label("סדר ספרים", icon: .catalogueOrder).tag(OtzariaSearchOrder.catalogue)
                    Label("רלוונטיות", icon: .relevance).tag(OtzariaSearchOrder.relevance)
                }
                .pickerStyle(.menu)
            }

            DisclosureGroup(isExpanded: $showsAdvancedOptions) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("שאילתה שלילית", text: $viewModel.negativeQuery)
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        Picker("טווח", icon: .searchScope, selection: $viewModel.scope) {
                            Label("מרחק מילים", icon: .wordDistance).tag(OtzariaSearchScope.wordDistance)
                            Label("אותה פסקה", icon: .sameParagraph).tag(OtzariaSearchScope.sameParagraph)
                            Label("אותו סעיף", icon: .sameSection).tag(OtzariaSearchScope.sameSection)
                        }
                        Picker("מילים נדרשות", icon: .matchMode, selection: $viewModel.wordMatchMode) {
                            Label("כולן", icon: .allWords).tag(OtzariaWordMatchMode.all)
                            Label("מילה כלשהי", icon: .anyWord).tag(OtzariaWordMatchMode.anyWord)
                            Label("רוב המילים", icon: .mostWords).tag(OtzariaWordMatchMode.mostWords)
                            Label("לפחות…", icon: .wordCount).tag(OtzariaWordMatchMode.atLeast)
                        }
                    }
                    .pickerStyle(.menu)

                    HStack {
                        Stepper(value: $viewModel.distance, in: 0...(viewModel.mode == .fuzzy ? 2 : 20)) {
                            Label("מרחק חיובי: \(viewModel.distance)", icon: .wordDistance)
                        }
                        Stepper(value: $viewModel.negativeDistance, in: 0...20) {
                            Label("מרחק שלילי: \(viewModel.negativeDistance)", icon: .wordDistance)
                        }
                    }

                    Picker("טווח לשאילתה השלילית", icon: .excludeWords, selection: $viewModel.negativeScope) {
                        Label("מרחק מילים", icon: .wordDistance).tag(OtzariaSearchScope.wordDistance)
                        Label("אותה פסקה", icon: .sameParagraph).tag(OtzariaSearchScope.sameParagraph)
                        Label("אותו סעיף", icon: .sameSection).tag(OtzariaSearchScope.sameSection)
                    }
                    .pickerStyle(.menu)

                    if viewModel.wordMatchMode == .atLeast {
                        Stepper(value: $viewModel.wordMatchCount, in: 1...100) {
                            Label("לפחות \(viewModel.wordMatchCount) מילים", icon: .wordCount)
                        }
                    }

                    HStack {
                        Toggle("התאם ניקוד", icon: .vowels, isOn: $viewModel.matchNikud)
                        Toggle("התאם טעמים", icon: .cantillation, isOn: $viewModel.matchTaamim)
                        Picker("קיבוץ", icon: .groupBy, selection: $viewModel.grouping) {
                            Label("ללא", icon: .noChoice).tag(nil as OtzariaResultGrouping?)
                            Label("אותו סעיף", icon: .sameSection).tag(OtzariaResultGrouping.sameSection as OtzariaResultGrouping?)
                            Label("טקסט זהה", icon: .identicalText).tag(OtzariaResultGrouping.identicalText as OtzariaResultGrouping?)
                        }
                        .pickerStyle(.menu)
                    }
                }
                .padding(.top, 8)
            } label: {
                Label("אפשרויות חיפוש מתקדמות", icon: .searchOptions)
            }

            HStack {
                Text(viewModel.status.label)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.isSearching || viewModel.isIndexing {
                    ProgressView()
                }
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            if let detail = viewModel.indexStatusDetail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if viewModel.totalCount > 0 {
                Text(resultCountLabel)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if viewModel.resultsTruncated {
                Label("ייתכן שהתוצאות חלקיות — צמצמו את החיפוש", icon: .warning)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }

            if didCopyIndexLog {
                Text("Index log copied.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let logURL = OtzariaIndexFileLogger.logFileURL() {
                Text("Log: \(logURL.path)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding()
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.results.isEmpty {
            emptyState
        } else {
            ThemeList(isGrouped: false) {
                ForEach(Array(viewModel.results.enumerated()), id: \.offset) { index, item in
                    Button { openResult(item) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            SearchResultRow(item: item)
                            if let engineResults = viewModel.enginePage?.results,
                               engineResults.indices.contains(index) {
                                let engineResult = engineResults[index]
                                if engineResult.mergedCount > 1 {
                                    Text("\(engineResult.mergedCount) תוצאות אוחדו")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    ForEach(engineResult.merged.prefix(3), id: \.id) { sibling in
                                        Text("• \(sibling.title) — \(sibling.reference)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(icon: .searchInText)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("חיפוש טקסטים ב\(MaayanotName.otzaria.hebrew)")
                .font(.headline)
            Text(OtzariaDatabaseAccessController.shared.source == .managedInternal
                ? "הורד והתקן את חבילת החיפוש המוכנה. לאחר מכן החיפוש נפתח דרך מנוע Rust/Tantivy של \(MaayanotName.otzaria.hebrew), בלי לבנות מיליוני שורות במכשיר."
                : "במסד חיצוני ניתן לבנות אינדקס מקומי. לאחר מכן החיפוש רץ דרך מנוע Rust/Tantivy של \(MaayanotName.otzaria.hebrew).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func openResult(_ item: SearchResultItem) {
        if let onOpenResult {
            onOpenResult(item, viewModel.query)
            return
        }
        Task {
            guard let bookData = LibraryCatalogStore.shared.getBook([item.bookId]).first else { return }
            await MainActor.run {
                navigationManager.openBook(
                    bookData,
                    initialContentId: item.page,
                    searchText: viewModel.query
                )
            }
        }
    }

    private func copyIndexLog() {
        let text = viewModel.indexLogCopyText()
        #if canImport(UIKit)
        UIPasteboard.general.string = text.isEmpty ? "Otzaria index log is empty." : text
        #endif
        didCopyIndexLog = true
    }

    private var indexActionTitle: String {
        if OtzariaDatabaseAccessController.shared.source == .managedInternal {
            return "הורד/התקן חיפוש"
        }
        if case .paused = viewModel.status { return "המשך אינדוקס" }
        return "בנה/רענן אינדקס"
    }

    private var resultCountLabel: String {
        if let groups = viewModel.groupCount {
            return "\(viewModel.totalCount) תוצאות גולמיות · \(groups) קבוצות"
        }
        return "\(viewModel.totalCount) תוצאות"
    }
}
