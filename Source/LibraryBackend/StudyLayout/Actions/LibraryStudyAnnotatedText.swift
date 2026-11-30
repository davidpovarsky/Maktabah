#if os(iOS)
import SwiftUI
import UIKit

/// The real reader's native text view and annotation editor, with one immutable
/// canonical document context per slice. No auxiliary ReaderViewModel is made.
@MainActor
struct LibraryStudyAnnotatedText: View {
    let context: LibraryStudyTextContext
    let reader: ReaderViewModel
    var fontSize: CGFloat? = nil
    var selected = false
    var highlightTerms: [String] = []
    let sourceIsCurrent: () -> Bool
    var onTap: ((Int) -> Void)? = nil

    @Environment(\.otzariaHanlinChatOwner) private var hanlinOwner
    @State private var lifetime = Lifetime()
    @State private var editing: Editing?
    @State private var errorMessage: String?
    private let catalog = LibraryStudyAnnotationCatalog.shared

    init(context: LibraryStudyTextContext, reader: ReaderViewModel, fontSize: CGFloat? = nil,
         selected: Bool = false, highlightTerms: [String] = [],
         sourceIsCurrent: @escaping () -> Bool, onTap: ((Int) -> Void)? = nil) {
        self.context = context; self.reader = reader; self.fontSize = fontSize
        self.selected = selected; self.highlightTerms = highlightTerms
        self.sourceIsCurrent = sourceIsCurrent; self.onTap = onTap
    }

    var body: some View {
        let _ = catalog.revision
        let annotations = LibraryStudyAnnotationActions.annotations(context: context, reader: reader)
        LibraryStudyTextBlock(text: context.text, locator: context.locator, fontSize: fontSize,
            annotations: annotations,
            selectedSourceRange: selected ? NSRange(location: 0, length: context.text.utf16.count) : nil,
            highlightTerms: highlightTerms,
            accessibilityIdentifier: "reader-study-text-\(context.locator.persistenceKey)|fragment:\(context.fragmentRange.location):\(context.fragmentRange.length)",
            onAddAnnotation: { locator, range, mode, source, color in
                perform {
                    try requireCurrent(locator: locator, source: source)
                    let draft = try LibraryStudyAnnotationActions.draft(context: context, fragmentRange: range,
                        reader: reader, mode: mode, color: color)
                    _ = try LibraryStudyAnnotationActions.save(draft)
                    reader.loadAnnotations()
                }
            }, onTapAnnotation: { locator, id in
                perform {
                    try requireCurrent(locator: locator, source: context.text)
                    guard annotations.contains(where: { $0.id == id }),
                          let original = AnnotationStore.shared.loadAnnotationById(id) else { throw LibraryStudyAnnotationActions.stale(context) }
                    editing = Editing(annotation: original, lifetimeID: lifetime.id)
                }
            }, onDeleteAnnotation: { locator, id in
                perform {
                    try requireCurrent(locator: locator, source: context.text)
                    guard annotations.contains(where: { $0.id == id }) else { throw LibraryStudyAnnotationActions.stale(context) }
                    try AnnotationStore.shared.deleteAnnotation(id: id)
                    LibraryStudyAnnotationActions.changed(); reader.loadAnnotations()
                }
            }, onTapCharacter: { locator, index in
                guard isCurrent, locator == context.locator, index >= 0, index < context.text.utf16.count else { return }
                onTap?(context.fragmentRange.location + index)
            }, selectionActions: selectionActions)
            .onAppear { lifetime.activate(context: context, reader: reader) }
            .onChange(of: context) { _, value in lifetime.activate(context: value, reader: reader); editing = nil }
            .onDisappear { lifetime.retire(); editing = nil }
            .sheet(item: $editing) { value in
                iOSAnnotationEditorSheet(annotation: value.annotation, onSave: { edited in
                    try requireCurrent(locator: context.locator, source: context.text)
                    guard lifetime.id == value.lifetimeID else { throw LibraryStudyAnnotationActions.stale(context) }
                    try LibraryStudyAnnotationActions.update(edited, original: value.annotation)
                    reader.loadAnnotations()
                }, onDelete: { id in
                    try requireCurrent(locator: context.locator, source: context.text)
                    guard lifetime.id == value.lifetimeID, id == value.annotation.id,
                          AnnotationStore.shared.loadAnnotationById(id) == value.annotation else { throw LibraryStudyAnnotationActions.stale(context) }
                    try AnnotationStore.shared.deleteAnnotation(id: id)
                    LibraryStudyAnnotationActions.changed(); reader.loadAnnotations()
                })
                .presentationDetents([.medium, .large])
            }
            .alert(String(localized: "Error"), isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button(String(localized: "OK"), role: .cancel) { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
    }

    private var isCurrent: Bool {
        lifetime.matches(context: context, reader: reader) && sourceIsCurrent()
    }

    private func requireCurrent(locator: TextLocator, source: String) throws {
        guard isCurrent, locator == context.locator,
              LibraryStudyTextRanges.sameBytes(source, context.text) else { throw LibraryStudyAnnotationActions.stale(context) }
    }

    private func perform(_ operation: () throws -> Void) {
        do { try operation() }
        catch { errorMessage = error.localizedDescription; ReaderAnnotationRefreshCoordinator.shared.recordError(error) }
    }

    private func selectionActions(locator: TextLocator, range: NSRange, source: String,
                                  textView: UITextView) -> [UIMenuElement] {
        guard isCurrent, locator == context.locator, LibraryStudyTextRanges.sameBytes(source, context.text),
              let selection = LibraryStudySelectionDraft(context: context, fragmentRange: range) else { return [] }
        let lifetimeID = lifetime.id
        let miniApps = UIAction(title: String(localized: "Mini Apps"), image: UIImage(systemName: "square.grid.2x2"),
                               identifier: .init("study-miniapps")) { [weak textView] _ in
            guard let textView, textView.window != nil, lifetime.id == lifetimeID else { return }
            perform {
                try requireCurrent(locator: locator, source: source)
                guard let documentRange = context.documentRange(forFragmentRange: range) else { throw LibraryStudyAnnotationActions.stale(context) }
                let draft = try LibraryStudyAnnotationActions.draft(context: context, fragmentRange: range,
                    reader: reader, mode: .highlight, color: UserDefaults.standard.recentHighlightColors.first ?? .yellow)
                OtzariaMiniAppsCoordinator.shared.showStudySelection(annotation: draft, sourceText: context.documentText,
                    range: documentRange, title: context.title, textView: textView)
            }
        }
        let share = UIAction(title: String(localized: "Share with Reference"), image: UIImage(systemName: "square.and.arrow.up"),
                             identifier: .init("study-share-reference")) { [weak textView] _ in
            guard let textView, textView.window != nil, lifetime.id == lifetimeID else { return }
            perform {
                try requireCurrent(locator: locator, source: source)
                let controller = UIActivityViewController(activityItems: [selection.referencedText], applicationActivities: nil)
                controller.popoverPresentationController?.sourceView = textView
                controller.popoverPresentationController?.sourceRect = textView.bounds
                var presenter = textView.window?.rootViewController
                while let next = presenter?.presentedViewController { presenter = next }
                presenter?.present(controller, animated: true)
            }
        }
        var result: [UIMenuElement] = [miniApps, share]
        if let hanlinOwner {
            result.append(UIAction(title: String(localized: "Study chat"), image: UIImage(systemName: "bubble.left.and.text.bubble.right"),
                                   identifier: .init("study-hanlin"),
                                   attributes: selection.composerText.utf8.count <= 32_768 ? [] : [.disabled]) { [weak textView] _ in
                guard let textView, textView.window != nil, lifetime.id == lifetimeID else { return }
                perform {
                    try requireCurrent(locator: locator, source: source)
                    hanlinOwner.openStudySelection(selection)
                }
            })
        }
        return result
    }

    private struct Editing: Identifiable {
        let id = UUID()
        let annotation: Annotation
        let lifetimeID: UUID
    }

    @MainActor
    private final class Lifetime {
        private(set) var id = UUID()
        private var active = false
        private var context: LibraryStudyTextContext?
        private var generation: UInt64 = 0
        private var bookID: Int?
        private var contentID: Int = 0
        private var readerText = ""

        func activate(context: LibraryStudyTextContext, reader: ReaderViewModel) {
            id = UUID(); active = true; self.context = context
            generation = BackendCoordinator.shared.generation
            bookID = reader.currentBook?.id; contentID = reader.currentContentId; readerText = reader.contentText
        }

        func retire() { active = false; id = UUID() }

        func matches(context: LibraryStudyTextContext, reader: ReaderViewModel) -> Bool {
            active && self.context == context && generation == BackendCoordinator.shared.generation
                && BackendCoordinator.shared.activeBackendID == context.locator.backend
                && !BackendCoordinator.shared.isTransitioning && bookID == reader.currentBook?.id
                && contentID == reader.currentContentId && LibraryStudyTextRanges.sameBytes(readerText, reader.contentText)
        }
    }
}
#endif
