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
    case recentBook(Int)
    case favoriteBook(Int)
    case recentSearch(String)
    case recentAnnotation(Int64)
}

/// The sidebar line for one saved annotation: its note, or the marked text.
struct MaayanotRecentAnnotation: Identifiable, Sendable {
    let id: Int64
    let title: String
    let hasNote: Bool

    init?(_ annotation: Annotation) {
        guard let id = annotation.id else { return nil }
        let note = (annotation.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let source = note.isEmpty ? annotation.context.readerPlainText : note
        let line = source.split(whereSeparator: \.isNewline).first.map(String.init) ?? annotation.resolvedBookTitle
        self.id = id
        hasNote = !note.isEmpty
        title = String(line.prefix(60))
    }
}

/// Native sidebar bottom bar holding the permanent Settings button across every tab
/// and observing sidebar visibility for secondary TabSections.
struct MaayanotSidebarBottomBar: View {
    @Binding var showSettings: Bool
    @Binding var sidebarPresented: Bool
    /// The strip at the window's bottom edge (home indicator), which the bar covers too.
    let windowBottomInset: CGFloat

    /// The same space above the row and below it, down to the window's edge.
    private var rowMargin: CGFloat { max(20, windowBottomInset) }

    var body: some View {
        Button {
            showSettings = true
        } label: {
            Label(MaayanotName.settings.text, icon: .settings)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderless)
        // Unlike the list, the bottom bar has no margins: in line with the rows, clear of the window's corner handle.
        .padding(.leading, 36)
        .padding(.top, rowMargin)
        .padding(.bottom, rowMargin - windowBottomInset)
        // The system lays its own lighter, see-through block with a line on top behind this bar, and has no switch
        // for it. The app's paper covers it: opaque, so no row shows through, and fading where the list goes under.
        .background {
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.appBackground.opacity(0), Color.appBackground],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 16)
                Color.appBackground
            }
            .padding(.top, -16)
            // Past the window's edge too, whether or not the system counts that strip as part of the content.
            .padding(.bottom, -60)
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .accessibilityIdentifier("main-settings-button")
        .accessibilityLabel(MaayanotName.settings.text)
        .background {
            MaayanotSidebarPlacementReader(presented: $sidebarPresented)
        }
    }
}

/// Native leading `< ספרייה` button inside the full-screen Reader toolbar
/// to exit Reader mode and restore the root TabView bar.
struct MaayanotReaderBackToLibraryButton: View {
    let onReturnToLibrary: () -> Void
    @Environment(\.maayanotReaderReturnsToSearch) private var returnsToSearch

    private var title: String {
        returnsToSearch ? StudyWorkspaceText.appLanguage("Back to Results", "חזרה לתוצאות") : MaayanotName.library.text
    }

    var body: some View {
        Button(action: onReturnToLibrary) {
            Label(title, icon: .back)
                .labelStyle(.titleAndIcon)
        }
        .accessibilityIdentifier("reader-back-to-library")
        .accessibilityLabel(title)
        .help(title)
    }
}

private struct MaayanotReturnToLibraryKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

extension EnvironmentValues {
    /// The open book lies over the search results, and closing it returns there.
    @Entry var maayanotReaderReturnsToSearch = false

    var maayanotReturnToLibrary: (@MainActor @Sendable () -> Void)? {
        get { self[MaayanotReturnToLibraryKey.self] }
        set { self[MaayanotReturnToLibraryKey.self] = newValue }
    }
}
