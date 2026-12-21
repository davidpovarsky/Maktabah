import SwiftUI

extension Notification.Name {
    static let maayanotOpenChavrusa = Notification.Name("MaayanotOpenChavrusa")
    static let maayanotShowStudyLayoutOptions = Notification.Name("MaayanotShowStudyLayoutOptions")
}

/// Routes for the `.sidebarAdaptable` root TabView.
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

/// Pure lightweight native Menu for choosing Study Layout modes (Book, Parallel, Mikraot Gedolot).
/// Never hosts a popover/sheet inside a ToolbarItem — posts notification to open options sheet on the Reader.
struct MaayanotReaderStudyLayoutMenuButton: View {
    let viewModel: ReaderViewModel
    @Environment(\.locale) private var locale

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
                        NotificationCenter.default.post(name: .maayanotShowStudyLayoutOptions, object: nil)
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
