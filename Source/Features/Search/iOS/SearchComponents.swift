import SwiftUI

// MARK: - Search History Overlay

struct SearchHistoryOverlay: View {
    @Environment(\.isSearching) var isSearching
    @Environment(\.dismissSearch) var dismissSearch
    var session: UnifiedSearchSessionController? = nil
    @Bindable var viewModel: SearchViewModel
    var showsGlobalHistory = true
    @State var inputBarHeight: CGFloat = 0
    @Binding var isVisible: Bool?
    @State private var showingHelp: Bool = false
    @State private var isShowing = false
    @FocusState private var isDistanceFocused: Bool
    @ScaledMetric(relativeTo: .body) private var distanceFieldWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var distanceFieldHeight: CGFloat = 28

    private var shouldShow: Bool {
        if let session {
            return showingHelp || isVisible == true || isDistanceFocused ||
            (isSearching && isVisible == nil &&
             !session.isSearching && session.results.isEmpty)
        }
        return showingHelp || isVisible == true || isDistanceFocused ||
        (isSearching && isVisible == nil &&
         !viewModel.isSearching && viewModel.results.isEmpty)
    }

    var body: some View {
        Group {
            if shouldShow {
                VStack(spacing: 0) {
                    if showsGlobalHistory && !viewModel.searchHistory.isEmpty {
                        historyHeader
                        historyList
                    }
                    inputControls
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(Color.appBackground)
                .cornerRadius(12)
                .shadow(radius: 10)
                .padding(.horizontal)
                .padding(.vertical, inputBarHeight)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                ))
                .readInputBarHeight()
            }
        }
        .animation(
            .interpolatingSpring(stiffness: 250, damping: 24),
            value: isShowing
        )
        .onChange(of: shouldShow, initial: true) { _, newValue in
            isShowing = newValue
        }
        .onAppear {
            withAnimation(.interpolatingSpring(stiffness: 250, damping: 24)) {
                isShowing = shouldShow
            }
        }
    }

    private var historyHeader: some View {
        HStack {
            Button("Clear All", systemImage: "trash") {
                withAnimation(.easeOut(duration: 0.25)) {
                    viewModel.searchHistory.forEach { viewModel.removeFromHistory($0) }
                }
            }
            .font(.caption)

            Spacer()

            Text(.Library.history)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.appSecondaryBackground)
    }

    private var historyList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(viewModel.searchHistory.enumerated()), id: \.element) { index, historyQuery in
                    VStack(spacing: 0) {
                        Button(action: {
                            if let session {
                                session.query = historyQuery
                                viewModel.addToHistory(historyQuery)
                                session.runSearch()
                                isVisible = false
                            } else {
                                Task {
                                    viewModel.query = historyQuery
                                    viewModel.addToHistory(historyQuery)
                                    await viewModel.startSearch()
                                    isVisible = false
                                }
                            }
                        }) {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundColor(.secondary)
                                Text(historyQuery)
                                    .foregroundColor(.primary)
                                Spacer()
                                Image(systemName: "arrow.up.left")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .contentShape(Rectangle())
                            .padding(.horizontal)
                            .padding(.vertical, 10)
                        }
                        Divider()
                    }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .animation(
                        .easeOut(duration: 0.2).delay(Double(index) * 0.04),
                        value: viewModel.searchHistory
                    )
                }
            }
        }
        .frame(maxHeight: 260)
        .background(Color.appBackground)
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder
    private var inputControls: some View {
        if session == nil {
            legacyInputControls
        }
    }

    private var legacyInputControls: some View {
        HStack(spacing: 12) {
            Picker("Mode", selection: $viewModel.searchMode) {
                ForEach(SearchMode.allCases) { mode in
                    Image(systemName: SearchMode.imageNameForMode(mode))
                        .accessibilityLabel(mode.bookSearchName.text)
                        .tag(mode)
                }
            }
            .accessibilityIdentifier("book-search-mode")
            .controlSize(.regular)
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)

            if viewModel.searchMode == .near {
                TextField("10", value: $viewModel.nearDistance, format: .number)
                    .accessibilityIdentifier("book-search-near-distance")
                    .focused($isDistanceFocused)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .frame(width: distanceFieldWidth, height: distanceFieldHeight)
                    .background(Color.appCellBackground)
                    .cornerRadius(6)
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1))
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            Spacer()

            Button(action: { showingHelp = true }) {
                Label("Help", systemImage: "questionmark")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.foreground)
            }
            .popover(isPresented: $showingHelp) {
                BookSearchHelpView()
                    .frame(width: 300, height: 450)
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(Color.appBackground)
            }
        }
        .animation(
            .easeInOut(duration: 0.25)
                .delay(0.25),
            value: viewModel.searchMode
        )
        .prominentButtonStyleIfAvailable()
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

// MARK: - Unified Search Controls

struct UnifiedSearchAdvancedOptionsButton: View {
    @Bindable var session: UnifiedSearchSessionController
    @State private var isPresented = false

    var body: some View {
        Button(action: {
            isPresented = true
        }) {
            Image(systemName: "slider.horizontal.3")
                .foregroundStyle(.tint)
        }
        .accessibilityLabel("Advanced Options")
        .help("Advanced Options")
        .popover(isPresented: $isPresented) {
            SearchAdvancedOptionsView(session: session)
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
}

struct UnifiedSearchInputControls: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Bindable var session: UnifiedSearchSessionController
    @State private var showingHelp: Bool = false
    @FocusState private var isDistanceFocused: Bool
    @ScaledMetric(relativeTo: .body) private var distanceFieldWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var distanceFieldHeight: CGFloat = 28

    var body: some View {
        HStack(spacing: 12) {
            Picker("Scope", selection: Binding(
                get: { session.scope },
                set: { session.scope = $0 }
            )) {
                ForEach(session.availableScopes) { scope in
                    Text(scope.title).tag(scope)
                }
            }
            .controlSize(.regular)
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)

            if session.hasConfigurableOptions {
                if !session.isSefaria {
                    TextField("10", value: Binding(
                        get: { session.otzariaDistance },
                        set: { session.otzariaDistance = $0 }
                    ), format: .number)
                        .focused($isDistanceFocused)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: distanceFieldWidth, height: distanceFieldHeight)
                        .background(Color.appCellBackground)
                        .cornerRadius(6)
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 1))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    TextField("10", value: Binding(
                        get: { session.sefariaWordDistance },
                        set: { session.sefariaWordDistance = $0 }
                    ), format: .number)
                        .focused($isDistanceFocused)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .frame(width: distanceFieldWidth, height: distanceFieldHeight)
                        .background(Color.appCellBackground)
                        .cornerRadius(6)
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 1))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }

                if horizontalSizeClass == .compact {
                    UnifiedSearchAdvancedOptionsButton(session: session)
                }
            }

            Spacer()

            Button(action: { showingHelp = true }) {
                Label("Help", systemImage: "questionmark")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.foreground)
            }
            .popover(isPresented: $showingHelp) {
                SearchHelpView(isSefaria: session.isSefaria)
                    .frame(width: 320, height: 460)
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(Color.appBackground)
            }
        }
        .animation(
            .easeInOut(duration: 0.25)
            .delay(0.25),
            value: session.scope
        )
        .prominentButtonStyleIfAvailable()
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.appBackground)
    }
}

// MARK: - Search Input Bar

struct SearchInputBar: View {
    @Binding var text: String
    @FocusState var isFocused: Bool
    var focusBinding: FocusState<Bool>.Binding?
    @AppStorage("useDefaultTheme") private var useDefaultTheme: Bool = false
    var onSubmit: () -> Void

    init(
        text: Binding<String>,
        isFocused: FocusState<Bool> = FocusState(),
        focusBinding: FocusState<Bool>.Binding? = nil,
        onSubmit: @escaping () -> Void
    ) {
        self._text = text
        self._isFocused = isFocused
        self.focusBinding = focusBinding
        self.onSubmit = onSubmit
    }

    init(
        viewModel: SearchViewModel,
        isFocused: FocusState<Bool> = FocusState(),
        focusBinding: FocusState<Bool>.Binding? = nil,
        onSubmit: @escaping () -> Void
    ) {
        self._text = Binding(get: { viewModel.query }, set: { viewModel.query = $0 })
        self._isFocused = isFocused
        self.focusBinding = focusBinding
        self.onSubmit = onSubmit
    }

    var body: some View {
        TextField(
            "", text: $text,
            prompt: Text(.searchInSelectedBooks)
                .foregroundStyle(Color(useDefaultTheme ? .secondaryLabel : .iosTint))
        )
        .focused(focusBinding ?? $isFocused)
        .submitLabel(.go)
        .onSubmit(onSubmit)
        .padding(.leading, 20)
        .padding(.trailing, 44)
        .frame(height: 40)
        .background(Color.appCellBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(.secondary, lineWidth: 0.3)
        )
        .overlay(alignment: .trailing) {
            Button(action: onSubmit) {
                Image(systemName: "play.fill")
                    .foregroundStyle(Color(useDefaultTheme ? .secondaryLabel : .iosTint))
                    .padding(.trailing, 20)
            }
            .accessibilityLabel("Start Search")
            .help("Start Search")
        }
        .shadow(
            color: .black.opacity((focusBinding?.wrappedValue ?? isFocused) ? 0.15 : 0.1),
            radius: (focusBinding?.wrappedValue ?? isFocused) ? 8 : 15, x: 0, y: 2
        )
        .padding(.vertical)
        .padding(.horizontal, 20)
    }
}

// MARK: - Search modes of an open book

extension SearchMode {
    var bookSearchName: MaayanotName {
        switch self {
        case .phrase: .bookSearchPhrase
        case .contains: .bookSearchAllWords
        case .or: .bookSearchAnyWord
        case .near: .bookSearchNear
        }
    }
}

/// The original four-mode help, for the four modes of the picker beside it.
struct BookSearchHelpView: View {
    var body: some View {
        ThemeScrollView {
            ThemeVStack(alignment: .leading, spacing: 12) {
                Label(String(localized: "search.optionsHelpTitle"), systemImage: "questionmark.circle")
                    .font(.headline)
                    .padding(.bottom, 4)
                ForEach(SearchMode.allCases) { mode in
                    if mode != SearchMode.allCases.first { Divider() }
                    VStack(alignment: .leading, spacing: 4) {
                        Label(mode.bookSearchName.text, systemImage: SearchMode.imageNameForMode(mode))
                            .font(.subheadline).bold()
                        Text(mode.bookSearchName.summary ?? "")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding()
        }
    }
}

// MARK: - Search Help View

struct SearchHelpView: View {
    var isSefaria: Bool? = nil

    var body: some View {
        ThemeScrollView {
            ThemeVStack(alignment: .leading, spacing: 14) {
                Label(String(localized: "search.optionsHelpTitle"), systemImage: "questionmark.circle")
                    .font(.headline)
                    .padding(.bottom, 4)

                if isSefaria != true {
                    otzariaModesHelp
                }

                if isSefaria == nil {
                    Divider()
                }

                if isSefaria != false {
                    sefariaModesHelp
                }
            }
            .padding()
        }
        .environment(\.layoutDirection,
            LibraryPresentationPolicy.interfaceDirection() == .rightToLeft ? .rightToLeft : .leftToRight)
    }

    private var otzariaModesHelp: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isSefaria == nil {
                Text(String(localized: "\(MaayanotName.otzaria.text) Search Modes"))
                    .font(.subheadline)
                    .bold()
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label(MaayanotName.searchExact.text, systemImage: "text.quote")
                    .font(.subheadline).bold()
                Text(MaayanotName.searchExact.summary ?? "")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Label(MaayanotName.searchAdvanced.text, systemImage: "slider.horizontal.3")
                    .font(.subheadline).bold()
                Text(MaayanotName.searchAdvanced.summary ?? "")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Label(MaayanotName.searchFuzzy.text, systemImage: "character.bubble")
                    .font(.subheadline).bold()
                Text(MaayanotName.searchFuzzy.summary ?? "")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Label(MaayanotName.zayit.text, systemImage: "sparkles")
                    .font(.subheadline).bold()
                Text(MaayanotName.zayit.summary ?? "")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var sefariaModesHelp: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isSefaria == nil {
                Text(String(localized: "\(MaayanotName.sefaria.text) Search Modes"))
                    .font(.subheadline)
                    .bold()
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label(MaayanotName.searchExact.text, systemImage: "text.quote")
                    .font(.subheadline).bold()
                Text(String(localized: "Search for words or phrases exactly as entered."))
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Label(String(localized: "Lemmatized (Advanced)"), systemImage: "character.book.closed")
                    .font(.subheadline).bold()
                Text(String(localized: "Smart search that recognizes roots, grammatical forms, and variants using \(MaayanotName.sefaria.text)'s dictionary, with configurable word distance."))
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - View Modifiers

extension View {
    func prominentButtonStyleIfAvailable() -> some View {
        modifier(ProminentButtonStyle())
    }

    func hideTabBarWhenKeyboardShown() -> some View {
        modifier(HideTabBarWhenKeyboardShown())
    }

    func readInputBarHeight() -> some View {
        modifier(InputBarHeightReader())
    }
}

struct ProminentButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .buttonStyle(.glassProminent)
                .tint(.clear)
        } else {
            content
                .buttonStyle(.borderedProminent)
        }
    }
}

struct HideTabBarWhenKeyboardShown: ViewModifier {
    @State private var isKeyboardVisible = false

    func body(content: Content) -> some View {
        content
            .platformTabBarVisibility(hiddenOnPhone: isKeyboardVisible)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isKeyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isKeyboardVisible = false
            }
    }
}

struct InputBarHeightReader: ViewModifier {
    @State private var inputBarHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { inputBarHeight = geo.size.height }
                        .onChange(of: geo.size.height) { _, h in inputBarHeight = h }
                }
            }
    }
}

// MARK: - Search Toolbar

struct SearchToolbar: ToolbarContent {
    @Bindable var viewModel: SearchViewModel
    var onLeadingAction: (() -> Void)?
    var conditionalLeadingButton: Bool = true
    var showSortMenu: Bool = false
    var showSaveMenu: Bool = false
    var canSaveResults: Bool = true
    var sortKey: SearchSortKey = .bookTitle
    var sortAscending: Bool = true
    var onSortChange: ((SearchSortKey, Bool) -> Void)?
    var onSaveResults: (() -> Void)?
    var onSavedResults: (() -> Void)?
    var onSearchEverywhere: (() -> Void)?

    private var offersSaving: Bool {
        !viewModel.results.isEmpty && canSaveResults && onSaveResults != nil
    }

    var body: some ToolbarContent {
        // Leading
        if !conditionalLeadingButton ||
            (!viewModel.results.isEmpty && conditionalLeadingButton)
        {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .cancel, action: { onLeadingAction?() }) {
                    if conditionalLeadingButton {
                        Label(.close, systemImage: "xmark.circle")
                            .labelStyle(.iconOnly)
                    } else {
                        Label(.close, systemImage: "xmark.circle")
                            .labelStyle(.titleOnly)
                    }
                }
                .accessibilityLabel(.close)
                .help(.close)
            }
        }

        // leading
        if !conditionalLeadingButton,
           !viewModel.results.isEmpty
        {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: { viewModel.cleanUpState() }) {
                    Label("Done", systemImage: "xmark.circle")
                        .labelStyle(.iconOnly)
                }
                .accessibilityLabel("Done")
                .help("Done")
            }
        }

        // Search tab + Stop
        ToolbarItemGroup(placement: .topBarTrailing) {
            // Return and the field's magnifying glass start a search.
            if let onSearchEverywhere {
                Button(action: onSearchEverywhere) {
                    Label(MaayanotName.searchEverywhere.text, systemImage: "rectangle.and.text.magnifyingglass")
                }
                .help(MaayanotName.searchEverywhere.text)
                .accessibilityIdentifier("book-search-everywhere")
            }

            if viewModel.isSearching {
                Button(action: { viewModel.stopSearch() }) {
                    Image(systemName: "stop")
                        .foregroundColor(.red)
                }
                .accessibilityLabel("Stop Search")
                .help("Stop Search")
            } else if showSortMenu, !viewModel.results.isEmpty {
                sortMenu
            }
        }

        // Save menu, only when it has something to offer
        if showSaveMenu || offersSaving {
        CustomToolbarSpacer(placement: .topBarTrailing)

        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                if showSaveMenu {
                    Button(action: { onSavedResults?() }) {
                        Label(MaayanotName.savedResults.text, systemImage: "bookmark")
                    }
                }

                if offersSaving {
                    Button(action: { onSaveResults?() }) {
                        Label("Save Results", systemImage: "pencil.line")
                    }
                }
            } label: {
                Label(.moreOptions, systemImage: "ellipsis")
            }
            .accessibilityLabel("Search Options")
            .help("Search Options")
        }
        }
    }

    private var sortMenu: some View {
        Menu {
            ForEach(SearchSortKey.allCases, id: \.self) { key in
                Button {
                    if sortKey == key {
                        onSortChange?(key, !sortAscending)
                    } else {
                        onSortChange?(key, true)
                    }
                } label: {
                    // The chosen key shows its direction, the others their kind.
                    Label(
                        key.label,
                        systemImage: sortKey == key
                            ? (sortAscending ? "chevron.up" : "chevron.down")
                            : kindImage(key)
                    )
                }
            }
        } label: {
            Label("Sort By", systemImage: "arrow.up.arrow.down")
        }
    }

    private func kindImage(_ key: SearchSortKey) -> String {
        switch key {
        case .bookTitle: "book.closed"
        case .page: "book.pages.fill"
        case .part: "text.book.closed.fill"
        }
    }
}

// MARK: - Search Progress View

struct SearchProgressView: View {
    @Bindable var viewModel: SearchViewModel
    var showIntegrationState: Bool = true
    @Environment(iOSNavigationManager.self) var navigationManager: iOSNavigationManager

    var body: some View {
        let integrationStates = navigationManager.activeIntegrationStates
        if viewModel.isSearching || !integrationStates.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if viewModel.isSearching {
                    VStack(alignment: .leading, spacing: 4) {
                        if viewModel.totalRowsInTable > 0 {
                            ProgressView(
                                value: Double(viewModel.completedRowsInTable),
                                total: Double(viewModel.totalRowsInTable)
                            )
                            .progressViewStyle(.linear)
                        } else {
                            ProgressView()
                                .progressViewStyle(.linear)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                }
                if showIntegrationState {
                    ActiveIntegrationStatesView()
                }
            }
            .animation(
                .easeIn(duration: 0.25),
                value: viewModel.completedRowsInTable
            )
        }
    }
}


// MARK: - Unified Search Toolbar

struct UnifiedSearchToolbar: ToolbarContent {
    @Bindable var session: UnifiedSearchSessionController
    var onLeadingAction: (() -> Void)? = nil
    var showSortMenu: Bool = true
    var showSaveMenu: Bool = true
    var canSaveResults: Bool = true
    var onSaveResults: (() -> Void)? = nil
    var onSavedResults: (() -> Void)? = nil

    var body: some ToolbarContent {
        // Leading: Close / Clear
        if !session.results.isEmpty {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: {
                    if let onLeadingAction {
                        onLeadingAction()
                    } else {
                        session.clearResults()
                        session.query = ""
                    }
                }) {
                    Label(.close, systemImage: "xmark.circle")
                }
                .accessibilityLabel(.close)
                .help(.close)
            }
        }

        // Filter button
        ToolbarItem(placement: .topBarLeading) {
            Button(action: { session.showsBookFilterSheet = true }) {
                Label(
                    session.selectedBookIds.isEmpty ? "Filter" : "Filter (\(session.selectedBookIds.count))",
                    systemImage: session.selectedBookIds.isEmpty
                        ? "line.3.horizontal.decrease.circle"
                        : "line.3.horizontal.decrease.circle.fill"
                )
            }
            .accessibilityLabel("Filter Books")
            .help("Filter Books")
        }

        // Play/Stop + Sort
        ToolbarItemGroup(placement: .topBarTrailing) {
            if session.isSearching {
                Button(action: {
                    if session.isSefaria {
                        session.searchViewModel?.stopSearch()
                    }
                    session.isSearching = false
                }) {
                    Image(systemName: "stop.fill")
                        .foregroundColor(.red)
                }
                .accessibilityLabel("Stop Search")
                .help("Stop Search")
            } else {
                Button(action: { session.runSearch() }) {
                    Image(systemName: "play.fill")
                }
                .accessibilityLabel("Start Search")
                .help("Start Search")
            }

            if session.hasConfigurableOptions {
                UnifiedSearchAdvancedOptionsButton(session: session)
            }

            if showSortMenu, !session.results.isEmpty {
                sortMenu
            }
        }

        CustomToolbarSpacer(placement: .topBarTrailing)

        // Save menu
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                if showSaveMenu {
                    Button(action: { onSavedResults?() }) {
                        Label(MaayanotName.savedResults.text, systemImage: "bookmark")
                    }
                }

                if !session.results.isEmpty && canSaveResults {
                    Button(action: { onSaveResults?() }) {
                        Label("Save Results", systemImage: "pencil.line")
                    }
                }

                if !session.isSefaria {
                    Button(action: { session.showsSearchDataSheet = true }) {
                        Label("Search Data Status", systemImage: "internaldrive")
                    }
                }
            } label: {
                Label(.moreOptions, systemImage: "ellipsis")
            }
            .accessibilityLabel("More Options")
            .help("More Options")
        }
    }

    @ViewBuilder
    private var sortMenu: some View {
        if session.isSefaria {
            Menu {
                Toggle(isOn: Binding(
                    get: { session.sefariaSortOrder == .relevance },
                    set: { _ in
                        session.sefariaSortOrder = .relevance
                        session.runSearch()
                    }
                )) {
                    Label("Relevance", systemImage: "chart.bar")
                }
                Toggle(isOn: Binding(
                    get: { session.sefariaSortOrder == .canonical },
                    set: { _ in
                        session.sefariaSortOrder = .canonical
                        session.runSearch()
                    }
                )) {
                    Label("Canonical Order", systemImage: "list.number")
                }
                Toggle(isOn: Binding(
                    get: { session.sefariaSortOrder == .chronological },
                    set: { _ in
                        session.sefariaSortOrder = .chronological
                        session.runSearch()
                    }
                )) {
                    Label("Chronological", systemImage: "calendar.day.timeline.left")
                }

                Divider()

                Toggle(isOn: Binding(
                    get: { session.sefariaReverseSort },
                    set: {
                        session.sefariaReverseSort = $0
                        session.runSearch()
                    }
                )) {
                    Label("Reverse Order", systemImage: "arrow.up.arrow.down.circle")
                }
            } label: {
                Label("Sort By", systemImage: "arrow.up.arrow.down")
            }
        } else if session.scope != .zayit {
            Menu {
                Toggle(isOn: Binding(
                    get: { session.otzariaOrder == .catalogue },
                    set: { _ in
                        session.otzariaOrder = .catalogue
                        session.runSearch()
                    }
                )) {
                    Label("Canonical Order", systemImage: "list.number")
                }
                Toggle(isOn: Binding(
                    get: { session.otzariaOrder == .relevance },
                    set: { _ in
                        session.otzariaOrder = .relevance
                        session.runSearch()
                    }
                )) {
                    Label("Relevance", systemImage: "chart.bar")
                }
            } label: {
                Label("Sort By", systemImage: "arrow.up.arrow.down")
            }
        }
    }
}

// MARK: - Unified Search Progress View

struct UnifiedSearchProgressView: View {
    @Bindable var session: UnifiedSearchSessionController
    var showIntegrationState: Bool = true
    @Environment(iOSNavigationManager.self) var navigationManager: iOSNavigationManager

    var body: some View {
        let integrationStates = navigationManager.activeIntegrationStates
        if session.isSearching || !integrationStates.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if session.isSearching {
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                        Text(session.statusText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                }
                if showIntegrationState {
                    ActiveIntegrationStatesView()
                }
            }
            .animation(.easeIn(duration: 0.3), value: session.isSearching)
        }
    }
}

// MARK: - Search Advanced Options View
 
struct SearchAdvancedOptionsView: View {
    @Bindable var session: UnifiedSearchSessionController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if session.isSefaria {
                    sefariaOptionsSection
                } else {
                    otzariaOptionsSection
                }
            }
            .navigationTitle(String(localized: "Search Options"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) {
                        dismiss()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var sefariaOptionsSection: some View {
        Section(header: Text(String(localized: "\(MaayanotName.sefaria.text) Settings"))) {
            Picker(String(localized: "Match Mode"), systemImage: "text.badge.checkmark", selection: $session.sefariaMatchMode) {
                Label(String(localized: "Exact"), systemImage: "text.quote").tag(LibrarySearchMatchMode.exact)
                Label(String(localized: "Lemmatized (Grammatical Forms)"), systemImage: "character.book.closed").tag(LibrarySearchMatchMode.hebrewLemmatized)
            }

            Stepper(value: $session.sefariaWordDistance, in: 0...50) {
                Label("\(String(localized: "Maximum Word Distance")): \(session.sefariaWordDistance)", systemImage: "arrow.left.and.right")
            }

            Picker(String(localized: "Result Order"), systemImage: "arrow.up.arrow.down", selection: $session.sefariaSortOrder) {
                Label(String(localized: "Relevance"), systemImage: "chart.bar").tag(LibrarySearchSortOrder.relevance)
                Label(String(localized: "Canonical Order"), systemImage: "list.number").tag(LibrarySearchSortOrder.canonical)
                Label(String(localized: "Chronological"), systemImage: "calendar.day.timeline.left").tag(LibrarySearchSortOrder.chronological)
            }

            Toggle(String(localized: "Reverse Order"), systemImage: "arrow.up.arrow.down.circle", isOn: $session.sefariaReverseSort)
        }
    }

    @ViewBuilder
    private var otzariaOptionsSection: some View {
        Section(header: Text(String(localized: "Order and Sorting"))) {
            Picker(String(localized: "Result Order"), systemImage: "arrow.up.arrow.down", selection: $session.otzariaOrder) {
                ForEach(OtzariaSearchOrder.allCases, id: \.self) { order in
                    Label(order.label, systemImage: order.icon.systemName).tag(order)
                }
            }
        }

        Section(header: Text(String(localized: "Excluded Words"))) {
            TextField(String(localized: "Words to Exclude"), text: $session.otzariaNegativeQuery)
        }

        Section(header: Text(String(localized: "Distance and Matching"))) {
            Stepper(value: $session.otzariaDistance, in: 0...50) {
                Label("\(String(localized: "Word Distance")): \(session.otzariaDistance)", systemImage: "arrow.left.and.right")
            }

            Picker(String(localized: "Word Matching"), systemImage: "text.badge.checkmark", selection: $session.otzariaWordMatchMode) {
                ForEach(OtzariaWordMatchMode.allCases, id: \.self) { mode in
                    Label(mode.label, systemImage: mode.icon.systemName).tag(mode)
                }
            }

            if session.otzariaWordMatchMode == .atLeast {
                Stepper(value: $session.otzariaWordMatchCount, in: 1...20) {
                    Label("\(String(localized: "Words to Match")): \(session.otzariaWordMatchCount)", systemImage: "number")
                }
            }
        }

        Section(header: Text(String(localized: "Morphology and Grammar"))) {
            Toggle(String(localized: "Prefixes"), systemImage: "text.append", isOn: $session.otzariaEnablesPrefixes)
            Toggle(String(localized: "Suffixes"), systemImage: "text.insert", isOn: $session.otzariaEnablesSuffixes)
            Toggle(String(localized: "Spelling Variants"), systemImage: "character.cursor.ibeam", isOn: $session.otzariaEnablesSpellingVariants)
            Toggle(String(localized: "Aramaic (Translation and Suffixes)"), systemImage: "character.bubble", isOn: $session.otzariaEnablesAramaic)
            Toggle(String(localized: "Ignore Quotation Marks and Acronyms"), systemImage: "quote.opening", isOn: $session.otzariaIgnoresQuotes)
            Toggle(String(localized: "Match Vowels"), systemImage: "textformat.abc.dottedunderline", isOn: $session.otzariaMatchNikud)
            Toggle(String(localized: "Match Cantillation"), systemImage: "music.note", isOn: $session.otzariaMatchTaamim)
        }

        Section(header: Text(String(localized: "Additional Advanced Settings"))) {
            TextField(String(localized: "Custom Spacing"), text: $session.otzariaCustomSpacingText)
            TextField(String(localized: "Alternative Words"), text: $session.otzariaAlternativeWordsText)
        }
    }
}

typealias UnifiedSearchAdvancedOptionsSheet = SearchAdvancedOptionsView


