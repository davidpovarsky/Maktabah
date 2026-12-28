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
    var commentaryFontName: String? = nil
    var emphasis: [NSRange] = []
    var alignment: NSTextAlignment? = nil
    var lineLimit = 0
    var selected = false
    var highlightTerms: [String] = []
    let sourceIsCurrent: () -> Bool
    var onTap: ((Int) -> Void)? = nil
    var numberRange: NSRange? = nil
    var numberMenu: (() -> UIMenu)? = nil

    @Environment(\.otzariaHanlinChatOwner) private var hanlinOwner
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager?
    @State private var lifetime = Lifetime()
    @State private var editing: Editing?
    @State private var errorMessage: String?
    private let catalog = LibraryStudyAnnotationCatalog.shared

    init(context: LibraryStudyTextContext, reader: ReaderViewModel, fontSize: CGFloat? = nil,
         commentaryFontName: String? = nil, emphasis: [NSRange] = [],
         alignment: NSTextAlignment? = nil, lineLimit: Int = 0,
         selected: Bool = false, highlightTerms: [String] = [],
         sourceIsCurrent: @escaping () -> Bool, onTap: ((Int) -> Void)? = nil,
         numberRange: NSRange? = nil, numberMenu: (() -> UIMenu)? = nil) {
        self.context = context; self.reader = reader; self.fontSize = fontSize
        self.commentaryFontName = commentaryFontName; self.emphasis = emphasis
        self.alignment = alignment; self.lineLimit = lineLimit
        self.selected = selected; self.highlightTerms = highlightTerms
        self.sourceIsCurrent = sourceIsCurrent; self.onTap = onTap
        self.numberRange = numberRange; self.numberMenu = numberMenu
    }

    var body: some View {
        let _ = catalog.revision
        let annotations = LibraryStudyAnnotationActions.annotations(context: context, reader: reader)
        let owner = lifetime
        let publication = reader.loadedBackendContentToken
        let publicationIsCurrent = reader.hasCurrentBackendContent
        let sourceReady = sourceIsCurrent()
        Group {
            LibraryStudyTextBlock(text: context.text, locator: context.locator, fontSize: fontSize,
                commentaryFontName: commentaryFontName, emphasis: emphasis,
                alignment: alignment, lineLimit: lineLimit,
                annotations: annotations,
                selectedSourceRange: selected ? NSRange(location: 0, length: context.text.utf16.count) : nil,
                highlightTerms: highlightTerms,
                highlightQuery: highlightTerms.isEmpty ? "" : reader.searchText,
                accessibilityIdentifier: "reader-study-text-\(context.locator.persistenceKey)|fragment:\(context.fragmentRange.location):\(context.fragmentRange.length)",
                onAddAnnotation: { locator, range, mode, source, color in
                    perform {
                        try requireCurrent(owner: owner, locator: locator, source: source)
                        let draft = try LibraryStudyAnnotationActions.draft(context: context, fragmentRange: range,
                            reader: reader, mode: mode, color: color)
                        _ = try LibraryStudyAnnotationActions.save(draft)
                        reader.loadAnnotations()
                    }
                }, onTapAnnotation: { locator, id in
                    perform {
                        try requireCurrent(owner: owner, locator: locator, source: context.text)
                        guard annotations.contains(where: { $0.id == id }),
                              let original = AnnotationStore.shared.loadAnnotationById(id) else { throw LibraryStudyAnnotationActions.stale(context) }
                        editing = Editing(annotation: original, owner: owner, lifetimeID: owner.id)
                    }
                }, onDeleteAnnotation: { locator, id in
                    perform {
                        try requireCurrent(owner: owner, locator: locator, source: context.text)
                        guard annotations.contains(where: { $0.id == id }) else { throw LibraryStudyAnnotationActions.stale(context) }
                        try AnnotationStore.shared.deleteAnnotation(id: id)
                        LibraryStudyAnnotationActions.changed(); reader.loadAnnotations()
                    }
                }, onTapCharacter: { locator, index in
                    guard isCurrent(owner), locator == context.locator, index >= 0, index < context.text.utf16.count else { return }
                    onTap?(context.fragmentRange.location + index)
                }, selectionActions: { locator, range, source, textView in
                    selectionActions(owner: owner, locator: locator, range: range, source: source, textView: textView)
                }, numberRange: numberRange, numberMenu: numberMenu, correctionMarks: correctionMarks,
                onTapCorrection: { id, range, textView in
                    guard isCurrent(owner) else { return }
                    CorrectionPresenter.showStatus(of: id, range: range, in: textView)
                })
                // A retained native menu must not acquire a new coordinator parent
                // after the same document is published under another request.
                .id(ObjectIdentifier(owner))
        }
            .onAppear { refreshLifetime() }
            .onChange(of: context) { _, _ in refreshLifetime() }
            .onChange(of: ObjectIdentifier(reader)) { _, _ in refreshLifetime() }
            .onChange(of: publication) { _, _ in refreshLifetime() }
            .onChange(of: publicationIsCurrent) { _, _ in refreshLifetime() }
            .onChange(of: sourceReady) { _, _ in refreshLifetime() }
            .onDisappear { owner.retire(); editing = nil }
            .sheet(item: $editing) { value in
                iOSAnnotationEditorSheet(annotation: value.annotation, onSave: { edited in
                    try requireCurrent(owner: value.owner, locator: context.locator, source: context.text)
                    guard value.owner.id == value.lifetimeID else { throw LibraryStudyAnnotationActions.stale(context) }
                    try LibraryStudyAnnotationActions.update(edited, original: value.annotation)
                    reader.loadAnnotations()
                }, onDelete: { id in
                    try requireCurrent(owner: value.owner, locator: context.locator, source: context.text)
                    guard value.owner.id == value.lifetimeID, id == value.annotation.id,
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

    /// Words of this fragment that wait for review.
    private var correctionMarks: [CorrectionMark] {
        guard showsSourceText else { return [] }
        return TextCorrections.shared.marks(in: context.documentText, at: context.locator, reference: writtenReference).compactMap { mark in
            let range = NSIntersectionRange(mark.range, context.fragmentRange)
            guard range.length > 0 else { return nil }
            return CorrectionMark(id: mark.id, range: NSRange(location: range.location - context.fragmentRange.location, length: range.length))
        }
    }

    /// A line without a reference has its number for a title.
    private var writtenReference: String? { context.title == context.locator.position.description ? nil : context.title }

    /// A translation is not the text of the book.
    private var showsSourceText: Bool { reader.backendRenderModel.map { $0.mode == .source } ?? true }

    private func refreshLifetime() {
        guard !isCurrent(lifetime) else { return }
        lifetime.retire()
        editing = nil
        // Keep the retired native view identity while blocked. A replacement
        // must already own a qualified publication before it can appear.
        guard sourceIsCurrent() else { return }
        let next = Lifetime()
        next.activate(context: context, reader: reader)
        guard next.matches(context: context, reader: reader) else { return }
        lifetime = next
    }

    private func isCurrent(_ owner: Lifetime) -> Bool {
        guard sourceIsCurrent() else { owner.retire(); return false }
        return owner.matches(context: context, reader: reader)
    }

    private func requireCurrent(owner: Lifetime, locator: TextLocator, source: String) throws {
        guard isCurrent(owner), locator == context.locator,
              LibraryStudyTextRanges.sameBytes(source, context.text) else { throw LibraryStudyAnnotationActions.stale(context) }
    }

    /// A bare reference is shown as the page's own citation, but a commentary without a Hebrew name
    /// has a bare reference too, and must not be credited to the book it comments on.
    private func usesReaderCitation(_ locator: TextLocator) -> Bool {
        context.title == locator.position.description && locator.workKey == reader.currentLocator?.workKey
    }

    private func perform(_ operation: () throws -> Void) {
        let feedback = UINotificationFeedbackGenerator()
        do { try operation(); feedback.notificationOccurred(.success) }
        catch { feedback.notificationOccurred(.error); errorMessage = error.localizedDescription; ReaderAnnotationRefreshCoordinator.shared.recordError(error) }
    }

    private func selectionActions(owner: Lifetime, locator: TextLocator, range: NSRange, source: String,
                                  textView: UITextView) -> [UIMenuElement] {
        guard isCurrent(owner), locator == context.locator, LibraryStudyTextRanges.sameBytes(source, context.text),
              let selection = LibraryStudySelectionDraft(context: context, fragmentRange: range) else { return [] }
        let lifetimeID = owner.id
        let miniApps = UIAction(title: MaayanotName.addOns.text, image: UIImage(icon: .addOns),
                               identifier: .init("study-miniapps")) { [weak textView] _ in
            guard let textView, textView.window != nil, owner.id == lifetimeID else { return }
            perform {
                try requireCurrent(owner: owner, locator: locator, source: source)
                guard let documentRange = context.documentRange(forFragmentRange: range) else { throw LibraryStudyAnnotationActions.stale(context) }
                let draft = try LibraryStudyAnnotationActions.draft(context: context, fragmentRange: range,
                    reader: reader, mode: .highlight, color: UserDefaults.standard.recentHighlightColors.first ?? .yellow)
                OtzariaMiniAppsCoordinator.shared.showStudySelection(annotation: draft, sourceText: context.documentText,
                    range: documentRange, title: context.title, textView: textView)
            }
        }
        let share = UIAction(title: String(localized: "Share with Reference"), image: UIImage(icon: .share),
                             identifier: .init("study-share-reference")) { [weak textView] _ in
            guard let textView, textView.window != nil, owner.id == lifetimeID else { return }
            perform {
                try requireCurrent(owner: owner, locator: locator, source: source)
                let controller = UIActivityViewController(activityItems: [selection.referencedText], applicationActivities: nil)
                controller.popoverPresentationController?.sourceView = textView
                controller.popoverPresentationController?.sourceRect = textView.bounds
                var presenter = textView.window?.rootViewController
                while let next = presenter?.presentedViewController { presenter = next }
                presenter?.present(controller, animated: true)
            }
        }
        let words = StudyWorkspaceText(locale: .current)
        // Straight after the system's own Copy, as the reader looks for them there.
        var result: [UIMenuElement] = [UIAction(title: words("Copy with Source", "העתקה עם המקור"),
            image: UIImage(icon: .copyWithSource), identifier: .init("study-copy-source")) { _ in
            guard owner.id == lifetimeID else { return }
            perform {
                try requireCurrent(owner: owner, locator: locator, source: source)
                UIPasteboard.general.string = ReaderPassageText.quotation(selection.selectedText,
                    source: usesReaderCitation(locator) ? ReaderPassageText.sourceName(citation: reader.getCopyCitation()) : context.title)
            }
        }]
        if let navigationManager, let query = ReaderPassageText.searchQuery(from: selection.selectedText) {
            result.append(UIAction(title: words(.searchEverywhere), image: UIImage(icon: .search),
                                   identifier: .init("study-search-selection")) { _ in
                guard owner.id == lifetimeID, isCurrent(owner) else { return }
                navigationManager.searchEverywhere(query)
            })
        }
        result.append(UIAction(title: MaayanotShortcutNote.title(words), image: UIImage(icon: .noteElsewhere),
                               identifier: .init("study-shortcut-note"),
                               attributes: MaayanotShortcutNote.accepts(selection.selectedText) ? [] : [.disabled]) { [weak textView] _ in
            guard let textView, let scene = textView.window?.windowScene, owner.id == lifetimeID else { return }
            perform {
                try requireCurrent(owner: owner, locator: locator, source: source)
                MaayanotShortcutNote.write(selection.selectedText,
                    source: usesReaderCitation(locator) ? reader.getCopyCitation() : context.title,
                    locator: locator, in: scene)
            }
        })
        if let more = MaayanotShortcutNote.menu(words, text: selection.selectedText, perform: { [weak textView] action in
            guard let textView, let scene = textView.window?.windowScene, owner.id == lifetimeID else { return }
            perform {
                try requireCurrent(owner: owner, locator: locator, source: source)
                MaayanotShortcutNote.write(selection.selectedText, as: action,
                    source: usesReaderCitation(locator) ? reader.getCopyCitation() : context.title,
                    locator: locator, in: scene)
            }
        }) { result.append(more) }
        if let hanlinOwner {
            result.append(UIAction(title: MaayanotHanlinNames.ask(words), image: UIImage(icon: .assistant),
                                   identifier: .init("study-hanlin"),
                                   attributes: selection.composerText.utf8.count <= 32_768 ? [] : [.disabled]) { [weak textView] _ in
                guard let textView, textView.window != nil, owner.id == lifetimeID else { return }
                perform {
                    try requireCurrent(owner: owner, locator: locator, source: source)
                    hanlinOwner.openStudySelection(selection)
                }
            })
        }
        if showsSourceText, let documentRange = context.documentRange(forFragmentRange: range),
           let target = TextCorrections.shared.target(at: locator, reference: writtenReference, text: context.documentText, range: documentRange,
                                                         version: reader.displayedTextVersion(for: locator)?.title) {
            result.append(CorrectionPresenter.action(for: target, range: textView.selectedRange, in: textView,
                                                     identifier: "study-suggest-correction") {
                owner.id == lifetimeID && isCurrent(owner)
            })
        }
        result += [share, miniApps]
        return result
    }

    private struct Editing: Identifiable {
        let id = UUID()
        let annotation: Annotation
        let owner: Lifetime
        let lifetimeID: UUID
    }

    /// One publication, captured once. Retired callbacks can never be rearmed
    /// by a later equal-text publication or by a new view's activation.
    @MainActor
    private final class Lifetime {
        private(set) var id = UUID()
        private var active = false
        private var retired = false
        private var context: LibraryStudyTextContext?
        private var readerID: ObjectIdentifier?
        private var backendToken: ReaderContentRequestToken?
        private var generation: UInt64 = 0
        private var bookID: Int?
        private var contentID: Int = 0
        private var readerText = ""

        func activate(context: LibraryStudyTextContext, reader: ReaderViewModel) {
            guard !active, !retired else { return }
            if let bookLocator = reader.currentBook?.backendLocator {
                guard reader.hasCurrentBackendContent, let token = reader.loadedBackendContentToken,
                      reader.contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: bookLocator)
                else { retire(); return }
                backendToken = token
            }
            id = UUID(); active = true; self.context = context
            readerID = ObjectIdentifier(reader)
            generation = BackendCoordinator.shared.generation
            bookID = reader.currentBook?.id; contentID = reader.currentContentId; readerText = reader.contentText
        }

        func retire() {
            guard !retired else { return }
            active = false; retired = true; id = UUID()
        }

        func matches(context: LibraryStudyTextContext, reader: ReaderViewModel) -> Bool {
            guard active, !retired else { return false }
            guard self.context == context, readerID == ObjectIdentifier(reader),
                  generation == BackendCoordinator.shared.generation,
                  BackendCoordinator.shared.activeBackendID == context.locator.backend,
                  !BackendCoordinator.shared.isTransitioning, bookID == reader.currentBook?.id,
                  contentID == reader.currentContentId, LibraryStudyTextRanges.sameBytes(readerText, reader.contentText)
            else { retire(); return false }
            if let backendToken {
                guard reader.hasCurrentBackendContent, reader.loadedBackendContentToken == backendToken,
                      reader.contentLoadCoordinator.canApplyContent(token: backendToken,
                          currentBookLocator: reader.currentBook?.backendLocator)
                else { retire(); return false }
            } else if reader.currentBook?.backendLocator != nil {
                retire(); return false
            }
            return true
        }
    }
}
#endif
