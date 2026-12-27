#if os(iOS)
import SwiftUI
import TorahPDFKit

/// The open book with its bars. All of it exists only while the document is ready.
struct MaayanotPDFReadingScreen: View {
    let book: PDFBook
    let session: PDFReadingSession
    @AppStorage("pdfReaderLayout") private var layout = MaayanotPDFLayout.scroll
    /// Hebrew books turn from right to left; a foreign book can be set the other way.
    @AppStorage("pdfReaderTurnsRightToLeft") private var turnsRightToLeft = true
    @AppStorage("pdfReaderHighlightColor") private var lastColor = ""
    @State private var sheet: Sheet?
    @State private var problem: String?
    @State private var searchModel = MaayanotPDFSearchModel()
    @Environment(\.locale) private var locale

    private enum Sheet: Identifiable {
        case panel, search, annotation(PDFUserAnnotation)
        var id: String {
            switch self {
            case .panel: "panel"
            case .search: "search"
            case let .annotation(annotation): annotation.id.uuidString
            }
        }
    }

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    var body: some View {
        MaayanotPDFPageView(session: session, layout: layout, turnsRightToLeft: turnsRightToLeft, text: text,
                            actions: actions) { sheet = .annotation($0) }
            // The pages stay in their own direction in a Hebrew interface.
            .environment(\.layoutDirection, .leftToRight)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if session.pageCount > 1 { MaayanotPDFPageBar(session: session) }
            }
            .toolbar { bar }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .panel:
                    MaayanotPDFPanel(session: session) { self.sheet = .annotation($0) }
                case .search:
                    MaayanotPDFSearchView(session: session, model: searchModel)
                case let .annotation(annotation):
                    MaayanotPDFAnnotationSheet(session: session, annotation: annotation)
                }
            }
            .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(text("OK", "אישור"), role: .cancel) {}
            }
    }

    @ToolbarContentBuilder
    private var bar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(text("Search in Book", "חיפוש בספר"), icon: .searchInText) { sheet = .search }
                .accessibilityIdentifier("pdf-search")
            Button(text("Contents and Notes", "תוכן והערות"), icon: .contents) { sheet = .panel }
                .accessibilityIdentifier("pdf-contents")
            Menu {
                Picker(text("Layout", "תצוגה"), selection: $layout) {
                    Label(text("Scrolling", "גלילה"), icon: .showAsList).tag(MaayanotPDFLayout.scroll)
                    Label(text("Page by Page", "דף אחר דף"), icon: .book).tag(MaayanotPDFLayout.pages)
                }
                .pickerStyle(.inline)
                if layout == .pages {
                    Toggle(isOn: $turnsRightToLeft) {
                        Label(text("Turn from Right to Left", "דפדוף מימין לשמאל"), icon: .pageTurnDirection)
                    }
                }
            } label: {
                Label(text("More", "עוד"), icon: .more)
            }
            .accessibilityIdentifier("pdf-more")
        }
    }

    private var actions: MaayanotPDFSelectionActions {
        MaayanotPDFSelectionActions(
            highlight: { mark(with: UIColor(hex: lastColor) ?? UserDefaults.defaultHighlightColors[0]) },
            highlightInColor: { mark(with: $0) },
            addNote: { mark(with: UIColor(hex: lastColor) ?? UserDefaults.defaultHighlightColors[0], thenEdits: true) })
    }

    private func mark(with color: UIColor, thenEdits: Bool = false) {
        // The light form of the colour is stored, so that dark mode does not change what was chosen.
        let hex = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).hexString()
        Task {
            do {
                let annotation = try await session.addHighlight(colorHex: hex, note: nil)
                lastColor = hex
                session.clearSelection()
                if thenEdits { sheet = .annotation(annotation) }
            } catch {
                problem = text("This passage could not be marked. Try selecting it again.",
                               "לא ניתן לסמן את הקטע הזה. נסה לבחור אותו שוב.")
            }
        }
    }
}

/// The place in the book: the page's number and a slider over all pages.
private struct MaayanotPDFPageBar: View {
    let session: PDFReadingSession
    /// Set while the finger is on the slider. The page changes when it lifts.
    @State private var target: Double?
    @State private var asksForPage = false
    @State private var typedPage = ""
    @Environment(\.locale) private var locale

    private var shownIndex: Int { target.map { Int($0.rounded()) } ?? session.currentPageIndex }

    var body: some View {
        let text = StudyWorkspaceText(locale: locale)
        HStack(spacing: 14) {
            Slider(value: Binding(get: { target ?? Double(session.currentPageIndex) }, set: { target = $0 }),
                   in: 0...Double(max(1, session.pageCount - 1)), step: 1) {
                Text(text("Page", "עמוד"))
            } onEditingChanged: { isMoving in
                guard !isMoving, let page = target else { return }
                session.go(toPage: Int(page.rounded()))
                target = nil
            }
            .accessibilityValue(text.pdfPage(session.pageLabel(at: shownIndex), of: session.pageCount))
            Button { typedPage = ""; asksForPage = true } label: {
                Text(text.pdfPage(session.pageLabel(at: shownIndex), of: session.pageCount))
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .lineLimit(1).fixedSize()
                    .frame(minHeight: 44)
            }
            .accessibilityHint(text("Go to a page", "מעבר לעמוד"))
            .accessibilityIdentifier("pdf-page-number")
        }
        .padding(.horizontal, 16)
        .background(Color.appSecondaryBackground.ignoresSafeArea(edges: .bottom))
        .alert(text("Go to Page", "מעבר לעמוד"), isPresented: $asksForPage) {
            TextField("1–\(session.pageCount)", text: $typedPage).keyboardType(.numberPad)
            Button(text("Go", "מעבר")) {
                if let page = Int(typedPage) { session.go(toPage: min(max(page, 1), session.pageCount) - 1) }
            }
            Button(text("Cancel", "ביטול"), role: .cancel) {}
        }
    }
}
#endif
