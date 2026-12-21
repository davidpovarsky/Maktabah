import SwiftUI

struct GlobalSearchResultsHeader: View {
    @Bindable var session: UnifiedSearchSessionController
    @State private var showsFilter = false
    @FocusState private var filterFocused: Bool
    private var text: StudyWorkspaceText { .appLanguage }

    private var isFilterVisible: Bool {
        showsFilter || !session.resultKitabFilter.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text("Search Results", "תוצאות חיפוש")).font(.headline)
                    Text(session.loadedResultsSummary)
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("global-search-count")
                }
                Spacer(minLength: 8)
                GlassEffectContainer {
                    HStack(spacing: 12) {
                        Button {
                            showsFilter = !isFilterVisible
                            if !showsFilter { session.resultKitabFilter = "" }
                            filterFocused = showsFilter
                        } label: {
                            Image(systemName: "magnifyingglass").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel(isFilterVisible ? text("Close the results filter", "סגור סינון תוצאות") : text("Filter results by book", "סינון תוצאות לפי ספר"))
                        .accessibilityIdentifier("global-search-result-filter-toggle")
                        if session.supportsResultSorting {
                            Menu {
                                if session.isSefaria {
                                    Picker(text("Sort", "מיון"), selection: $session.sefariaSortOrder) {
                                        Text(text("Relevance", "רלוונטיות")).tag(LibrarySearchSortOrder.relevance)
                                        Text(text("Canonical order", "סדר קנוני")).tag(LibrarySearchSortOrder.canonical)
                                            .accessibilityIdentifier("global-search-sort-canonical")
                                        Text(text("Chronological order", "סדר כרונולוגי")).tag(LibrarySearchSortOrder.chronological)
                                    }
                                    Toggle(text("Reverse order", "סדר הפוך"), isOn: $session.sefariaReverseSort)
                                } else {
                                    Picker(text("Sort", "מיון"), selection: $session.otzariaOrder) {
                                        ForEach(OtzariaSearchOrder.allCases, id: \.self) { order in
                                            Text(order.label).tag(order)
                                        }
                                    }
                                }
                            } label: {
                                Image(systemName: "arrow.up.arrow.down").frame(minWidth: 44, minHeight: 44)
                            }
                            .accessibilityLabel(text("Sort results", "מיון תוצאות"))
                            .accessibilityIdentifier("global-search-sort")
                        }
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
            }
            if isFilterVisible {
                HStack {
                    TextField(text("Filter loaded results by book name…", "סינון תוצאות שנטענו לפי שם הספר…"), text: $session.resultKitabFilter)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(Color.appCellBackground, in: .capsule)
                        .focused($filterFocused)
                        .submitLabel(.done)
                        .onSubmit { filterFocused = false }
                        .accessibilityIdentifier("global-search-result-filter")
                    Button(text("Done", "סיום")) {
                        session.resultKitabFilter = ""
                        showsFilter = false
                        filterFocused = false
                    }
                    .accessibilityIdentifier("global-search-result-filter-done")
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.appBackground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("global-search-results-header")
    }
}
