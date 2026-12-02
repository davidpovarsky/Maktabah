//
//  IbarotTextView.swift
//  maktab
//
//  Created by MacBook on 06/12/25.
//

@preconcurrency import Cocoa
@preconcurrency import Combine
import OSLog

class IbarotTextView: NSTextView {
    let state = TextViewState.shared
    let renderer = ArabicTextRenderer()
    var viewModel: ReaderViewModel?

    var annotations: [Annotation] {
        viewModel?.currentAnnotations ?? []
    }
    private(set) var currentRenderResult: ArabicRenderResult?
    private(set) var footnoteRanges: [NSRange] = []
    private let taskQueue = SerialTaskQueue()

    private struct BackendRenderReceipt: Sendable {
        let publication: MacReaderContentPublication
        let task: Task<Void, Never>
    }
    private var queuedBackendRender: BackendRenderReceipt?
    private var renderedBackendPublication: MacReaderContentPublication?
    private var renderedBackendIdentity: UUID?

    private enum AnnotationActionOwner: Sendable {
        case legacy
        case backend(MacReaderContentPublication, UUID)
    }

    private func captureAnnotationActionOwner() -> AnnotationActionOwner? {
        guard viewModel?.currentBook?.backendLocator != nil else { return .legacy }
        guard let publication = renderedBackendPublication, let identity = renderedBackendIdentity,
              let reader = viewModel, publication.isCurrent(in: reader),
              currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true else { return nil }
        return .backend(publication, identity)
    }

    private func annotationActionIsCurrent(_ owner: AnnotationActionOwner) -> Bool {
        switch owner {
        case .legacy:
            return viewModel?.currentBook?.backendLocator == nil
        case let .backend(publication, identity):
            guard let reader = viewModel else { return false }
            return renderedBackendIdentity == identity
                && renderedBackendPublication?.token == publication.token
                && publication.isCurrent(in: reader)
                && currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true
        }
    }

    private struct AnnotationMenuSelection {
        let owner: AnnotationActionOwner
        let displayedRange: NSRange
        let sourceRange: NSRange
    }

    private func annotationMenuSelectionIsCurrent(_ selection: AnnotationMenuSelection) -> Bool {
        guard annotationActionIsCurrent(selection.owner) else { return false }
        if case .backend = selection.owner {
            return selectedRange() == selection.displayedRange
                && sourceRange(forDisplayedRange: selection.displayedRange) == selection.sourceRange
        }
        return true
    }

    private func menuSelection(from sender: NSView) -> AnnotationMenuSelection? {
        var current: NSView? = sender
        while let view = current {
            if let selection = view.enclosingMenuItem?.representedObject as? AnnotationMenuSelection {
                return selection
            }
            current = view.superview
        }
        return nil
    }

    override var string: String {
        didSet {
            currentRenderResult = nil
            renderedBackendPublication = nil
            renderedBackendIdentity = nil
            let attributedString = NSMutableAttributedString(
                string: string,
                attributes: state.defaultAttributes
            )
            textStorage?.setAttributedString(attributedString)
        }
    }
    var bkId: Int? {
        viewModel?.currentBook?.id
    }
    var contentId: Int? {
        viewModel?.currentContentId
    }
    func displayedRange(for annotation: Annotation) -> NSRange {
        let range = state.showHarakat ? annotation.rangeDiacritics : annotation.range
        return displayedRange(forStoredRange: range)
    }
    private func displayedRange(forStoredRange range: NSRange) -> NSRange {
        currentRenderResult?.remapDisplayedRange(range) ?? range
    }
    private func sourceRange(forDisplayedRange range: NSRange) -> NSRange {
        currentRenderResult?.remapSourceRange(range) ?? range
    }
}
extension IbarotTextView: TextViewRenderable {
    /// The original backend loader emits an empty payload before suspension.
    /// Cancel its predecessor's queue before removing the visible native body.
    func clearBackendPresentation() {
        taskQueue.cancelAll()
        queuedBackendRender = nil
        renderedBackendPublication = nil
        renderedBackendIdentity = nil
        footnoteRanges = []
        if let scrollView = enclosingScrollView {
            ReusableFunc.closeProgressWindow(scrollView.contentView)
        }
        string = ""
    }

    func loadIbarotText(
        _ text: String,
        options: IbarotTextOptions = .init()
    ) {
        guard let scrollView = enclosingScrollView else { return }
        let backendPublication: MacReaderContentPublication?
        if let content = options.content, content.backendLocator != nil {
            guard let reader = viewModel, let token = reader.loadedBackendContentToken,
                  let publication = MacReaderContentPublication(reader: reader, token: token,
                      version: reader.loadedBackendTextVersion, content: content) else { return }
            backendPublication = publication
        } else {
            backendPublication = nil
        }
        ReusableFunc.showProgressWindow(scrollView.contentView)
        taskQueue.cancelAll()
        queuedBackendRender = nil
        renderedBackendPublication = nil
        renderedBackendIdentity = nil

        var scrollPercentage: CGFloat = 0
        var visibleRect: NSRect = .zero
        if options.keepScrollPosition == true {
            visibleRect = scrollView.documentVisibleRect
            scrollPercentage = scrollView.scrollPercentage
        }

        let targetBkId = options.content != nil ? bkId : (viewModel?.currentBook?.id ?? bkId)
        let targetContentId = options.content?.id ?? (viewModel?.currentContentId ?? contentId)

        let renderTask = taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }

            let renderResult = renderer.render(
                bookId: targetBkId,
                contentId: targetContentId,
                text: text,
                highlightColor: options.color ?? .header,
                showHarakat: state.showHarakat,
                isMultiLanguage: options.isMultiLanguage ?? false,
                isImported: options.isImported ?? false
            )

            if Task.isCancelled {
                return
            }

            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                if let publication = backendPublication {
                    guard let reader = viewModel, publication.isCurrent(in: reader),
                          renderResult.sourceText.utf8.elementsEqual(publication.content.nash.utf8) else { return }
                }
                defer { ReusableFunc.closeProgressWindow(scrollView.contentView) }
                applyRenderedContent(
                    renderResult: renderResult,
                    options: options,
                    scrollPercentage: scrollPercentage,
                    visibleRect: visibleRect,
                    scrollView: scrollView,
                    validating: {
                        guard let publication = backendPublication else { return true }
                        guard let reader = self.viewModel else { return false }
                        return !Task.isCancelled && publication.isCurrent(in: reader)
                    }
                )
                if let publication = backendPublication,
                   let reader = viewModel, publication.isCurrent(in: reader) {
                    renderedBackendPublication = publication
                    renderedBackendIdentity = UUID()
                }
            }
        }
        if let publication = backendPublication {
            queuedBackendRender = BackendRenderReceipt(publication: publication, task: renderTask)
        }
    }

    @MainActor
    private func applyRenderedContent(
        renderResult: ArabicRenderResult,
        options: IbarotTextOptions,
        scrollPercentage: CGFloat,
        visibleRect: NSRect,
        scrollView: NSScrollView,
        validating isCurrent: (() -> Bool)? = nil
    ) {
        guard isCurrent?() ?? true, let textStorage else { return }

        currentRenderResult = renderResult
        footnoteRanges = renderResult.footnoteRanges
        let finalAttributedString = NSMutableAttributedString(attributedString: renderResult.attributedString)

        textStorage.beginEditing()
        if isCurrent?() ?? true {
            textStorage.setAttributedString(finalAttributedString)
        }
        if isCurrent?() ?? true {
            renderer.applyAnnotations(
                annotations, to: textStorage,
                showHarakat: state.showHarakat,
                replacementEvents: renderResult.replacementEvents
            )
        }
        textStorage.endEditing()
        guard isCurrent?() ?? true else { return }

        if options.keepScrollPosition == true {
            scrollView.restoreScrollPosition(percentage: scrollPercentage, originX: visibleRect.origin.x)
        } else {
            scrollToBeginningOfDocument(nil)
        }
    }

    /// This awaits the task that actually applied the original attributed text.
    /// A completed section fetch or equal source bytes alone are insufficient.
    @MainActor
    private func awaitBackendRender(_ publication: MacReaderContentPublication) async -> Bool {
        guard let reader = viewModel, publication.isCurrent(in: reader),
              let receipt = queuedBackendRender, receipt.publication.token == publication.token else { return false }
        await withTaskCancellationHandler {
            await receipt.task.value
        } onCancel: {
            receipt.task.cancel()
        }
        return !Task.isCancelled && !receipt.task.isCancelled
            && publication.isCurrent(in: reader)
            && renderedBackendPublication?.token == publication.token
            && currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true
    }

    @MainActor
    private final class BackendPresentationOutcome { var applied = false }

    /// Original AppKit presentation, sequenced after the matching original
    /// render task. The legacy TextViewRenderable entry points remain unchanged.
    @MainActor
    func restoreBackendPresentation(_ publication: MacReaderContentPublication,
                                    selection: NSRange?, query: String?, mode: SearchMode?,
                                    nearDistance: Int, scrollPosition: CGPoint?,
                                    annotation: Annotation? = nil, tocTitle: String? = nil) async -> Bool {
        guard await awaitBackendRender(publication), !Task.isCancelled,
              let reader = viewModel, publication.isCurrent(in: reader),
              renderedBackendPublication?.token == publication.token,
              currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true else { return false }
        // No suspension separates this ownership check from enqueue. A stale
        // presentation must not join a replacement's queue, whose predecessor
        // cancellation is intentionally retained by the original SerialTaskQueue.
        let outcome = BackendPresentationOutcome()
        let task = taskQueue.enqueue { [weak self] in
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, let reader = viewModel, let storage = textStorage,
                      let rendered = currentRenderResult else { return }
                let isCurrent = {
                    !Task.isCancelled && publication.isCurrent(in: reader)
                        && self.renderedBackendPublication?.token == publication.token
                        && self.currentRenderResult?.sourceText.utf8.elementsEqual(publication.content.nash.utf8) == true
                }
                guard isCurrent() else { return }
                if let selection, selection.location != NSNotFound, selection.location >= 0,
                   selection.length >= 0, selection.location <= storage.length,
                   selection.length <= storage.length - selection.location {
                    setSelectedRange(selection)
                    guard isCurrent() else { return }
                    if window?.isKeyWindow == true { window?.makeFirstResponder(self) }
                }
                guard isCurrent() else { return }
                let focusRange = reader.backendRenderModel?.renderedSegment(for: publication.focusLocator).map {
                    rendered.displayedRange(forSourceRange: $0.visualRange)
                }.flatMap { range -> NSRange? in
                    guard range.location != NSNotFound, range.location >= 0, range.length > 0,
                          range.location <= storage.length, range.length <= storage.length - range.location else { return nil }
                    return range
                }
                var matches: [NSRange] = []
                if let query, !query.isEmpty {
                    guard isCurrent() else { return }
                    matches = storage.highlightSearchText(searchText: query, mode: mode,
                        baseColor: .highlightText, nearDistance: nearDistance)
                }
                guard isCurrent() else { return }
                let target = focusRange.map { focus in
                    matches.first { NSIntersectionRange($0, focus).length > 0 } ?? focus
                } ?? matches.first
                if let target { scrollAndShowFindIndicator(for: target, validating: isCurrent) }
                guard isCurrent() else { return }
                if let annotation, annotation.bkId == reader.currentBook?.id,
                   annotation.contentId == publication.content.id {
                    let range = displayedRange(for: annotation)
                    guard range.location != NSNotFound, range.location >= 0, range.length >= 0,
                          range.location <= storage.length, range.length <= storage.length - range.location else { return }
                    scrollAndShowFindIndicator(for: range, validating: isCurrent)
                }
                guard isCurrent() else { return }
                if focusRange == nil, let tocTitle, !tocTitle.isEmpty {
                    if let range = storage.string.findTOCMatchingRange(title: tocTitle) {
                        scrollAndShowFindIndicator(for: range, validating: isCurrent)
                    } else if isCurrent() {
                        scrollToBeginningOfDocument(nil)
                    }
                }
                guard isCurrent() else { return }
                if let scrollPosition { applyBackendScrollPosition(scrollPosition, validating: isCurrent) }
                guard isCurrent() else { return }
                outcome.applied = true
            }
        }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        return outcome.applied && !Task.isCancelled && !task.isCancelled
    }

    @MainActor
    private func applyBackendScrollPosition(_ position: CGPoint, validating isCurrent: () -> Bool) {
        guard isCurrent(), let scrollView = enclosingScrollView,
              position.y > 0, let tlm = textLayoutManager else { return }
        let viewportHeight = max(scrollView.contentView.bounds.height, 400)
        let targetY = position.y + viewportHeight
        tlm.enumerateTextLayoutFragments(from: tlm.documentRange.location, options: [.ensuresLayout]) { fragment in
            fragment.layoutFragmentFrame.maxY < targetY
        }
        guard isCurrent() else { return }
        scrollView.contentView.layoutSubtreeIfNeeded()
        guard isCurrent() else { return }
        scrollView.contentView.scroll(to: NSPoint(x: .zero, y: max(0, position.y)))
        guard isCurrent() else { return }
        scrollView.reflectScrolledClipView(scrollView.contentView)
        guard isCurrent() else { return }
        tlm.textViewportLayoutController.layoutViewport()
    }

    @MainActor
    func highlightAndScrollToAnns(_ ann: Annotation) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner) else { return }
                let r = displayedRange(for: ann)
                scrollAndShowFindIndicator(for: r, validating: {
                    !Task.isCancelled && self.annotationActionIsCurrent(owner)
                })
            }
        }
    }

    @MainActor
    func highlightAndScrollToText(_ searchText: String, mode: SearchMode?, nearDistance: Int) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner),
                      let firstRange = textStorage?.highlightSearchText(
                    searchText: searchText,
                    mode: mode,
                    baseColor: .highlightText,
                    nearDistance: nearDistance
                ).first else { return }
                scrollAndShowFindIndicator(for: firstRange, validating: {
                    !Task.isCancelled && self.annotationActionIsCurrent(owner)
                })
            }
        }
    }

    @MainActor
    func scrollToTOC(title: String) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        taskQueue.enqueue { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner) else { return }
                guard let text = textStorage?.string else { return }

                if let range = text.findTOCMatchingRange(title: title) {
                    scrollAndShowFindIndicator(for: range, validating: {
                        !Task.isCancelled && self.annotationActionIsCurrent(owner)
                    })
                } else if !Task.isCancelled, annotationActionIsCurrent(owner) {
                    scrollToBeginningOfDocument(nil)
                }
            }
        }
    }

    func scrollTo(_ scrollPos: CGPoint) async {
        guard let owner = captureAnnotationActionOwner() else { return }
        await taskQueue.enqueue { [weak self] in
            guard let self else { return }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled, annotationActionIsCurrent(owner) else { return }
                if case .backend = owner {
                    applyBackendScrollPosition(scrollPos, validating: {
                        !Task.isCancelled && self.annotationActionIsCurrent(owner)
                    })
                    return
                }
                guard let scrollView = enclosingScrollView,
                      scrollPos.y > 0, let tlm = textLayoutManager
                else { return }

                let viewportHeight = max(scrollView.contentView.bounds.height, 400)
                let targetY = scrollPos.y + viewportHeight
                tlm.enumerateTextLayoutFragments(
                    from: tlm.documentRange.location, options: [.ensuresLayout]
                ) { fragment in
                    fragment.layoutFragmentFrame.maxY < targetY
                }
                scrollView.contentView.layoutSubtreeIfNeeded()
                scrollView.contentView.scroll(to: NSPoint(x: .zero, y: max(0, scrollPos.y)))
                scrollView.reflectScrolledClipView(scrollView.contentView)
                tlm.textViewportLayoutController.layoutViewport()
            }
        }.value
    }

    private func scrollAndShowFindIndicator(for range: NSRange, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        textLayoutManager?.ensureLayout(for: range)
        guard isCurrent?() ?? true else { return }
        scrollRangeToVisible(range)
        guard isCurrent?() ?? true else { return }
        enclosingScrollView?.contentView.layoutSubtreeIfNeeded()
        guard isCurrent?() ?? true else { return }
        textLayoutManager?.textViewportLayoutController.layoutViewport()
        guard isCurrent?() ?? true else { return }
        showFindIndicator(for: range)
    }
}


extension IbarotTextView {
    func regressionAwaitQueuedRender() async { await queuedBackendRender?.task.value }
    func regressionDrainQueue() async { await taskQueue.enqueue {}.value }
    func regressionEnqueue(_ operation: @escaping @Sendable () async -> Void) -> Task<Void,Never> { taskQueue.enqueue(operation: operation) }
    func regressionCaptureActionOwner() -> (@MainActor () -> Bool)? {
        guard let owner = captureAnnotationActionOwner() else { return nil }
        return { [weak self] in self?.annotationActionIsCurrent(owner) == true }
    }
}
