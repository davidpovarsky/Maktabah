import Foundation
import Combine
// All lifecycle/UI/model calls are headless ports, never Apple UI acceptance.
@MainActor enum BaselineMenu {
    final class iOSCustomIbarotTextView: UITextView {
        var currentRenderResult: ArabicRenderResult?
        var invalidateAnnotationMenu: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        invalidateAnnotationMenu?()
    }

    }
    struct iOSIbarotTextView {
        var viewModel: ReaderViewModel

        var onAddAnnotation: ((NSRange, AnnotationMode, String, UIColor) -> Void)?
        var onTapAnnotation: ((Int64) -> Void)?
        @MainActor final class Coordinator {
        var parent: iOSIbarotTextView {
            willSet {
                if newValue.viewModel !== parent.viewModel { retireAnnotationMenu() }
            }
        }

        var currentRenderResult: ArabicRenderResult?

        var renderGeneration: Int = 0 {
            willSet { if newValue != renderGeneration { retireAnnotationMenu() } }
        }

        private var lastSelectionChangeDate: Date?

        init(_ parent: iOSIbarotTextView) {
            self.parent = parent
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if let selection = annotationMenuSelection, selection != textView.selectedRange {
                retireAnnotationMenu()
            }
            if textView.selectedRange.length > 0 {
                lastSelectionChangeDate = Date()
            }
        }

        func textView(
            _ textView: UITextView,
            primaryActionFor textItem: UITextItem,
            defaultAction: UIAction
        ) -> UIAction? {
            let originalParent = parent
            // 1. Check if the item is a link
            if case let .link(url) = textItem.content {
                // 2. Extract your custom logic
                if url.scheme == "annotation",
                   let idString = url.host,
                   let annId = Int64(idString)
                {
                    let matches = originalParent.viewModel.currentAnnotations.filter { $0.id == annId }
                    guard matches.count == 1, let existing = matches.first,
                          let originalTap = originalParent.onTapAnnotation,
                          let text = currentRenderResult?.sourceText,
                          let source = try? captureAnnotationMenu(textView: textView, sourceText: text,
                            existing: existing, reader: originalParent.viewModel) else { return nil }
                    return UIAction { _ in
                        Coordinator.performAnnotationMenuAction(source) { originalTap(annId) }
                    }
                }
            }

            // 4. Return the default action for normal links
            return defaultAction
        }

        func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            guard range.length > 0 else { return nil }
            let originalParent = parent

            let mapper = ReaderSelectionRangeMapper()
            let rawSourceText = currentRenderResult?.sourceText ?? textView.text ?? ""
            let mappingProvider = currentRenderResult.map { res in ClosureRangeMappingProvider(transform: { r in res.remapSourceRange(r) }) }
            let mapResult = mapper.mapSelection(
                displayedRange: range,
                sourceText: rawSourceText,
                displayedText: textView.text,
                mappingProvider: mappingProvider
            )

            let sourceRange: NSRange
            let sourceText: String
            switch mapResult {
            case .success(let mapped):
                sourceRange = mapped.sourceRange
                sourceText = rawSourceText
            case .failure(let error):
                #if DEBUG
                print("[ReaderSelectionRangeMapper] Selection mapping rejected: \(error)")
                #endif
                return nil
            }

            let existing = originalParent.viewModel.findBestAnnotation(for: sourceRange)
            let source = try? captureAnnotationMenu(textView: textView, sourceText: sourceText,
                existing: existing, reader: originalParent.viewModel)
            let menuChildren: [UIMenuElement]
            if let source, let existing {
                menuChildren = buildExistingAnnotationMenuChildren(for: existing, source: source,
                    originalTap: originalParent.onTapAnnotation, reader: originalParent.viewModel)
            } else if let source {
                menuChildren = buildNewAnnotationMenuChildren(sourceRange: sourceRange, sourceText: sourceText,
                    source: source, originalAdd: originalParent.onAddAnnotation)
            } else {
                menuChildren = []
            }

            var actions = suggestedActions
            let miniAppsAction = UIAction(
                title: String(localized: "Mini Apps"),
                image: UIImage(systemName: "square.grid.2x2"),
                identifier: UIAction.Identifier("otzaria-reader-miniapps")
            ) { [weak self, weak textView] _ in
                guard let self, let textView else { return }
                OtzariaMiniAppsCoordinator.shared.showReader(sourceText: sourceText,
                    range: sourceRange, reader: self.parent.viewModel, textView: textView)
            }
            actions.insert(miniAppsAction, at: min(1, actions.count))
            if let shareContent = shareContent(sourceText: sourceText, sourceRange: sourceRange) {
                let shareAction = UIAction(
                    title: String(localized: "Share with Reference"),
                    image: UIImage(systemName: "square.and.arrow.up")
                ) { [weak self, weak textView] _ in
                    guard let self, let textView else { return }
                    presentShareSheet(content: shareContent, from: textView, selectedRange: range)
                }
                actions.insert(shareAction, at: 1)
            }

            let customMenu = UIMenu(
                title: String(localized: .annotation),
                image: UIImage(systemName: "highlighter"),
                children: menuChildren
            )
            if !menuChildren.isEmpty { actions.insert(customMenu, at: 1) }
            return UIMenu(children: actions)
        }

        private var annotationMenuSource: ReaderAnnotationMenuSource?

        private var annotationMenuSelection: NSRange?

        fileprivate func retireAnnotationMenu() {
            annotationMenuSource?.retire()
            annotationMenuSource = nil
            annotationMenuSelection = nil
        }

        private func captureAnnotationMenu(
            textView: UITextView, sourceText: String, existing: Annotation?, reader: ReaderViewModel
        ) throws -> ReaderAnnotationMenuSource {
            retireAnnotationMenu()
            guard let window = textView.window, let scene = window.windowScene else {
                throw ReaderAnnotationMenuSource.stale()
            }
            let generation = renderGeneration
            let requestID = reader.contentLoadCoordinator.currentRequestToken()?.id
            let selection = textView.selectedRange
            let source = try ReaderAnnotationMenuSource(reader: reader, sourceText: sourceText,
                existing: existing, validatePresentation: { [weak self, weak reader, weak textView, weak window] in
                    guard let self, let reader, let textView, let window,
                          self.parent.viewModel === reader, self.renderGeneration == generation,
                          reader.contentLoadCoordinator.currentRequestToken()?.id == requestID,
                          textView.window === window, textView.selectedRange == selection,
                          let rendered = self.currentRenderResult,
                          let displayed = (textView as? iOSCustomIbarotTextView)?.currentRenderResult,
                          SourceTextIdentity.sameBytes(rendered.sourceText, sourceText),
                          SourceTextIdentity.sameBytes(displayed.sourceText, sourceText),
                          !textView.isDragging, !textView.isTracking, !textView.isDecelerating else {
                        throw ReaderAnnotationMenuSource.stale()
                    }
                    let geometry = MaktabahNativeSavedResultsGeometry.evidence(textView)
                    guard geometry.foreground, !geometry.hidden, !geometry.transitioning,
                          geometry.alpha >= 0.95, geometry.visible.width > 1, geometry.visible.height > 1 else {
                        throw ReaderAnnotationMenuSource.stale()
                    }
                })
            source.retire(on: UIScene.willDeactivateNotification, object: scene)
            source.retire(on: UIScene.didDisconnectNotification, object: scene)
            source.retire(on: UIWindow.didResignKeyNotification, object: window)
            source.retire(on: UIWindow.didBecomeHiddenNotification, object: window)
            annotationMenuSource = source
            annotationMenuSelection = selection
            return source
        }

        private static func performAnnotationMenuAction(
            _ source: ReaderAnnotationMenuSource, _ action: () throws -> Void
        ) {
            do { try source.perform(action) }
            catch { ReaderAnnotationRefreshCoordinator.shared.recordError(error) }
        }

        private func buildExistingAnnotationMenuChildren(
            for existing: Annotation, source: ReaderAnnotationMenuSource,
            originalTap: ((Int64) -> Void)?, reader: ReaderViewModel
        ) -> [UIMenuElement] {
            let editAction = UIAction(
                title: String(localized: .Annotation.editNote),
                image: UIImage(systemName: "square.and.pencil")
            ) { _ in
                if let id = existing.id {
                    Coordinator.performAnnotationMenuAction(source) { originalTap?(id) }
                }
            }

            let deleteTitle = existing.note == nil ? String(localized: .Annotation.deleteHighlight) : String(localized: .Annotation.deleteHighlightNote)
            let deleteAction = UIAction(
                title: deleteTitle,
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { _ in
                if let id = existing.id {
                    Coordinator.performAnnotationMenuAction(source) { try reader.deleteAnnotation(id: id) }
                }
            }

            return [editAction, deleteAction]
        }

        private func buildNewAnnotationMenuChildren(
            sourceRange: NSRange, sourceText: String, source: ReaderAnnotationMenuSource,
            originalAdd: ((NSRange, AnnotationMode, String, UIColor) -> Void)?
        ) -> [UIMenuElement] {
            let colors = Array(UserDefaults.standard.recentHighlightColors.prefix(UserDefaults.maxRecentColors))
            let highlightActions = colors.map { color in
                UIAction(
                    title: color.accessibilityName.capitalized,
                    image: UIImage(systemName: "circle.fill")?.withTintColor(color, renderingMode: .alwaysOriginal)
                ) { _ in
                    Coordinator.performAnnotationMenuAction(source) {
                        originalAdd?(sourceRange, .highlight, sourceText, color)
                    }
                }
            }

            let highlightMenu = UIMenu(
                title: String(localized: .Annotation.highlight),
                options: .displayInline,
                children: highlightActions
            )

            let underlineColor = UserDefaults.standard.recentUnderlineColors.first ?? .label
            let conf = UIImage.SymbolConfiguration(paletteColors: [underlineColor, .label])
            let underlineImage = UIImage(systemName: "underline")?.applyingSymbolConfiguration(conf)
            let underlineAction = UIAction(
                title: String(localized: "Underline"),
                image: underlineImage
            ) { _ in
                Coordinator.performAnnotationMenuAction(source) {
                    originalAdd?(sourceRange, .underline, sourceText, underlineColor)
                }
            }

            return [highlightMenu, underlineAction]
        }
            private func shareContent(sourceText: String, sourceRange: NSRange) -> String? { nil }
            private func presentShareSheet(content: String, from: UITextView, selectedRange: NSRange) {
                preconditionFailure("Unrelated share boundary must never execute")
            }
        }
    }
    struct MenuContext { let coordinator: iOSIbarotTextView.Coordinator }
    final class Harness: MenuHarness {
        let view: iOSCustomIbarotTextView
        let coordinator: iOSIbarotTextView.Coordinator
        var reader: ReaderViewModel { coordinator.parent.viewModel }
        var textView: UITextView { view }
        init(reader: ReaderViewModel, window: UIWindow, text: String, range: NSRange,
             mapping: @escaping (NSRange) -> NSRange?,
             add: ((NSRange, AnnotationMode, String, UIColor) -> Void)?, tap: ((Int64) -> Void)?) {
            view = iOSCustomIbarotTextView()
            view.window = window; view.text = text; view.selectedRange = range
            let rendered = ArabicRenderResult(sourceText: reader.contentText, map: mapping)
            view.currentRenderResult = rendered
            coordinator = .init(.init(viewModel: reader, onAddAnnotation: add, onTapAnnotation: tap))
            coordinator.currentRenderResult = rendered
            let textView = view
        let context = MenuContext(coordinator: coordinator)
        textView.invalidateAnnotationMenu = { [weak coordinator = context.coordinator] in
            coordinator?.retireAnnotationMenu()
        }

        }
        func menu() -> UIMenu? {
            coordinator.textView(view, editMenuForTextIn: view.selectedRange, suggestedActions: [UIAction(title: "System") { _ in }])
        }
        func link(id: Int64) -> UIAction? {
            coordinator.textView(view, primaryActionFor: .init(content: .link(URL(string: "annotation://\(id)")!)),
                                 defaultAction: UIAction(title: "Default") { _ in })
        }
        func normalLink() -> Bool {
            let original = UIAction(title: "Default") { _ in }
            return coordinator.textView(view, primaryActionFor: .init(content: .link(URL(string: "https://example.invalid/")!)),
                                        defaultAction: original) === original
        }
        func replace(reader: ReaderViewModel, add: ((NSRange, AnnotationMode, String, UIColor) -> Void)?,
                     tap: ((Int64) -> Void)?) {
            coordinator.parent = .init(viewModel: reader, onAddAnnotation: add, onTapAnnotation: tap)
        }
        func selectionChanged(_ range: NSRange) {
            view.selectedRange = range; coordinator.textViewDidChangeSelection(view)
        }
        func changeRenderGeneration() { coordinator.renderGeneration += 1 }
        func detachAndReattach() {
            let original = view.window; view.window = nil; view.didMoveToWindow()
            view.window = original; view.didMoveToWindow()
        }
    }
}
