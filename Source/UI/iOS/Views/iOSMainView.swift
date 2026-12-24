import SwiftUI
import CoreSpotlight

enum iOSTab: Int, CaseIterable, Identifiable {
    case viewer = 0
    case textSearch = 1
    case zayitSearch = 2
    case search = 3
    case author = 4
    case annotations = 5
    case history = 6

    static var allCases: [iOSTab] {
        [.viewer, .search, .author, .annotations, .history]
    }

    var id: Int {
        rawValue
    }

    var canonical: iOSTab {
        switch self {
        case .textSearch, .zayitSearch: .search
        default: self
        }
    }

    var title: String {
        switch self {
        case .viewer: MaayanotName.library.text
        case .search, .textSearch, .zayitSearch: MaayanotName.search.text
        case .author: MaayanotName.narrators.text
        case .annotations: MaayanotName.annotations.text
        case .history: MaayanotName.history.text
        }
    }

    var icon: String {
        switch self {
        case .viewer: "books.vertical.fill"
        case .search, .textSearch, .zayitSearch: "magnifyingglass"
        case .author: "person.text.rectangle.fill"
        case .annotations: "quote.closing"
        case .history: "clock.fill"
        }
    }

    var appMode: AppMode {
        switch self {
        case .viewer: .viewer
        case .search, .textSearch, .zayitSearch: .search
        case .author: .narrator
        case .annotations: .annotations
        case .history: .history
        }
    }

    func isAvailable(for capabilities: BackendCapabilities) -> Bool {
        switch canonical {
        case .search: capabilities.contains(.search)
        case .author: capabilities.contains(.authors)
        default: true
        }
    }

    init(appMode: AppMode) {
        switch appMode {
        case .viewer: self = .viewer
        case .search: self = .search
        case .narrator: self = .author
        case .annotations: self = .annotations
        case .history: self = .history
        }
    }
}

// MARK: - Main View

struct iOSMainView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var navigationManager: iOSNavigationManager
    @State private var selectedTab: iOSTab
    @State private var nativeRootPublications = MaktabahNativeRootPublicationSource()
    @State private var spotlightRouter = MaktabahSpotlightRouter()
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var showSettings = false
    @State private var sidebar = ReaderSidebarPageCoordinator()
    @State private var sefariaEmbeddedAcceptanceResult: String?
    @Bindable var donationManager = DonationManager.shared

    // Restore the global destination before TabView creates its first native
    // container. Switching from a temporary Reader in onAppear can leave the
    // restored split view with the Reader's initial tab-bar safe-area layout.
    private let libraryOnly: Bool

    init(libraryOnly: Bool = false) {
        self.libraryOnly = libraryOnly
        let manager = iOSNavigationManager()
        manager.temporaryLibrarySession = libraryOnly
        let savedTab = iOSTab(rawValue: UserDefaults.standard.integer(forKey: "lastSelectedTab")) ?? .viewer
        // An open book comes back with its own screen, which need not be the last tab: a change of tab is saved
        // at once there, and in the session only with its next save.
        let restoredTab = manager.prepareReaderRestore().map(iOSTab.init(appMode:))
        let canonicalTab: iOSTab = libraryOnly ? .viewer : restoredTab ?? savedTab.canonical
        let initialTab = canonicalTab.isAvailable(for: BackendCoordinator.shared.activeCapabilities)
            ? canonicalTab : .viewer
        manager.switchToMode(initialTab.appMode)
        _navigationManager = State(initialValue: manager)
        _selectedTab = State(initialValue: initialTab)
    }

    // Preserve the original State storage and transaction. Record every
    // publication before SwiftUI can coalesce an A -> B -> A update.
    private var originalSelectedTab: Binding<iOSTab> {
        nativeRootPublications.selectionBinding($selectedTab)
    }
    private var originalSettingsPresentation: Binding<Bool> {
        nativeRootPublications.settingsBinding($showSettings)
    }

    var body: some View {
        if libraryOnly {
            layout.onAppear { navigationManager.restoreSessionIfNeeded() }
        } else {
            standardContent
        }
    }

    private var layout: some View {
        let bManager = navigationManager
        return Group {
            if horizontalSizeClass == .regular || (MaktabahApp.isIpad && ChavrusaTextReaderUI.isEnabled) {
                iPadLayout(
                    bManager: bManager,
                    selectedTab: .init($selectedTab, source: nativeRootPublications, recorded: \.recordsSelection),
                    columnVisibility: .init($columnVisibility, source: nativeRootPublications, recorded: \.recordsColumnVisibility),
                    showSettings: .init($showSettings, source: nativeRootPublications, recorded: \.recordsSettings),
                    sidebar: sidebar,
                    libraryOnly: libraryOnly
                )
            } else {
                iPhoneLayout(
                    bManager: bManager,
                    selectedTab: .init($selectedTab, source: nativeRootPublications, recorded: \.recordsSelection),
                    showSettings: .init($showSettings, source: nativeRootPublications, recorded: \.recordsSettings),
                    libraryOnly: libraryOnly
                )
            }
        }
        .environment(navigationManager)
    }

    private var standardContent: some View {
        @Bindable var bManager = navigationManager
        return layout
        .background(OtzariaMiniAppsSceneRegistration(manager: navigationManager).frame(width: 0, height: 0))
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            OtzariaMiniAppsCoordinator.shared.resume(manager: navigationManager)
        }
        .onOpenURL { url in
            handleOpenURL(url, bManager: bManager)
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            spotlightRouter.receive(activity, manager: navigationManager)
        }
        .onDisappear { spotlightRouter.cancel() }
        .sheet(isPresented: originalSettingsPresentation) {
            NavigationStack {
                SettingsView()
                    .modifier(MaktabahNativeRoutingSurface(kind: .settings))
                    .listRowBackground(Color.appCellBackground)
                    .background(Color.appBackground)
                    .navigationTitle(MaayanotName.settings.text)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { originalSettingsPresentation.wrappedValue = false }
                                .accessibilityIdentifier("settings-done-button")
                        }
                    }
            }
            .tint(.header)
            .environment(\.themeAccent, .header)
        }
        .sheet(isPresented: $donationManager.showDonationSheet) {
            DonationSheetView(onDismiss: {
                donationManager.dismiss()
                donationManager.showDonationSheet = false
            })
        }
        .sheet(item: $bManager.selectedBookForInfo) { book in
            iOSBookInfoView(book: book)
                .modifier(MaktabahNativeBookInfoSheet(book: book))
        }
        .sheet(isPresented: CompactStudyWorkspaceHostModifier.legacyTabsPresentation($bManager.showingTabsList)) {
            iOSReaderTabsPopoverView(bManager: bManager, isPresented: $bManager.showingTabsList)
                .environment(navigationManager)
                .tint(Color.iosTint)
        }
        .alert(item: $navigationManager.alertMessage) { item in
            Alert(
                title: Text(item.title),
                message: Text(item.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .onAppear {
            navigationManager.restoreSessionIfNeeded()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .active {
                if AppConfig.useICloud {
                    CloudKitSyncManager.shared.fetchChanges()
                }
                DonationManager.shared.recordActivation()
                DonationManager.shared.checkAndPromptIOSSheet()
                navigationManager.restoreSessionIfNeeded()
            } else if newPhase == .inactive || newPhase == .background {
                if newPhase == .background { spotlightRouter.cancel() }
                navigationManager.persistCurrentSession(immediate: true)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(sefariaEmbeddedAcceptanceResult ?? "PENDING")
                .font(.system(size: 8))
                .accessibilityIdentifier("sefaria-embedded-acceptance-result")
                .accessibilityLabel(sefariaEmbeddedAcceptanceResult ?? "PENDING")
                .accessibilityValue(sefariaEmbeddedAcceptanceResult ?? "PENDING")
                .frame(width: 2, height: 2)
                .opacity(0.02)
                .allowsHitTesting(false)
        }
        .background(
            MaktabahSystemMenuSceneRegistration(manager: navigationManager)
                .frame(width: 0, height: 0)
        )
        .modifier(MaktabahNativeRoutingHost(manager: navigationManager,
            selectedTab: .init($selectedTab, source: nativeRootPublications, recorded: \.recordsSelection),
            columnVisibility: .init($columnVisibility, source: nativeRootPublications, recorded: \.recordsColumnVisibility),
            showSettings: .init($showSettings, source: nativeRootPublications, recorded: \.recordsSettings),
            sidebar: MaktabahApp.isIpad && ChavrusaTextReaderUI.isEnabled ? sidebar : nil,
            rootPublications: nativeRootPublications))
        .modifier(CompactStudyWorkspaceHostModifier(manager: navigationManager))
        #if DEBUG
        .task {
            await iOSMainViewSmokeAutomation(
                navigationManager: navigationManager,
                originalSelectedTab: originalSelectedTab,
                originalSettingsPresentation: originalSettingsPresentation,
                columnVisibility: $columnVisibility,
                sefariaEmbeddedAcceptanceResult: $sefariaEmbeddedAcceptanceResult
            ).performSmokeAutomationIfNeeded()
        }
        #endif
    }

    private func handleOpenURL(_ url: URL, bManager: iOSNavigationManager) {
        if OtzariaMiniAppsCoordinator.shared.receive(url, manager: bManager) { return }
        if MaktabahNativeURLHandler.handle(url, manager: bManager) { return }
        guard let deepLink = WidgetDeepLink.parse(from: url) else { return }

        Task {
            switch deepLink {
            case let .annotation(annId):
                // The notes list opens a note of any library; so does a link.
                guard let annotation = AnnotationStore.shared.loadAnnotationById(annId) else { return }
                await LibraryCatalogStore.shared.loadData()
                await MainActor.run { AnnotationViewControllerWrapper.Coordinator.open(annotation, using: bManager) }

            case let .history(bkId, contentId):
                await LibraryCatalogStore.shared.loadData()
                if let book = LibraryCatalogStore.shared.getBook([bkId]).first {
                    await MainActor.run {
                        bManager.openBook(book, options: OpenBookOptions(contentId: contentId))
                    }
                }
            }
        }
    }
}

// MARK: - Navigation Helper

extension View {
    func adaptiveReaderPush(item: Binding<BooksData?>, manager: iOSNavigationManager) -> some View {
        navigationDestination(item: item) { book in
            PushedReader(
                book: book,
                opened: manager.openTabs.first(where: { $0.book.id == book.id && $0.id == manager.activeTabId })
                    ?? manager.openTabs.first(where: { $0.book.id == book.id }),
                openedContentId: manager.selectedContentId,
                manager: manager
            )
        }
    }

    /// `offersSettings` is false in a window that has no settings sheet.
    func toolbarGeneral(showSettings: Binding<Bool>, offersSettings: Bool = true) -> some View {
        modifier(GeneralToolbar(showSettings: showSettings, offersSettings: offersSettings))
    }
}

/// The pushed book. A second tab of the same book is an equal navigation item,
/// so nothing is pushed: this view follows the active tab itself.
private struct PushedReader: View {
    let book: BooksData
    let opened: iOSNavigationManager.ReaderTab?
    let openedContentId: Int?
    let manager: iOSNavigationManager
    /// Kept on the page while it leaves, once its tab is closed or another book is active.
    @State private var shown: iOSNavigationManager.ReaderTab?

    var body: some View {
        let tab = manager.openTabs.first(where: { $0.book.id == book.id && $0.id == manager.activeTabId })
            ?? shown ?? opened
        iOSReaderWorkspaceView(
            book: book,
            viewModel: tab?.viewModel ?? ReaderViewModel(book: book),
            // Not the manager's selection, which may already belong to another book.
            initialContentId: tab?.id == opened?.id ? openedContentId : tab?.initialContentId
        )
        .id(tab?.id)
        .modifier(MaktabahNativeRoutingSurface(kind: .reader))
        .onChange(of: tab?.id, initial: true) { shown = tab }
    }
}

private struct GeneralToolbar: ViewModifier {
    @Binding var showSettings: Bool
    let offersSettings: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content.toolbar {
            // A wide iPad window opens Settings from the sidebar's footer; a
            // narrow one has a plain tab bar without that footer.
            if offersSettings, !MaktabahApp.isIpad || horizontalSizeClass == .compact {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gear")
                    }
                    .accessibilityIdentifier("main-settings-button")
                    .accessibilityLabel(MaayanotName.settings.text)
                    .help(MaayanotName.settings.text)
                }
            }

            CustomToolbarSpacer(placement: .topBarLeading)

            ToolbarItem(placement: .topBarTrailing) {
                MaayanotHanlinToolbarButton()
            }
        }
    }
}

// MARK: - Custom Toolbar Spacer

struct CustomToolbarSpacer: ToolbarContent {
    let placement: ToolbarItemPlacement
    var minLength: CGFloat?

    init(placement: ToolbarItemPlacement = .automatic, minLength: CGFloat? = 16) {
        self.placement = placement
        self.minLength = minLength
    }

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarSpacer(placement: placement)
        }
    }
}

struct iOSMainView_Previews: PreviewProvider {
    static var previews: some View {
        iOSMainView()
            .task {
                AppConfig.initializeMode()
                AppConfig.setupAnnotationsAndResults()
                ArabicFont.registerCustomFonts()
            }
    }
}
