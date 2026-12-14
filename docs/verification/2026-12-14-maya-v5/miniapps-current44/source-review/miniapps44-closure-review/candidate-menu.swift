import Foundation
import Combine
// All lifecycle/UI/model calls are headless ports, never Apple UI acceptance.
@MainActor enum CandidateMenu {
    final class iOSCustomIbarotTextView: UITextView {
        var currentRenderResult: ArabicRenderResult?
        var invalidateAnnotationMenu: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        invalidateAnnotationMenu?()
    }
        var isRestoringScroll = false

    }
    struct iOSIbarotTextView {
        var viewModel: ReaderViewModel
        var navigationManager: MenuNavigationOwner? { nil }
        var nativeRoutingSession: MenuRoutingSession? { nil }
        var onAddAnnotation: ((NSRange, AnnotationMode, String, UIColor) -> Void)?
        var onTapAnnotation: ((Int64) -> Void)?
        @MainActor final class Coordinator {
        var parent: iOSIbarotTextView {
            willSet {
                if newValue.viewModel !== parent.viewModel { retirePendingShareSource() }
                if newValue.viewModel !== parent.viewModel { retireAnnotationMenu() }
                if newValue.navigationManager !== parent.navigationManager
                    || newValue.nativeRoutingSession !== parent.nativeRoutingSession {
                    retirePendingShareSource()
                    shareMenuSource?.retire()
                }
            }
        }

        var currentRenderResult: ArabicRenderResult?

        var renderGeneration: Int = 0 {
            willSet {
                if newValue != renderGeneration { retirePendingShareSource() }
                if newValue != renderGeneration { retireAnnotationMenu() }
            }
        }

        private var lastSelectionChangeDate: Date?

        init(_ parent: iOSIbarotTextView) {
            self.parent = parent
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            retirePendingShareSource()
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
            // Retain the original Reader, view, window and owners BEFORE the
            // mapper/reference/annotation getters. Only the mapped range binds later.
            let shareObservation = try? captureShareObservation(textView: textView,
                displayedRange: range, originalParent: originalParent)
            defer {
                if let shareObservation, pendingShareSource === shareObservation.source {
                    pendingShareSource = nil
                }
            }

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
            let miniAppsLifetime = captureMiniAppsMenuLifetime(textView: textView)
            annotationMenuSelection = textView.selectedRange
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
                guard let self, let textView,
                      self.miniAppsMenuLifetime === miniAppsLifetime, miniAppsLifetime.isCurrent,
                      self.parent.viewModel === originalParent.viewModel else { return }
                OtzariaMiniAppsCoordinator.shared.showReader(sourceText: sourceText,
                    range: sourceRange, reader: originalParent.viewModel, textView: textView)
            }
            actions.insert(miniAppsAction, at: min(1, actions.count))
            if let shareObservation,
               let presentation = try? shareObservation.bind(sourceText, sourceRange, miniAppsLifetime),
               let shareContent = try? shareObservation.source.read({ self.shareContent(sourceText: sourceText, sourceRange: sourceRange) }) {
                let shareSource = shareObservation.source
                let shareAction = UIAction(
                    title: String(localized: "Share with Reference"),
                    image: UIImage(systemName: "square.and.arrow.up")
                ) { [weak self, weak textView, weak presenter = presentation] _ in
                    guard let self, let textView, let presenter else { return }
                    self.presentShareSheet(content: shareContent, from: textView, selectedRange: range,
                        presenter: presenter, source: shareSource)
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

        private var miniAppsMenuLifetime: AnnotationLocalEditorLifetime?

        fileprivate func retireAnnotationMenu() {
            annotationMenuSource?.retire()
            annotationMenuSource = nil
            annotationMenuSelection = nil
            miniAppsMenuLifetime?.retire()
            miniAppsMenuLifetime = nil
            miniAppsMenuRetirements.removeAll()
            shareMenuSource?.retire()
            shareMenuSource = nil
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

        private var miniAppsMenuRetirements: [AnyCancellable] = []

        private var shareMenuSource: OtzariaReaderStudyViewWitness?

        private var pendingShareSource: OtzariaReaderStudyViewWitness?

        fileprivate func retirePendingShareSource() {
            pendingShareSource?.retire()
            pendingShareSource = nil
        }

        private func captureMiniAppsMenuLifetime(textView: UITextView) -> AnnotationLocalEditorLifetime {
            let lifetime = AnnotationLocalEditorLifetime()
            miniAppsMenuLifetime = lifetime
            guard let window = textView.window, let scene = window.windowScene else {
                lifetime.retire()
                return lifetime
            }
            // MiniApps remains available without an annotation DB, but the
            // captured menu must never survive its original window or scene.
            for (name, object) in [(UIScene.willDeactivateNotification, scene as AnyObject),
                (UIScene.didDisconnectNotification, scene as AnyObject),
                (UIWindow.didResignKeyNotification, window as AnyObject),
                (UIWindow.didBecomeHiddenNotification, window as AnyObject)] {
                miniAppsMenuRetirements.append(
                    NotificationCenter.default.publisher(for: name, object: object)
                        .sink { _ in lifetime.retire() }
                )
            }
            return lifetime
        }

        private func captureShareObservation(
            textView: UITextView, displayedRange: NSRange, originalParent: iOSIbarotTextView
        ) throws -> (source: OtzariaReaderStudyViewWitness,
                     bind: (String, NSRange, AnnotationLocalEditorLifetime) throws -> UIViewController) {
            retirePendingShareSource()
            shareMenuSource?.retire()
            shareMenuSource = nil
            let reader = originalParent.viewModel
            let source = try OtzariaReaderStudyViewWitness.observePublishedReader(reader)
            pendingShareSource = source
            var captured = false
            defer {
                if !captured, pendingShareSource === source { retirePendingShareSource() }
            }
            guard let window = textView.window, let scene = window.windowScene else {
                throw OtzariaReaderStudyViewWitness.WitnessError.stale
            }
            for (name, object) in [(UIScene.willDeactivateNotification, scene as AnyObject),
                (UIScene.didDisconnectNotification, scene as AnyObject),
                (UIWindow.didResignKeyNotification, window as AnyObject),
                (UIWindow.didBecomeHiddenNotification, window as AnyObject)] {
                try source.observeRetirement(on: name, object: object)
            }
            guard let session = originalParent.nativeRoutingSession,
                  let manager = originalParent.navigationManager else {
                throw OtzariaReaderStudyViewWitness.WitnessError.stale
            }
            // The ORIGINAL setters publish even equal/same-ID replacements,
            // including legacy layout without a workspace adapter.
            let owner = MaktabahNativeComponentSourceObservation(publications: [
                manager.readerSelectionReadPublication, manager.nativeModePresentationPublication
            ]) {
                _ = manager.openTabs; _ = manager.activeTabId; _ = manager.selectedBook
                _ = manager.currentMode; _ = manager.selectedContentId
                _ = manager.showingTabsList; _ = manager.selectedBookForInfo; _ = manager.alertMessage
            }
            guard session.sceneID.rawValue == scene.session.persistentIdentifier,
                  let presenter = Self.sharePresenter(in: window) else {
                throw OtzariaReaderStudyViewWitness.WitnessError.stale
            }
            let originalWindow = try session.retainOriginalWindowObservation()
            let generation = renderGeneration
            let selection = textView.selectedRange
            guard selection == displayedRange,
                  let originalRender = currentRenderResult,
                  let originalDisplayed = (textView as? iOSCustomIbarotTextView)?.currentRenderResult,
                  let activeID = manager.activeTabId else {
                throw OtzariaReaderStudyViewWitness.WitnessError.stale
            }
            let matches = manager.openTabs.filter { $0.id == activeID }
            guard matches.count == 1, let tab = matches.first, let readerBook = reader.currentBook,
                  tab.viewModel === reader, OtzariaReaderStudyViewWitness.sameBookIdentity(tab.book, readerBook),
                  let modeRevision = manager.nativeModePresentationRevision,
                  let bookRevision = manager.selectedBookPresentationRevision else {
                throw OtzariaReaderStudyViewWitness.WitnessError.stale
            }
            let bookPresentationMode = manager.selectedBookPresentationMode
            let originalTabBookLocator = tab.book.backendLocator?.persistenceKey
            let originalReaderBookLocator = readerBook.backendLocator?.persistenceKey
            let sourceText = originalRender.sourceText
            let originalDisplayedText = originalDisplayed.attributedString.string
            try owner.validate()
            guard try originalWindow.validate() === window, pendingShareSource === source else {
                throw OtzariaReaderStudyViewWitness.WitnessError.stale
            }
            captured = true
            return (source, { [weak self] mappedSource, sourceRange, menuLifetime in
                guard let self, self.pendingShareSource === source else {
                    throw OtzariaReaderStudyViewWitness.WitnessError.stale
                }
                try owner.validate()
                try source.bindOriginalView(sourceText: mappedSource, sourceRange: sourceRange,
                    menuLifetime: menuLifetime, retirements: []) {
                    return { [weak self, weak reader, weak manager, weak session, weak textView, weak window, weak presenter] in
                        try owner.validate()
                        guard let self, let reader, let manager, let session,
                              let textView, let window, let presenter,
                              self.parent.viewModel === reader, self.parent.navigationManager === manager,
                              self.parent.nativeRoutingSession === session,
                              self.miniAppsMenuLifetime === menuLifetime,
                              self.renderGeneration == generation,
                              manager.activeTabId == activeID,
                              manager.openTabs.filter({ $0.id == activeID }).count == 1,
                              let actualTab = manager.openTabs.first(where: { $0.id == activeID }),
                              actualTab.viewModel === reader, actualTab.book === tab.book,
                              reader.currentBook === readerBook,
                              Self.sameShareLocator(tab.book.backendLocator?.persistenceKey, originalTabBookLocator),
                              Self.sameShareLocator(readerBook.backendLocator?.persistenceKey, originalReaderBookLocator),
                              manager.nativeModePresentationRevision == modeRevision,
                              manager.selectedBookPresentationRevision == bookRevision,
                              manager.selectedBookPresentationMode == bookPresentationMode,
                              try originalWindow.validate() === window,
                              textView.window === window, window.windowScene === scene,
                              textView.selectedRange == selection,
                              let actualView = textView as? iOSCustomIbarotTextView, !actualView.isRestoringScroll,
                              let rendered = self.currentRenderResult, let displayed = actualView.currentRenderResult,
                              rendered.attributedString === originalRender.attributedString,
                              displayed.attributedString === originalDisplayed.attributedString,
                              SourceTextIdentity.sameBytes(rendered.sourceText, sourceText),
                              SourceTextIdentity.sameBytes(displayed.sourceText, sourceText),
                              SourceTextIdentity.sameBytes(rendered.attributedString.string, originalDisplayedText),
                              SourceTextIdentity.sameBytes(displayed.attributedString.string, originalDisplayedText),
                              SourceTextIdentity.sameBytes(textView.textStorage.string, originalDisplayedText),
                              !textView.isDragging, !textView.isTracking, !textView.isDecelerating else {
                            throw OtzariaReaderStudyViewWitness.WitnessError.stale
                        }
                        let mapped = ReaderSelectionRangeMapper().mapSelection(displayedRange: selection,
                            sourceText: sourceText, displayedText: textView.text,
                            mappingProvider: ClosureRangeMappingProvider(transform: { rendered.remapSourceRange($0) }))
                        guard case .success(let actualMapping) = mapped, actualMapping.sourceRange == sourceRange else {
                            throw OtzariaReaderStudyViewWitness.WitnessError.stale
                        }
                        let geometry = MaktabahNativeSavedResultsGeometry.evidence(textView)
                        guard geometry.foreground, !geometry.hidden, !geometry.transitioning,
                              geometry.alpha >= 0.95, geometry.visible.width > 1, geometry.visible.height > 1,
                              Self.sharePresenter(in: window) === presenter,
                              let presenterView = presenter.viewIfLoaded, textView.isDescendant(of: presenterView),
                              ReaderNativeTextVisibility.isVisible(textView: textView,
                                sceneID: session.sceneID.rawValue, expectedSource: reader.contentText,
                                renderedSource: displayed.sourceText, renderedText: originalDisplayedText,
                                sourceRange: sourceRange,
                                displayedRange: { displayed.displayedRange(forSourceRange: $0) }) else {
                            throw OtzariaReaderStudyViewWitness.WitnessError.stale
                        }
                        // Visibility proves the first selected character only.
                        // No getter can revive the captured owner histories.
                        try owner.validate()
                        try menuLifetime.requireCurrent()
                        guard try originalWindow.validate() === window,
                              self.parent.viewModel === reader, self.parent.navigationManager === manager,
                              self.parent.nativeRoutingSession === session,
                              self.miniAppsMenuLifetime === menuLifetime,
                              self.renderGeneration == generation, textView.selectedRange == selection,
                              textView.window === window, manager.activeTabId == activeID,
                              reader.currentBook === readerBook,
                              Self.sameShareLocator(tab.book.backendLocator?.persistenceKey, originalTabBookLocator),
                              Self.sameShareLocator(readerBook.backendLocator?.persistenceKey, originalReaderBookLocator),
                              manager.nativeModePresentationRevision == modeRevision,
                              manager.selectedBookPresentationRevision == bookRevision,
                              manager.selectedBookPresentationMode == bookPresentationMode else {
                            throw OtzariaReaderStudyViewWitness.WitnessError.stale
                        }
                        try owner.validate()
                    }
                }
                self.shareMenuSource = source
                self.pendingShareSource = nil
                return presenter
            })
        }

        private static func sharePresenter(in window: UIWindow) -> UIViewController? {
            guard window.isKeyWindow, !window.isHidden,
                  window.windowScene?.activationState == .foregroundActive,
                  var presenter = window.rootViewController else { return nil }
            while let presented = presenter.presentedViewController { presenter = presented }
            guard presenter.viewIfLoaded?.window === window,
                  !presenter.isBeingPresented, !presenter.isBeingDismissed,
                  presenter.transitionCoordinator == nil else { return nil }
            return presenter
        }

        private static func sameShareLocator(_ lhs: String?, _ rhs: String?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (lhs?, rhs?): return SourceTextIdentity.sameBytes(lhs, rhs)
            default: return false
            }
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
            private func presentShareSheet(content: String, from: UITextView, selectedRange: NSRange,
                                           presenter: UIViewController, source: OtzariaReaderStudyViewWitness) {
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
            coordinator?.retirePendingShareSource()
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
