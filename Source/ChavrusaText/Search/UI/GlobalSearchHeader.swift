import SwiftUI

struct GlobalSearchHeader: View {
    @Bindable var session: UnifiedSearchSessionController
    let motion: GlobalSearchMotion
    @Environment(\.globalSearchBookChooser) private var showBookSidebar
    let onSubmit: () -> Void
    private var text: StudyWorkspaceText { .appLanguage }

    var body: some View {
        VStack(spacing: 10) {
            // System search field + existing popover options button right beside it.
            HStack(spacing: 12) {
                // The magnifier circles from the search's start until its answer
                // is seen, which is later than the engine's end (SearchLayers).
                NativeGlobalSearchField(text: $session.query, isSearching: session.searchLayers(motion.phase).lensMoves,
                                        onSubmit: onSubmit)
                    .frame(maxWidth: .infinity)
                Button {
                    session.showsAdvancedOptions = true
                } label: {
                    Image(icon: .searchOptions)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(text("Search options", "אפשרויות חיפוש"))
                .accessibilityIdentifier("global-search-options")
                .popover(isPresented: $session.showsAdvancedOptions) {
                    GlobalSearchAdvancedOptionsContent(session: session)
                        .frame(
                            minWidth: 320,
                            idealWidth: 360,
                            minHeight: 400,
                            idealHeight: 520
                        )
                        .presentationCompactAdaptation(.popover)
                        .presentationBackground(Color.appBackground)
                }
            }

            // Single compact native control row below the search field:
            // Book filter, Sort menu, and Search Mode menu.
            // In large text a control that does not fit goes to the next line. In a row
            // that scrolled sideways the search mode was cut off at the screen's edge.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    bookFilter
                    sortMenu
                    Spacer(minLength: 8)
                    modeMenu
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        bookFilter
                        sortMenu
                    }
                    modeMenu
                }
                VStack(alignment: .leading, spacing: 10) {
                    bookFilter
                    sortMenu
                    modeMenu
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.primary)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.appBackground)
        .themeTint()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("global-search-header")
    }

    private var bookFilter: some View {
        Button {
            if let showBookSidebar { showBookSidebar() }
            else { session.showsBookFilterSheet = true }
        } label: {
            Label(
                session.selectedBookIds.isEmpty ? text(.allBooks) : session.selectedBookIds.count == 1 ? text("One book", "ספר אחד")
                    : text("\(session.selectedBookIds.count) books", "\(session.selectedBookIds.count) ספרים"),
                icon: .filter
            )
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityIdentifier("global-search-books")
    }

    @ViewBuilder
    private var sortMenu: some View {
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
                Label(text("Sort", "מיון"), icon: .sort)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel(text("Sort results", "מיון תוצאות"))
            .accessibilityIdentifier("global-search-header-sort")
        }
    }

    private var modeMenu: some View {
        Menu {
            ForEach(session.availableScopes) { scope in
                Button {
                    session.scope = scope
                } label: {
                    if session.scope == scope { Label(scope.title, icon: .selected) }
                    else { Text(scope.title) }
                }
                .accessibilityIdentifier("global-search-mode-\(scope.rawValue)")
            }
        } label: {
            Label(session.scope.title, icon: .expand)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityLabel(text("Search mode", "שיטת חיפוש"))
        .accessibilityValue(session.scope.title)
        .accessibilityIdentifier("global-search-mode")
    }
}
