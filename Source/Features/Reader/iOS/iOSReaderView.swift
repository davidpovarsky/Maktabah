//
//  iOSReaderView.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 15/05/26.
//

import SwiftUI
import OSLog

// Keep conditional toolbar modifiers local to the reader. Both Expo and
// Hanlin export a View.if overload with the same unlabeled signature.
private extension View {
    @ViewBuilder
    func readerModifier<Content: View>(when condition: Bool, transform: (Self) -> Content) -> some View {
        if condition { transform(self) } else { self }
    }
}

struct iOSReaderView: View {
    let book: BooksData
    let initialContentId: Int?
    let onShowTableOfContents: (() -> Void)?
    private let columnVisibility: Binding<NavigationSplitViewVisibility>?

    var viewModel: ReaderViewModel
    var textViewState = TextViewState.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.chavrusaReaderSidebar) private var sidebarCoordinator
    @Environment(\.readerSystemTabReveal) private var readerSystemTabReveal
    @Environment(\.maayanotReturnToLibrary) private var returnToLibrary
    @Environment(\.readerPresentsStudyProfiles) private var presentStudyProfiles
    @Environment(\.exact9401Workspace) private var studyWorkspace
    @Environment(\.readerBottomBarInset) private var bottomBarInset
    @Environment(\.maayanotReaderHasLanded) private var showsBarButtons
    @Environment(\.readerHasRoomForStudyButtons) private var showsStudyButtons
    @Environment(\.locale) private var readerLocale
    @Environment(iOSNavigationManager.self) var bManager

    var isRegularLayout: Bool {
        horizontalSizeClass == .regular
    }

    var ipad: Bool {
        MaayanotApp.isIpad
    }

    @State private var showingBookInfo = false
    @State private var noteWindow = MaayanotShortcutNoteWindow()
    @State private var showingBookAnnotations = false
    /// Read only by the window itself, so opening it does not draw the page again.
    @State private var meetingWindow = ReaderMeetingWindow()
    @State private var showingOptions = false
    @State private var showingAnnotationActionSheet = false
    @State private var showingSearch = false
    @State private var tappedAnnotationId: Int64?
    @State private var isReading = false
    @State private var readerWidth: CGFloat = 0
    @ObservedObject private var annotationRefreshCoordinator = ReaderAnnotationRefreshCoordinator.shared

    init(
        book: BooksData,
        viewModel: ReaderViewModel? = nil,
        initialContentId: Int? = nil,
        columnVisibility: Binding<NavigationSplitViewVisibility>? = nil,
        onShowTableOfContents: (() -> Void)? = nil
    ) {
        self.book = book
        self.initialContentId = initialContentId
        self.columnVisibility = columnVisibility
        self.onShowTableOfContents = onShowTableOfContents
        self.viewModel = viewModel ?? ReaderViewModel(book: book)
    }

    init(
        book: BooksData,
        viewModel: ReaderViewModel? = nil,
        initialContentId: Int? = nil,
        onShowTableOfContents: (() -> Void)? = nil,
        columnVisibility: Binding<NavigationSplitViewVisibility>? = nil
    ) {
        self.init(
            book: book,
            viewModel: viewModel,
            initialContentId: initialContentId,
            columnVisibility: columnVisibility,
            onShowTableOfContents: onShowTableOfContents
        )
    }

    private var shouldShowPrimarySidebarButton: Bool {
        guard MaayanotApp.isIpad else { return false }

        // iPadOS 27 restores the native NavigationSplitView sidebar toggle.
        // Keep the manual fallback only for iPadOS 26 and earlier.
        if #available(iOS 27.0, *) {
            return false
        }

        guard let columnVisibility else { return false }
        return columnVisibility.wrappedValue == .detailOnly
    }

    private func showPrimarySidebar() {
        columnVisibility?.wrappedValue = .all
    }

    private var tableOfContentsIsPresented: Bool {
        guard let columnVisibility else { return false }
        if let sidebarCoordinator {
            return sidebarCoordinator.page == .contents && columnVisibility.wrappedValue != .detailOnly
        }
        return columnVisibility.wrappedValue != .detailOnly
    }

    private func toggleTableOfContents() {
        if tableOfContentsIsPresented {
            columnVisibility?.wrappedValue = .detailOnly
        } else {
            onShowTableOfContents?()
        }
    }

    var backgroundColor: Color {
        textViewState.backgroundColor.color
    }

    var isDarkMode: Bool {
        textViewState.isDarkMode
    }

    private func displayUnitTitle(_ mode: OtzariaUnitMode) -> String {
        let text = StudyWorkspaceText(locale: readerLocale)
        return switch mode {
        case .line: text("Line", "שורה")
        case .paragraph: text("Paragraph", "פסקה")
        case .chapter: text("Chapter", "פרק")
        }
    }

    private func displayUnitSymbol(_ mode: OtzariaUnitMode) -> String {
        switch mode {
        case .line: "text.line.first.and.arrowtriangle.forward"
        case .paragraph: "paragraphsign"
        case .chapter: "text.book.closed.fill"
        }
    }

    private var displayUnitMenu: some View {
        Menu {
            ForEach(viewModel.otzariaAvailableUnitModes) { option in
                // A switch shows its tick beside the icon; the tick as the row's own icon would hide it.
                Toggle(displayUnitTitle(option.mode), systemImage: displayUnitSymbol(option.mode), isOn: Binding(
                    get: { option.mode == viewModel.otzariaUnitMode },
                    set: { _ in viewModel.setOtzariaUnitMode(option.mode) }
                ))
                .accessibilityIdentifier("reader-display-unit-\(option.mode.storageValue)")
            }
        } label: {
            Label("Display by", systemImage: "text.badge.checkmark")
        }
        .accessibilityIdentifier("reader-display-unit-menu")
    }

    private var clearSearchHighlightButton: some View {
        Button(String(localized: "Clear Search Highlights"), icon: .cancel) { viewModel.clearSearchHighlight() }
            .accessibilityIdentifier("reader.clear_search_highlight_button")
            .help(String(localized: "Clear Search Highlights"))
    }

    private var moreActionsMenu: some View {
        Menu {
            // The iPhone's bar has room for the book's name only without these two buttons (owner's decision).
            if !ipad {
                Button {
                    // As the rows below: a sheet asked for while the menu closes may not open.
                    DispatchQueue.main.async { showingSearch = true }
                } label: {
                    Label(String(localized: "Search In Book"), systemImage: "magnifyingglass")
                }
                .accessibilityIdentifier("reader-search-in-book")
                if viewModel.hasActiveSearchHighlight {
                    clearSearchHighlightButton
                }
                Divider()
            }

            Button(action: {
                DispatchQueue.main.async {
                    showingOptions = true
                }
            }) {
                Label("View Options", systemImage: "textformat")
            }
            .accessibilityIdentifier("reader-text-options")
            .accessibilityLabel(String(localized: "Text Options"))
            .help(String(localized: "Text Options"))

            if !showsStudyButtons {
                LibraryStudyLayoutMenu(viewModel: viewModel)
            }

            if !viewModel.otzariaAvailableUnitModes.isEmpty {
                displayUnitMenu
            }

            #if canImport(iTorahCommunicationKit) && !MAKTABAH_EXTENSION
            Button(action: {
                DispatchQueue.main.async {
                    meetingWindow.isPresented = true
                }
            }) {
                Label(StudyWorkspaceText(locale: readerLocale)(.chavruta), systemImage: "person.2")
            }
            .accessibilityIdentifier("reader-chavrusa-button")
            #endif

            Button(action: {
                DispatchQueue.main.async {
                    showingBookInfo = true
                }
            }) {
                Label(.Library.bookInfo, systemImage: "info.circle")
            }
            .accessibilityLabel(String(localized: .Library.bookInfo))
            .help(String(localized: .Library.bookInfo))

            Button {
                // As the other rows: the menu closes before another app comes up.
                DispatchQueue.main.async {
                    MaayanotShortcutNote.write(source: viewModel.getCopyCitation(),
                                               locator: MaayanotShortcutNote.locator(of: nil, in: viewModel),
                                               in: noteWindow.scene)
                }
            } label: {
                Label(MaayanotShortcutNote.title(StudyWorkspaceText(locale: readerLocale)), icon: .noteElsewhere)
            }
            .accessibilityIdentifier("reader-shortcut-note-menu")

            if let presentStudyProfiles {
                Divider()
                Button {
                    sidebarCoordinator?.presentLibrarySearch()
                } label: {
                    Label(StudyWorkspaceText(locale: readerLocale)("Find a Book", "חיפוש ספר בספרייה"), systemImage: "books.vertical")
                }
                .accessibilityIdentifier("reader-command-palette-launcher")
                Button { bManager.showingTabsList = true } label: {
                    Label(String(localized: "Opened Books"), systemImage: "square.on.square")
                }
                .accessibilityIdentifier("reader-open-tabs-menu")
                if let studyWorkspace, !showsStudyButtons {
                    StudyProfileMenu(workspace: studyWorkspace, manager: bManager, isMenuRow: true, onManage: presentStudyProfiles)
                }
            }

            MaayanotHanlinReaderMenuRow()

            // Marks made on another edition whose words are not on this page: kept, and listed with the notes.
            if !viewModel.unplacedAnnotations.isEmpty {
                Section {
                    Button { DispatchQueue.main.async { showingBookAnnotations = true } } label: {
                        Label(String(localized: "Marks from another edition: \(viewModel.unplacedAnnotations.count)"),
                              icon: .highlight)
                    }
                    .accessibilityIdentifier("reader-unplaced-marks")
                }
            }
        } label: {
            Label("More Reader Actions", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("reader-more-menu")
        .popover(isPresented: $showingOptions) {
            ViewOptionsView(readerViewModel: viewModel)
                .frame(width: 300, height: 500)
                .presentationCompactAdaptation(.popover)
        }
        .popover(isPresented: $showingBookInfo) {
            iOSBookInfoCardView(book: book, reader: viewModel)
                .presentationCompactAdaptation(.popover)
                .preferredColorScheme(isDarkMode ? .dark : .light)
        }
    }

    var body: some View {
        LibraryStudyReaderHost(viewModel: viewModel, meetingWindow: meetingWindow) {
            _ReaderTextContentView(
                book: book,
                viewModel: viewModel,
                textViewState: textViewState,
                annotationRevision: annotationRefreshCoordinator.revision,
                tappedAnnotationId: $tappedAnnotationId,
                showingAnnotationActionSheet: $showingAnnotationActionSheet
            )
            .equatable()
            .overlay { ReaderLoadingOverlay(viewModel: viewModel, paper: backgroundColor) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { readerWidth = $0 }
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .navigationTitle(book.shownTitle)
        .navigationBarTitleDisplayMode(.inline)
        // A hosted tablet Reader inherits the native TabView's one policy
        // owner. Do not publish a conflicting always-visible preference.
        .readerModifier(when: readerSystemTabReveal == nil, transform: { view in
            view.platformTabBarVisibility(hiddenOnPhone: true)
        })
        .background(backgroundColor.ignoresSafeArea())
        .background { MaayanotShortcutNoteAnchor(window: noteWindow).accessibilityHidden(true) }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .bottomBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .readerModifier(when: !MaayanotApp.isIpad, transform: { view in
            view.toolbarVisibility(
                isReading ? .hidden : .visible,
                for: .navigationBar, .bottomBar
            )
        })
        .onTapGesture {
            if let reveal = readerSystemTabReveal, reveal.wrappedValue {
                reveal.wrappedValue = false
                return
            }
            guard viewModel.studyLayoutPreferences.mode == .book else { return }
            withAnimation(.easeInOut) {
                isReading.toggle()
            }
        }
        .onChange(of: viewModel.studyLayoutPreferences.mode) { _, _ in isReading = false }
        .toolbar {
            if let returnToLibrary {
                ToolbarItem(placement: .topBarLeading) {
                    MaayanotReaderBackToLibraryButton(onReturnToLibrary: returnToLibrary)
                }
            }
            if shouldShowPrimarySidebarButton {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation {
                            showPrimarySidebar()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .accessibilityLabel(String(localized: "Show Sidebar"))
                    .help(String(localized: "Show Sidebar"))
                }
            }

            // The two study choices the owner wants always in sight. A narrow
            // reader keeps them in the "…" menu instead.
            if showsStudyButtons {
                ToolbarItemGroup(placement: .topBarLeading) {
                    LibraryStudyLayoutMenu(viewModel: viewModel)
                    if let studyWorkspace, let presentStudyProfiles {
                        StudyProfileMenu(workspace: studyWorkspace, manager: bManager, usesNativeToolbar: true, onManage: presentStudyProfiles)
                    }
                }
            }

            // The iPhone has it in the "…" menu.
            if ipad {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: {
                        showingSearch = true
                    }) {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel(String(localized: "Search"))
                    .help(String(localized: "Search"))
                }
            }

            if ipad, viewModel.hasActiveSearchHighlight {
                ToolbarItem(placement: .topBarTrailing) {
                    clearSearchHighlightButton.labelStyle(.iconOnly)
                }
            }

            if !isRegularLayout && !ipad {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        bManager.showingTabsList.toggle()
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(lineWidth: 1.5)
                                .frame(width: 20, height: 20)
                            Text("\(max(1, bManager.openTabs.count))")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(String(localized: "Opened Books"))
                    .help(String(localized: "Opened Books"))
                    .accessibilityIdentifier("reader-open-tabs-button")
                }
            }

            ToolbarItem(placement: .topBarTrailing) {
                moreActionsMenu
            }

            if bottomBarInset > 0 {
                ToolbarItem(placement: .bottomBar) {
                    Color.clear.frame(width: bottomBarInset, height: 1).accessibilityHidden(true)
                }
                .readerSourceGlassBackground()
            }

            if showsBarButtons {
                ToolbarItemGroup(placement: .bottomBar) {
                    iOSReaderBottomToolbarView(
                        viewModel: viewModel,
                        onShowTableOfContents: toggleTableOfContents,
                        tableOfContentsIsPresented: tableOfContentsIsPresented,
                        readerWidth: readerWidth,
                        showingAnnotationsList: $showingBookAnnotations
                    )
                }
            } else {
                // UIKit draws this bar outside the moving page, so its buttons would stand over the screen the
                // book comes from. The empty item keeps the bar's height, and so the text in its place.
                ToolbarItem(placement: .bottomBar) {
                    Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                }
                .readerSourceGlassBackground()
            }
        }
        .onChange(of: showingOptions) { _, newValue in
            viewModel.isShowingOptionsPopover = newValue
        }
        .onChange(of: showingSearch) { _, newValue in
            viewModel.isShowingSearchSheet = newValue
        }
        .onChange(of: initialContentId) { _, newValue in
            if viewModel.contentText.isEmpty {
                viewModel.loadInitialContent(initialContentId: newValue)
            }
        }
        .onAppear {
            viewModel.needsScrollRestore = true
        }
        .onDisappear {
            viewModel.saveCurrentState()
        }
        .sheet(isPresented: $showingSearch) {
            if let book = viewModel.currentBook {
                iOSBookSearchView(
                    book: book,
                    onSelect: { result, query in
                        viewModel.searchPassage = result.foundPassage(query: query)
                        viewModel.didSelectSearch(result: result, query: query)
                        showingSearch = false
                    },
                    viewModel: viewModel.searchViewModel
                )
            }
        }
        .sheet(isPresented: $showingBookAnnotations) {
            if let book = viewModel.currentBook {
                iOSBookAnnotationsView(
                    bookId: book.id,
                    viewModel: viewModel.bookAnnotationsViewModel,
                    onSelect: { ann in
                        viewModel.didSelectAnnotation(ann)
                        showingBookAnnotations = false
                    },
                    onUpdate: { updated in
                        if LibraryStudyAnnotationScope.isStudyRecord(updated.ckRecordId) {
                            guard let id = updated.id,
                                  let original = viewModel.annotationStore.loadAnnotationById(id),
                                  original.id == updated.id,
                                  original.bkId == updated.bkId,
                                  original.contentId == updated.contentId,
                                  original.backendLocator == updated.backendLocator,
                                  original.ckRecordId.map({ Array($0.utf8) }) == updated.ckRecordId.map({ Array($0.utf8) }),
                                  original.range == updated.range,
                                  original.rangeDiacritics == updated.rangeDiacritics else {
                                throw LibraryStudyAnnotationActions.stale()
                            }
                            var merged = original
                            merged.note = updated.note
                            merged.tags = updated.tags
                            merged.colorHex = updated.colorHex
                            merged.type = updated.type
                            try LibraryStudyAnnotationActions.update(merged, original: original)
                            viewModel.loadAnnotations()
                        } else {
                            try viewModel.annotationStore.updateAnnotation(updated)
                            viewModel.loadAnnotations()
                            ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
                        }
                    },
                    onDelete: { ann in
                        if let id = ann.id {
                            try viewModel.deleteAnnotation(id: id)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: Binding(
            get: { showingAnnotationActionSheet && tappedAnnotationId != nil },
            set: { if !$0 { showingAnnotationActionSheet = false; tappedAnnotationId = nil } }
        )) {
            if let id = tappedAnnotationId, let ann = viewModel.currentAnnotations.first(where: { $0.id == id }) {
                iOSAnnotationEditorSheet(
                    annotation: ann,
                    onSave: { updatedAnn in
                        try viewModel.updateAnnotation(updatedAnn)
                        NotificationCenter.default.post(name: .torahInspectorNotesDidChange, object: nil)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    },
                    onDelete: { idToDelete in
                        try viewModel.deleteAnnotation(id: idToDelete)
                        NotificationCenter.default.post(name: .torahInspectorNotesDidChange, object: nil)
                        UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    }
                )
                .presentationDetents([.medium, .large])
            }
        }
    }
}

// MARK: - Isolated Text Content View

/// Extracted to its own struct so that `@State` sheet toggles in `iOSReaderView`
/// don't invalidate the `UIViewRepresentable` body and trigger `updateUIView`.
private struct _ReaderTextContentView: View {
    let book: BooksData
    var viewModel: ReaderViewModel
    var textViewState: TextViewState
    var annotationRevision: UInt64 = 0
    @Binding var tappedAnnotationId: Int64?
    @Binding var showingAnnotationActionSheet: Bool
    @Environment(\.readerSystemTabReveal) private var readerSystemTabReveal
    @State private var barInsets = EdgeInsets()

    var body: some View {
        @Bindable var viewModel = viewModel
        iOSIbarotTextView(
            text: $viewModel.contentText,
            annotations: viewModel.currentAnnotations,
            searchEvent: viewModel.searchEvent,
            annotationEvent: viewModel.annotationEvent,
            targetAnnotation: viewModel.targetAnnotation,
            selectedSegmentRange: viewModel.selectedSegmentRange,
            // A translation shown as the main text (English, say) reads left to right.
            isMultiLanguage: viewModel.usesNaturalReaderTextDirection
                || !ArabicTextRenderer.startsRightToLeft(viewModel.contentText),
            isImported: viewModel.backendRenderModel == nil && book.isImported,
            enhancedUnderline: textViewState.enhancedUnderline,
            viewModel: viewModel,
            onAddAnnotation: { range, mode, sourceText, color in
                do {
                    try viewModel.addAnnotation(in: range, mode: mode, sourceText: sourceText, color: color)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } catch {
                    Logger.reader.error("Failed to add annotation: \(error.localizedDescription, privacy: .public)")
                    ReaderAnnotationRefreshCoordinator.shared.recordError(error)
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            },
            onTapAnnotation: { annId in
                tappedAnnotationId = annId
                showingAnnotationActionSheet = true
            },
            onTapTextCharacterIndex: { index in
                // Use the original TextKit tap callback as well as the host's
                // gesture; preserve text selection and all reader actions.
                if let reveal = readerSystemTabReveal, reveal.wrappedValue {
                    reveal.wrappedValue = false
                }
                viewModel.didTapReaderText(at: index)
            },
            onManualScrollAwayFromSearchResult: {
                viewModel.clearSearchHighlight()
            },
            onNavigateNext: { viewModel.goToNextPage() },
            onNavigatePrev: { viewModel.goToPrevPage(landsAtEnd: true) },
            barInsets: barInsets
        )
        .ignoresSafeArea(edges: .vertical)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Inside the library's stack UIKit does not report the reader's bars to
        // the text view, so it gets them from the layout that does know them.
        .background {
            Color.clear.onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { barInsets = $0 }
        }
    }
}

extension _ReaderTextContentView: @MainActor Equatable {
    static func == (lhs: _ReaderTextContentView, rhs: _ReaderTextContentView) -> Bool {
        lhs.annotationRevision == rhs.annotationRevision &&
            lhs.book.id == rhs.book.id &&
            lhs.viewModel === rhs.viewModel &&
            !rhs.viewModel.needsScrollRestore &&
            lhs.viewModel.currentContentId == rhs.viewModel.currentContentId &&
            lhs.viewModel.contentText == rhs.viewModel.contentText &&
            lhs.viewModel.currentAnnotations == rhs.viewModel.currentAnnotations &&
            lhs.viewModel.searchEvent == rhs.viewModel.searchEvent &&
            lhs.viewModel.annotationEvent == rhs.viewModel.annotationEvent &&
            lhs.viewModel.selectedSegmentRange == rhs.viewModel.selectedSegmentRange &&
            lhs.viewModel.targetAnnotation == rhs.viewModel.targetAnnotation &&
            lhs.textViewState.showHarakat == rhs.textViewState.showHarakat &&
            lhs.textViewState.enhancedUnderline == rhs.textViewState.enhancedUnderline &&
            lhs.textViewState.fontName == rhs.textViewState.fontName &&
            lhs.textViewState.fontSize == rhs.textViewState.fontSize &&
            lhs.textViewState.lineHeight == rhs.textViewState.lineHeight &&
            lhs.textViewState.backgroundColorIndex == rhs.textViewState.backgroundColorIndex
    }
}

#if os(iOS)
/// What the page shows while its text is not there yet (FORK_DECISIONS: reader loading state).
enum ReaderLoadingPhase: Equatable {
    case text, waiting, failed(String), missingBook

    static func of(contentIsEmpty: Bool, state: ViewModelState, savedTab: UnopenedSavedTab? = nil) -> ReaderLoadingPhase {
        if case .error(let message) = state {
            if savedTab?.bookIsMissing == true { return .missingBook }
            // Until it is known whether the book is gone, the page goes on loading.
            return savedTab?.reasonIsUnknown == true ? .waiting : .failed(message)
        }
        return contentIsEmpty ? .waiting : .text
    }
}

/// An online book can take seconds to arrive. Without this the page stayed
/// empty and a tap looked lost; a failure showed only as page text.
struct ReaderLoadingOverlay: View {
    let viewModel: ReaderViewModel
    let paper: Color
    @Environment(\.locale) private var locale
    @State private var spinnerDue = false

    /// A spinner that flashes for a quick load is noise; show it only after this.
    static let spinnerDelay: Duration = .milliseconds(300)

    var body: some View {
        let phase = ReaderLoadingPhase.of(contentIsEmpty: viewModel.contentText.isEmpty, state: viewModel.state,
                                          savedTab: viewModel.unopenedTab)
        let text = StudyWorkspaceText(locale: locale)
        // A real base view, so the task below runs in every phase (a Group of
        // EmptyView alone has no view to attach it to); it passes touches on.
        ZStack {
            Color.clear.allowsHitTesting(false)
            switch phase {
            case .text:
                EmptyView()
            case .waiting:
                if spinnerDue {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(paper)
                        .accessibilityLabel(text("Loading the text", "טוען את הטקסט"))
                } else if !viewModel.contentText.isEmpty {
                    paper // a failed load writes its message into the page text, which must not flash here
                }
            case .failed(let message):
                VStack(spacing: 12) {
                    Text(text("The text could not be loaded", "לא הצלחנו לטעון את הטקסט")).font(.headline)
                    Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button(text("Try Again", "ניסיון נוסף"), systemImage: "arrow.clockwise") { retry() }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("reader-load-retry")
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(paper)
            case .missingBook:
                VStack(spacing: 12) {
                    Text(text("This book isn't in this library", "הספר הזה לא נמצא בספרייה הזו")).font(.headline)
                    Text(text("Your tab and your place are saved. If the book comes back to this library, it will open where you stopped.",
                              "הלשונית והמקום שבו עצרתם נשמרו. אם הספר יחזור לספרייה הזו, הוא ייפתח באותו מקום."))
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(paper)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("reader-missing-book")
            }
        }
        .task(id: phase) {
            spinnerDue = false
            guard phase == .waiting else { return }
            try? await Task.sleep(for: Self.spinnerDelay)
            if !Task.isCancelled { spinnerDue = true }
        }
        .task(id: viewModel.savedBookNeedsLookup) { await viewModel.checkWhetherSavedBookIsMissing() }
    }

    private func retry() {
        viewModel.state = .loading
        viewModel.contentText = ""
        if let destination = viewModel.currentDestination {
            viewModel.loadBackendContent(destination)
        } else {
            viewModel.loadInitialContent()
        }
    }
}
#endif
