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
        // Nothing is painted here, so the row stands on the sidebar's own surface in every theme.
        .background { MaayanotSidebarListFade(rowTop: rowMargin) }
        .accessibilityIdentifier("main-settings-button")
        .accessibilityLabel(MaayanotName.settings.text)
        .background {
            MaayanotSidebarPlacementReader(presented: $sidebarPresented)
        }
    }
}

/// Fades the sidebar's list out above the bottom bar by masking the list itself.
/// The lighter block with a line that the system draws behind that bar is the list's scroll edge effect, so it is
/// switched off there. A cover painted over it always shows: its colour is not the sidebar's.
struct MaayanotSidebarListFade: UIViewRepresentable {
    /// From the bar's top edge to its row, where nothing of the list may be left.
    let rowTop: CGFloat

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.rowTop = rowTop
        probe.setNeedsLayout()
    }

    /// Lies behind the whole bar, and so knows where the bar is.
    final class Probe: UIView {
        /// How far above the bar the fade starts: the empty lower part of a row that has scrolled clear of the bar.
        static let reach: CGFloat = 12

        var rowTop: CGFloat = 0
        private let fade = Fade()
        private weak var list: UICollectionView?
        private var observations: [NSKeyValueObservation] = []

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { follow(nil) } else { setNeedsLayout() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard window != nil else { return }
            follow(sidebarList())
            placeFade()
        }

        /// The list beside the bar. Never looks beyond the sidebar's width, where a page's own list could be found.
        private func sidebarList() -> UICollectionView? {
            var ancestor = superview
            while let view = ancestor, view.bounds.width <= bounds.width + 40 {
                if let list = view.subviews.lazy.compactMap({ $0 as? UICollectionView }).first { return list }
                ancestor = view.superview
            }
            return nil
        }

        private func follow(_ next: UICollectionView?) {
            guard next !== list else { return }
            observations = []
            if let list, list.mask === fade {
                list.mask = nil
                list.bottomEdgeEffect.isHidden = false
            }
            list = next
            guard let next else { return }
            next.bottomEdgeEffect.isHidden = true
            next.mask = fade
            // A mask scrolls with the content, so it is put back in place at every step and change of size.
            observations = [
                next.observe(\.contentOffset) { [weak self] _, _ in MainActor.assumeIsolated { self?.placeFade() } },
                next.observe(\.bounds) { [weak self] _, _ in MainActor.assumeIsolated { self?.placeFade() } },
            ]
        }

        private func placeFade() {
            guard let list, list.bounds.height > 0 else { return }
            fade.frame = list.bounds
            let bar = convert(bounds, to: list).minY - list.bounds.minY
            fade.show(from: (bar - Self.reach) / list.bounds.height, to: (bar + rowTop) / list.bounds.height)
        }
    }

    /// Opaque down to where the fade starts, and nothing from its end on.
    final class Fade: UIView {
        override class var layerClass: AnyClass { CAGradientLayer.self }

        func show(from start: CGFloat, to end: CGFloat) {
            guard let gradient = layer as? CAGradientLayer else { return }
            gradient.colors = [UIColor.black.cgColor, UIColor.clear.cgColor]
            gradient.locations = [start, end].map { NSNumber(value: Double(min(max($0, 0), 1))) }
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
