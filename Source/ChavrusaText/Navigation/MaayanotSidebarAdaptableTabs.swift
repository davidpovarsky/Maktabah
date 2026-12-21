import SwiftUI

/// Routes for the `.sidebarAdaptable` root TabView.
/// Secondary sidebar items are scoped to the open sidebar and immediately
/// map back to their owning primary tab so iPadOS never promotes them into
/// the closed top tab strip.
enum MaayanotSidebarRoute: Hashable {
    case primary(iOSTab)
    case libraryAll
    case libraryDownloaded
    case libraryOpenTabs
    case libraryProfiles
    case searchAll
    case searchBookFilter
    case annotationsAll
    case annotationsHighlights
    case annotationsNotes
    case historyRecent
    case historyFavorites
    case settings
}

/// Native sidebar footer holding the permanent Settings button across every tab
/// and observing sidebar visibility for secondary TabSections.
struct MaayanotSidebarFooter: View {
    @Binding var showSettings: Bool
    @Binding var sidebarPresented: Bool

    var body: some View {
        Button {
            showSettings = true
        } label: {
            Label("Settings".localized, systemImage: "gearshape")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 6)
        .accessibilityIdentifier("main-settings-button")
        .accessibilityLabel(String(localized: "Settings"))
        .background {
            MaayanotSidebarPlacementReader(presented: $sidebarPresented)
        }
    }
}

/// Native leading `< ספרייה` button inside the full-screen Reader toolbar
/// to exit Reader mode and restore the root TabView bar.
struct MaayanotReaderBackToLibraryButton: View {
    let onReturnToLibrary: () -> Void

    var body: some View {
        Button(action: onReturnToLibrary) {
            Label("Library".localized, systemImage: "chevron.backward")
                .labelStyle(.titleAndIcon)
        }
        .accessibilityIdentifier("reader-back-to-library")
        .accessibilityLabel(String(localized: "Library"))
        .help(String(localized: "Library"))
    }
}

/// Native Reader toolbar Menu for choosing Study Layout modes (Book, Parallel, Mikraot Gedolot)
/// and configuring commentators, without exposing the unfinished Page ("צורת הדף") layout.
struct MaayanotReaderStudyLayoutMenuButton: View {
    let viewModel: ReaderViewModel
    @Environment(\.locale) private var locale
    @State private var showingCommentators = false

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var currentMode: LibraryStudyLayoutMode { viewModel.studyLayoutPreferences.mode }

    private var iconName: String {
        switch currentMode {
        case .book: "book"
        case .parallel: "rectangle.split.2x1"
        case .integrated: "text.below.photo"
        case .page: "book"
        }
    }

    var body: some View {
        if viewModel.studyLayoutAvailable {
            Menu {
                Section(text("Study Layout", "פריסת לימוד")) {
                    modeButton(.book, title: text("Book", "ספר"), symbol: "book")
                    modeButton(.parallel, title: text("Parallel", "פריסה מקבילה"), symbol: "rectangle.split.2x1")
                    modeButton(.integrated, title: text("Mikraot Gedolot", "מקראות גדולות"), symbol: "text.below.photo")
                }
                if currentMode != .book {
                    Divider()
                    Button {
                        showingCommentators = true
                    } label: {
                        Label(text("Commentators & Layout…", "מפרשים והגדרות פריסה…"), systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("reader-study-configure-commentators")
                }
            } label: {
                Label(text("Study Layout", "פריסת לימוד"), systemImage: iconName)
                    .labelStyle(.iconOnly)
            }
            .accessibilityLabel(text("Study Layout", "פריסת לימוד"))
            .accessibilityIdentifier("reader-study-layout-toolbar-menu")
            .popover(isPresented: $showingCommentators) {
                NavigationStack {
                    Form {
                        LibraryStudyLayoutOptions(viewModel: viewModel)
                    }
                    .navigationTitle(text("Commentators & Layout", "מפרשים ופריסה"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(text("Done", "סיום")) { showingCommentators = false }
                        }
                    }
                }
                .frame(minWidth: 320, idealWidth: 360, minHeight: 360, idealHeight: 460)
                .presentationCompactAdaptation(.popover)
            }
        }
    }

    private func modeButton(_ mode: LibraryStudyLayoutMode, title: String, symbol: String) -> some View {
        Button {
            viewModel.setStudyLayoutMode(mode)
        } label: {
            if currentMode == mode {
                Label(title, systemImage: "checkmark")
            } else {
                Label(title, systemImage: symbol)
            }
        }
        .accessibilityIdentifier("reader-study-mode-\(mode.rawValue)")
    }
}

private struct MaayanotOpenChavrusaActionKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

extension EnvironmentValues {
    var maayanotOpenChavrusa: (@MainActor @Sendable () -> Void)? {
        get { self[MaayanotOpenChavrusaActionKey.self] }
        set { self[MaayanotOpenChavrusaActionKey.self] = newValue }
    }
}

private struct MaayanotReturnToLibraryKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

extension EnvironmentValues {
    var maayanotReturnToLibrary: (@MainActor @Sendable () -> Void)? {
        get { self[MaayanotReturnToLibraryKey.self] }
        set { self[MaayanotReturnToLibraryKey.self] = newValue }
    }
}
