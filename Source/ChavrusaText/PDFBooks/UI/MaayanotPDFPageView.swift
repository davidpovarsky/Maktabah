#if os(iOS)
import PDFKit
import SwiftUI
import TorahPDFKit

enum MaayanotPDFLayout: String, CaseIterable, Identifiable {
    case scroll, pages
    var id: String { rawValue }
}

/// What the reader can do from the menu over a selection.
struct MaayanotPDFSelectionActions {
    var highlight: @MainActor () -> Void = {}
    var highlightInColor: @MainActor (UIColor) -> Void = { _ in }
    var addNote: @MainActor () -> Void = {}
}

/// Apple's PDF view. The session gives it the document, keeps the place and paints the highlights;
/// here are only its look, its selection menu and the tap on a highlight.
struct MaayanotPDFPageView: UIViewRepresentable {
    let session: PDFReadingSession
    let layout: MaayanotPDFLayout
    let turnsRightToLeft: Bool
    let text: StudyWorkspaceText
    let actions: MaayanotPDFSelectionActions
    let openAnnotation: @MainActor (PDFUserAnnotation) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MaayanotPDFView {
        let view = MaayanotPDFView()
        view.autoScales = true
        view.backgroundColor = .appBackground
        view.pageShadowsEnabled = true
        view.accessibilityIdentifier = "pdf-pages"
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        context.coordinator.view = view
        update(view, context: context)
        arrange(view)
        session.attach(view)
        return view
    }

    func updateUIView(_ view: MaayanotPDFView, context: Context) {
        update(view, context: context)
        let isTurning = view.isUsingPageViewController
        guard isTurning != (layout == .pages) || isTurning && view.displaysRTL != turnsRightToLeft else { return }
        // A new layout starts at the document's first page.
        let page = session.currentPageIndex
        arrange(view)
        session.go(toPage: page)
    }

    static func dismantleUIView(_ view: MaayanotPDFView, coordinator: Coordinator) {
        coordinator.session?.detach()
    }

    private func update(_ view: MaayanotPDFView, context: Context) {
        context.coordinator.session = session
        context.coordinator.openAnnotation = openAnnotation
        view.session = session
        view.text = text
        view.actions = actions
    }

    private func arrange(_ view: MaayanotPDFView) {
        switch layout {
        case .scroll:
            view.usePageViewController(false)
            view.displaysRTL = false
            view.displayDirection = .vertical
            view.displayMode = .singlePageContinuous
        case .pages:
            view.displayMode = .singlePage
            view.displayDirection = .horizontal
            view.displaysRTL = turnsRightToLeft
            view.usePageViewController(true)
        }
        view.autoScales = true
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var view: MaayanotPDFView?
        var session: PDFReadingSession?
        var openAnnotation: @MainActor (PDFUserAnnotation) -> Void = { _ in }

        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard let view, tap.state == .ended, view.currentSelection == nil else { return }
            let point = tap.location(in: view)
            // A link in the book keeps its own tap.
            guard !view.areaOfInterest(for: point).contains(.linkArea),
                  let annotation = session?.annotation(at: point) else { return }
            openAnnotation(annotation)
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            (other as? UITapGestureRecognizer).map { $0.numberOfTapsRequired > 1 } ?? false
        }
    }
}

final class MaayanotPDFView: PDFView {
    weak var session: PDFReadingSession?
    var text = StudyWorkspaceText(locale: .current)
    var actions = MaayanotPDFSelectionActions()

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .context, currentSelection != nil,
              session?.capabilities.canCreateAnnotations == true else { return }
        let colors = UserDefaults.defaultHighlightColors.map { color in
            UIAction(title: AnnotationColorName.name(for: color), image: Self.dot(color)) { [weak self] _ in
                self?.actions.highlightInColor(color)
            }
        }
        let highlight = UIAction(title: text("Highlight", "הדגשה"), image: UIImage(icon: .highlight)) { [weak self] _ in self?.actions.highlight() }
        let note = UIAction(title: text("Add Note", "הוספת הערה"), image: UIImage(icon: .addNote)) { [weak self] _ in self?.actions.addNote() }
        let color = UIMenu(title: text("Color", "צבע"), image: UIImage(icon: .markColor), children: colors)
        let menu = UIMenu(options: .displayInline, children: [highlight, note, color])
        builder.insertChild(menu, atStartOfMenu: .root)
    }

    /// PDFKit's own copy can give Hebrew words in reverse order; the session has them in reading order.
    override func copy(_ sender: Any?) {
        guard document?.allowsCopying == true, let words = session?.selection?.text, !words.isEmpty else {
            super.copy(sender)
            return
        }
        UIPasteboard.general.string = words
    }

    private static func dot(_ color: UIColor) -> UIImage? {
        UIImage(systemName: MaayanotIcon.markColor.systemName)?.withTintColor(color, renderingMode: .alwaysOriginal)
    }
}
#endif
