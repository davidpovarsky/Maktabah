import SwiftUI
import UIKit

/// A customized UITextView designed specifically for Arabic text and annotations, mirroring AppKit's IbarotTextView behavior.
// MARK: - Pull Navigation Indicator

enum PullDirection {
    case prev, next
}

class PullNavigationIndicatorView: UIView {
    private let chevronView = UIImageView()
    private let label = UILabel()
    private let stackView = UIStackView()
    private let direction: PullDirection

    init(direction: PullDirection) {
        self.direction = direction
        super.init(frame: .zero)
        setupView()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupView() {
        let symbolName = direction == .prev ? "chevron.compact.up" : "chevron.compact.down"
        let config = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        chevronView.image = UIImage(systemName: symbolName, withConfiguration: config)
        chevronView.tintColor = .secondaryLabel
        chevronView.contentMode = .scaleAspectFit

        label.text = direction == .prev
            ? String(localized: "Previous Page")
            : String(localized: "Next Page")
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        label.textAlignment = .center

        if direction == .prev {
            stackView.addArrangedSubview(chevronView)
            stackView.addArrangedSubview(label)
        } else {
            stackView.addArrangedSubview(label)
            stackView.addArrangedSubview(chevronView)
        }
        stackView.axis = .vertical
        stackView.alignment = .center
        stackView.spacing = 2
        stackView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        alpha = 0
    }

    func updateProgress(_ progress: CGFloat) {
        let clamped = min(max(progress, 0), 1)
        alpha = clamped
        let scale = 0.8 + 0.2 * clamped
        transform = CGAffineTransform(scaleX: scale, y: scale)

        if clamped >= 1.0 {
            chevronView.tintColor = .label
            label.textColor = .label
        } else {
            chevronView.tintColor = .secondaryLabel
            label.textColor = .secondaryLabel
        }
    }

    func reset() {
        UIView.animate(withDuration: 0.2) {
            self.alpha = 0
            self.transform = .identity
        }
    }
}

enum ReaderTextIndexMapper {
    static func sourceCharacterIndex(
        forDisplayedIndex displayedIndex: Int,
        sourceText: String,
        showHarakat: Bool
    ) -> Int {
        guard !showHarakat else { return displayedIndex }
        var displayedOffset = 0
        var sourceOffset = 0
        for scalar in sourceText.unicodeScalars {
            let scalarLength = String(scalar).utf16.count
            if scalar.isArabicHarakat {
                sourceOffset += scalarLength
                continue
            }
            if displayedOffset >= displayedIndex { return sourceOffset }
            displayedOffset += scalarLength
            sourceOffset += scalarLength
        }
        return sourceOffset
    }

    static func displayedRange(
        forSourceRange range: NSRange,
        sourceText: String,
        showHarakat: Bool
    ) -> NSRange {
        guard !showHarakat else { return range }
        let nsText = sourceText as NSString
        let boundedStart = min(max(0, range.location), nsText.length)
        let boundedEnd = min(max(boundedStart, NSMaxRange(range)), nsText.length)
        let prefixLength = (nsText.substring(to: boundedStart).removingHarakat() as NSString).length
        let endLength = (nsText.substring(to: boundedEnd).removingHarakat() as NSString).length
        return NSRange(location: prefixLength, length: endLength - prefixLength)
    }
}

fileprivate struct RenderSignature: Hashable {
    let contentID: Int
    let textHash: Int
    let textLength: Int
    let showHarakat: Bool
    let isMultiLanguage: Bool
    let isImported: Bool
    let fontName: String
    let fontSize: CGFloat
    let lineHeight: Double
}

fileprivate struct AnnotationRenderSignature: Hashable {
    let id: Int64?
    let range: NSRange
    let diacriticsRange: NSRange
    let colorHex: String
    let type: Int
}

fileprivate struct DecorationSignature: Hashable {
    let renderSignature: RenderSignature
    let annotations: [AnnotationRenderSignature]
    let searchText: String
    let searchMode: String
    let nearDistance: Int
    let clickableAnnotations: Bool
    let highlightTerms: [String]?
    let selectedSegmentRange: NSRange?
}

/// SwiftUI Wrapper for iOSCustomIbarotTextView
struct iOSIbarotTextView: UIViewRepresentable {
    @Binding var text: String
    var annotations: [Annotation] = []
    var searchEvent: ReaderHighlightEvent? = nil
    var annotationEvent: ReaderAnnotationEvent? = nil
    var targetAnnotation: Annotation? = nil
    var selectedSegmentRange: NSRange? = nil
    var isMultiLanguage: Bool = false
    var isImported: Bool = false
    var enhancedUnderline: Bool = false

    var viewModel: ReaderViewModel

    // Callbacks for the ViewModel to handle menu actions
    var onAddAnnotation: ((NSRange, AnnotationMode, String, UIColor) -> Void)?
    var onTapAnnotation: ((Int64) -> Void)?
    var onTapTextCharacterIndex: ((Int) -> Void)?
    var onManualScrollAwayFromSearchResult: (() -> Void)? = nil

    // Pull-to-navigate callbacks
    var onNavigateNext: (() -> Void)?
    var onNavigatePrev: (() -> Void)?

    var state = TextViewState.shared

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.clipsToBounds = true

        let textView = iOSCustomIbarotTextView()
        textView.accessibilityIdentifier = "reader-text"
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.delegate = context.coordinator
        textView.alwaysBounceVertical = true
        let tapRecognizer = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTextTap(_:)))
        tapRecognizer.cancelsTouchesInView = false
        tapRecognizer.delaysTouchesBegan = false
        tapRecognizer.delaysTouchesEnded = false
        tapRecognizer.delegate = context.coordinator
        textView.addGestureRecognizer(tapRecognizer)
        for recognizer in textView.gestureRecognizers ?? [] {
            guard recognizer !== tapRecognizer else { continue }
            if recognizer is UILongPressGestureRecognizer {
                tapRecognizer.require(toFail: recognizer)
            }
        }

        setupClosure(for: textView, context: context)

        container.addSubview(textView)

        // Pull navigation indicators
        let topIndicator = PullNavigationIndicatorView(direction: .prev)
        topIndicator.translatesAutoresizingMaskIntoConstraints = false
        topIndicator.tag = 1001
        container.addSubview(topIndicator)

        let bottomIndicator = PullNavigationIndicatorView(direction: .next)
        bottomIndicator.translatesAutoresizingMaskIntoConstraints = false
        bottomIndicator.tag = 1002
        container.addSubview(bottomIndicator)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: container.topAnchor),
            textView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            textView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            topIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            topIndicator.topAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor, constant: 8),
            topIndicator.heightAnchor.constraint(equalToConstant: 44),

            bottomIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            bottomIndicator.bottomAnchor.constraint(equalTo: container.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            bottomIndicator.heightAnchor.constraint(equalToConstant: 44),
        ])

        context.coordinator.topIndicator = topIndicator
        context.coordinator.bottomIndicator = bottomIndicator

        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let textView = uiView.subviews.first as? iOSCustomIbarotTextView else { return }

        context.coordinator.parent = self
        updateTextAlignmentAndSemantics(for: textView)
        setupViewModelClosure(for: textView, context: context)

        if context.coordinator.lastBackgroundColorIndex != state.backgroundColorIndex {
            context.coordinator.lastBackgroundColorIndex = state.backgroundColorIndex
            if let tlm = textView.textLayoutManager {
                tlm.invalidateLayout(for: tlm.documentRange)
                textView.setNeedsDisplay()
            }
        }

        let rendered = resolveRenderedContent(textView: textView, context: context)

        #if DEBUG
        ReaderRenderedHighlightInspector.updateDiagnostics(
            for: textView,
            searchRanges: rendered.searchRanges,
            currentLocator: viewModel.currentLocator?.persistenceKey,
            renderGeneration: context.coordinator.renderGeneration
        )
        #endif

        if let pendingTarget = viewModel.consumePendingReaderScrollTarget(for: viewModel.currentLocator) {
            switch pendingTarget {
            case .top:
                scrollTextViewToTop(textView)
            case .bottom:
                scrollTextViewToBottom(textView)
                let expectedContentId = viewModel.currentContentId
                DispatchQueue.main.async { [weak textView, weak viewModel] in
                    guard let textView, let viewModel, viewModel.currentContentId == expectedContentId else { return }
                    self.scrollTextViewToBottom(textView)
                }
            }
            viewModel.needsScrollRestore = false
            context.coordinator.restoredContentId = viewModel.currentContentId
        } else {
            restoreScrollAndSelectionIfNeeded(textView: textView, context: context)
        }

        handleTargetAnnotationAndSearchHighlight(
            textView: textView,
            context: context,
            searchRanges: rendered.searchRanges
        )
    }

    private func setupClosure(for textView: iOSCustomIbarotTextView, context: Context) {
        textView.onHighlight = { sourceRange, sourceText in
            let color = UserDefaults.standard.recentHighlightColors.first ?? .yellow
            onAddAnnotation?(sourceRange, .highlight, sourceText, color)
        }
        textView.onUnderline = { sourceRange, sourceText in
            let color = UserDefaults.standard.recentUnderlineColors.first ?? .label
            onAddAnnotation?(sourceRange, .underline, sourceText, color)
        }

        setupViewModelClosure(for: textView, context: context)
    }

    private func setupViewModelClosure(for textView: iOSCustomIbarotTextView, context: Context) {
        viewModel.fetchScrollPosition = { [weak textView, weak coordinator = context.coordinator] in
            guard let textView,
                  textView.window != nil,
                  !textView.isRestoringScroll,
                  textView.bounds.height > 0
            else {
                return coordinator?.lastKnownScrollPosition
            }

            let effectiveTopInset = max(textView.adjustedContentInset.top, textView.safeAreaInsets.top)
            let liveDocY = max(0, textView.contentOffset.y + effectiveTopInset)

            if liveDocY <= 0, let cached = coordinator?.lastKnownScrollPosition, cached.y > 0 {
                return cached
            }

            let pos = CGPoint(x: 0, y: liveDocY)
            coordinator?.lastKnownScrollPosition = pos
            return pos
        }
        viewModel.fetchSelectedRange = { [weak textView] in
            textView?.selectedRange
        }
        viewModel.fetchVisibleSourceCharacterIndex = { [weak textView, weak viewModel, weak coordinator = context.coordinator] in
            guard let textView, let viewModel, let coordinator, textView.window != nil,
                  coordinator.parent.viewModel === viewModel,
                  let key = coordinator.lastRenderKey,
                  key.bookId == viewModel.currentBook?.id, key.contentId == viewModel.currentContentId,
                  let rendered = textView.currentRenderResult,
                  rendered.sourceText.utf8.elementsEqual(viewModel.contentText.utf8),
                  !textView.isRestoringScroll else { return nil }
            let top = max(0, textView.contentOffset.y + textView.adjustedContentInset.top)
            let point = CGPoint(x: textView.bounds.midX, y: top + textView.textContainerInset.top + 1)
            guard let position = textView.closestPosition(to: point) else { return nil }
            let displayed = textView.offset(from: textView.beginningOfDocument, to: position)
            return rendered.sourceCharacterIndex(forDisplayedIndex: displayed)
        }
        viewModel.isNativeReaderTextVisible = { [weak textView, weak viewModel, weak coordinator = context.coordinator] sceneID, sourceRange in
            guard let textView, let viewModel, let coordinator,
                  coordinator.parent.viewModel === viewModel,
                  let key = coordinator.lastRenderKey,
                  key.bookId == viewModel.currentBook?.id,
                  key.contentId == viewModel.currentContentId,
                  let rendered = textView.currentRenderResult,
                  !textView.isRestoringScroll else { return false }
            return ReaderNativeTextVisibility.isVisible(
                textView: textView, sceneID: sceneID,
                expectedSource: viewModel.contentText, renderedSource: rendered.sourceText,
                renderedText: rendered.attributedString.string, sourceRange: sourceRange,
                displayedRange: { rendered.displayedRange(forSourceRange: $0) }
            )
        }
    }

    private func resolveRenderedContent(
        textView: iOSCustomIbarotTextView,
        context: Context
    ) -> RenderedAttributedContent {
        let isSearchEventForThisContent = searchEvent != nil && searchEvent?.contentId == viewModel.currentContentId
        let activeSearchEventId = isSearchEventForThisContent ? searchEvent?.id : nil

        let currentKey = RenderCacheKey(
            bookId: viewModel.currentBook?.id,
            contentId: viewModel.currentContentId,
            text: text,
            annotations: annotations,
            searchEventId: activeSearchEventId,
            selectedSegmentRange: selectedSegmentRange,
            highlightTerms: viewModel.highlightTerms,
            showHarakat: state.showHarakat,
            clickableAnnotation: state.clickableAnnotation,
            enhancedUnderline: enhancedUnderline,
            isMultiLanguage: isMultiLanguage,
            isImported: isImported,
            fontName: state.fontName,
            fontSize: state.fontSize,
            lineHeight: state.lineHeight
        )

        if let lastKey = context.coordinator.lastRenderKey, lastKey == currentKey,
           let cached = context.coordinator.lastRenderedContent
        {
            return cached
        }

        context.coordinator.renderGeneration += 1
        let newlyRendered = renderAttributedContent(
            textView: textView,
            context: context,
            isSearchEventForThisContent: isSearchEventForThisContent
        )
        context.coordinator.lastRenderKey = currentKey
        context.coordinator.lastRenderedContent = newlyRendered

        textView.attributedText = newlyRendered.attributedString
        textView.invalidateIntrinsicContentSize()
        textView.setNeedsLayout()
        textView.layoutIfNeeded()
        return newlyRendered
    }

    private func updateTextAlignmentAndSemantics(for textView: iOSCustomIbarotTextView) {
        let targetAlignment: NSTextAlignment = isMultiLanguage ? .natural : .right
        if textView.textAlignment != targetAlignment {
            textView.textAlignment = targetAlignment
        }

        let targetSemantic: UISemanticContentAttribute = isMultiLanguage ? .unspecified : .forceRightToLeft
        if textView.semanticContentAttribute != targetSemantic {
            textView.semanticContentAttribute = targetSemantic
        }
    }

    struct RenderCacheKey: Equatable {
        let bookId: Int?
        let contentId: Int
        let text: String
        let annotations: [Annotation]
        let searchEventId: UUID?
        let selectedSegmentRange: NSRange?
        let highlightTerms: [String]?
        let showHarakat: Bool
        let clickableAnnotation: Bool
        let enhancedUnderline: Bool
        let isMultiLanguage: Bool
        let isImported: Bool
        let fontName: String
        let fontSize: CGFloat
        let lineHeight: Double
    }

    struct RenderedAttributedContent {
        let attributedString: NSMutableAttributedString
        let searchRanges: [NSRange]
    }

    private func renderAttributedContent(
        textView: iOSCustomIbarotTextView,
        context: Context,
        isSearchEventForThisContent: Bool
    ) -> RenderedAttributedContent {
        let renderer = ArabicTextRenderer()
        let renderResult = renderer.render(
            bookId: viewModel.currentBook?.id,
            contentId: viewModel.currentContentId,
            text: text,
            highlightColor: UIColor.header,
            showHarakat: state.showHarakat,
            isMultiLanguage: isMultiLanguage,
            isImported: isImported
        )

        textView.currentRenderResult = renderResult
        context.coordinator.currentRenderResult = renderResult

        let attributedString = NSMutableAttributedString(attributedString: renderResult.attributedString)
        renderer.applyAnnotations(
            annotations,
            to: attributedString,
            showHarakat: state.showHarakat,
            replacementEvents: renderResult.replacementEvents,
            harakatEvents: renderResult.harakatEvents,
            cleaningEvents: renderResult.cleaningEvents
        )

        if state.clickableAnnotation {
            applyClickableAnnotationLinks(to: attributedString)
        }

        var searchRanges: [NSRange] = []

        if isSearchEventForThisContent, let event = searchEvent, !event.query.isEmpty {
            if event.isTOC {
                if let range = attributedString.string.findTOCMatchingRange(title: event.query) {
                    searchRanges = [range]
                }
            } else {
                searchRanges = attributedString.highlightSearchText(
                    searchText: event.query,
                    mode: event.mode,
                    baseColor: .highlightText,
                    nearDistance: event.nearDistance
                )
            }
        } else if let highlightTerms = viewModel.highlightTerms, !highlightTerms.isEmpty {
            searchRanges = attributedString.highlightSearchText(
                searchText: "",
                mode: nil,
                baseColor: .highlightText,
                nearDistance: 10,
                highlightTerms: highlightTerms
            )
        }

        if let selectedSegmentRange {
            let displayedSelected = renderResult.displayedRange(forSourceRange: selectedSegmentRange)
            if displayedSelected.location != NSNotFound,
               displayedSelected.location >= 0,
               displayedSelected.length > 0,
               displayedSelected.location + displayedSelected.length <= attributedString.length {
                ReaderSelectionBackground.apply(
                    to: attributedString, range: displayedSelected,
                    attribute: .backgroundColor,
                    color: UIColor.systemBlue.withAlphaComponent(0.14)
                )
            }
        }

        return RenderedAttributedContent(
            attributedString: attributedString,
            searchRanges: searchRanges
        )
    }

    private func applyClickableAnnotationLinks(to attributedString: NSMutableAttributedString) {
        attributedString.enumerateAttribute(
            NSAttributedString.Key("annotationID"),
            in: NSRange(location: 0, length: attributedString.length)
        ) { value, range, _ in
            if let id = value as? Int64, let url = URL(string: "annotation://\(id)") {
                attributedString.addAttribute(.link, value: url, range: range)
            }
        }
    }

    private func restoreScrollAndSelectionIfNeeded(textView: iOSCustomIbarotTextView, context: Context) {
        let isNewContent = context.coordinator.restoredContentId != viewModel.currentContentId
            || context.coordinator.restoredBookId != viewModel.currentBook?.id
        guard isNewContent || viewModel.needsScrollRestore else { return }

        let targetDocY = viewModel.readerState.scrollPosition?.y ?? (isNewContent ? 0 : nil)
        if let targetDocY {
            context.coordinator.lastKnownScrollPosition = CGPoint(x: 0, y: targetDocY)
            textView.pendingRestoreOffset = targetDocY
            if textView.bounds.height > 0 {
                textView.applyPendingScrollRestore()
            }
        }

        if let range = viewModel.readerState.selectedRange,
           range.location >= 0,
           range.location + range.length <= textView.textStorage.length
        {
            textView.selectedRange = range
        }
        viewModel.needsScrollRestore = false
        context.coordinator.restoredContentId = viewModel.currentContentId
        context.coordinator.restoredBookId = viewModel.currentBook?.id
    }

    private func handleTargetAnnotationAndSearchHighlight(
        textView: iOSCustomIbarotTextView,
        context: Context,
        searchRanges: [NSRange]
    ) {
        guard textView.window != nil else { return }

        if let target = targetAnnotation {
            context.coordinator.animationTask?.cancel()
            context.coordinator.animationTask = Task { @MainActor [weak textView] in
                await textView?.highlighAndScrollToAnns(target)
            }
            return
        }

        if let event = annotationEvent,
           event.annotation.contentId == viewModel.currentContentId,
           context.coordinator.lastHandledAnnotationEventId != event.id
        {
            context.coordinator.lastHandledAnnotationEventId = event.id
            context.coordinator.animationTask?.cancel()
            context.coordinator.animationTask = Task { @MainActor [weak textView] in
                await textView?.highlighAndScrollToAnns(event.annotation)
            }
        }

        if let event = searchEvent,
           event.contentId == viewModel.currentContentId,
           !searchRanges.isEmpty || event.isTOC,
           context.coordinator.lastHandledSearchEventId != event.id
        {
            context.coordinator.lastHandledSearchEventId = event.id
            context.coordinator.animationTask?.cancel()
            context.coordinator.animationTask = Task { @MainActor [weak textView] in
                if let firstRange = searchRanges.first {
                    textView?.textLayoutManager?.ensureLayout(for: firstRange)
                    textView?.scrollRangeToVisible(firstRange)
                    await textView?.popupText(for: searchRanges)
                } else if event.isTOC, let tv = textView {
                    let effectiveTopInset = max(tv.adjustedContentInset.top, tv.safeAreaInsets.top)
                    tv.setContentOffset(CGPoint(x: 0, y: -effectiveTopInset), animated: true)
                }
            }
        } else if let selectedSegmentRange,
                  let renderResult = textView.currentRenderResult {
            let displayedSelected = renderResult.displayedRange(forSourceRange: selectedSegmentRange)
            if displayedSelected.location != NSNotFound, displayedSelected.length > 0 {
                DispatchQueue.main.async { [weak textView] in
                    textView?.textLayoutManager?.ensureLayout(for: displayedSelected)
                    textView?.scrollRangeToVisible(displayedSelected)
                }
            }
        }
    }

    private func scrollTextViewToTop(_ textView: UITextView) {
        let topY = -textView.adjustedContentInset.top
        textView.setContentOffset(CGPoint(x: 0, y: topY), animated: false)
    }

    private func scrollTextViewToBottom(_ textView: UITextView) {
        textView.layoutIfNeeded()
        let minY = -textView.adjustedContentInset.top
        let maxY = max(
            minY,
            textView.contentSize.height - textView.bounds.height + textView.adjustedContentInset.bottom
        )
        textView.setContentOffset(CGPoint(x: 0, y: maxY), animated: false)
    }

    class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: iOSIbarotTextView
        var currentRenderResult: ArabicRenderResult?
        var restoredBookId: Int?
        var restoredContentId: Int?
        var lastKnownScrollPosition: CGPoint?
        var lastHandledSearchEventId: UUID?
        var lastHandledAnnotationEventId: UUID?
        var lastRenderKey: RenderCacheKey?
        var lastRenderedContent: RenderedAttributedContent?
        var lastBackgroundColorIndex: Int?
        var animationTask: Task<Void, Never>?
        var renderGeneration: Int = 0
        private var lastSelectionChangeDate: Date?
        private var manualDragStartOffset: CGFloat?
        private var didClearSearchForCurrentDrag = false

        // Pull-to-navigate state (delegated to ReaderPullNavigationStateMachine)
        weak var topIndicator: PullNavigationIndicatorView?
        weak var bottomIndicator: PullNavigationIndicatorView?
        private let pullStateMachine = ReaderPullNavigationStateMachine(pullThreshold: 80)
        private let hapticGenerator = UIImpactFeedbackGenerator(style: .medium)

        init(_ parent: iOSIbarotTextView) {
            self.parent = parent
        }

        deinit {
            animationTask?.cancel()
        }

        @objc func handleTextTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  recognizer.numberOfTouches == 1,
                  let textView = recognizer.view as? UITextView else { return }

            guard textView.selectedRange.length == 0 else { return }
            guard !textView.isDragging,
                  !textView.isDecelerating else { return }

            let point = recognizer.location(in: textView)
            DispatchQueue.main.async { [weak self, weak textView] in
                guard let self, let textView else { return }
                guard textView.selectedRange.length == 0 else { return }
                guard let characterIndex = self.characterIndex(in: textView, at: point) else { return }

                if characterIndex < textView.textStorage.length,
                   textView.textStorage.attribute(.link, at: characterIndex, effectiveRange: nil) != nil {
                    return
                }

                let sourceIndex = self.currentRenderResult?
                    .sourceCharacterIndex(forDisplayedIndex: characterIndex) ?? characterIndex
                self.parent.onTapTextCharacterIndex?(sourceIndex)
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let textView = gestureRecognizer.view as? UITextView else { return true }

            if textView.selectedRange.length > 0 {
                return false
            }

            if textView.isDragging || textView.isDecelerating {
                return false
            }

            if let lastSelectionChangeDate,
               Date().timeIntervalSince(lastSelectionChangeDate) < 0.35 {
                return false
            }

            return true
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if textView.selectedRange.length > 0 {
                lastSelectionChangeDate = Date()
            }
        }

        private func characterIndex(in textView: UITextView, at point: CGPoint) -> Int? {
            guard textView.bounds.contains(point) else { return nil }
            guard let closestPosition = textView.closestPosition(to: point) else { return nil }
            let index = textView.offset(from: textView.beginningOfDocument, to: closestPosition)
            guard index >= 0, index <= textView.textStorage.length else { return nil }
            return index
        }

        // MARK: - Pull-to-Navigate Scroll Detection

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            ReaderNavigationChromeScrollReporter.report(scrollView, reader: parent.viewModel, beginsDrag: true)
            manualDragStartOffset = scrollView.contentOffset.y
            didClearSearchForCurrentDrag = false
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if scrollView.isDragging || scrollView.isDecelerating || scrollView.isTracking {
                updateLastKnownScrollPosition(from: scrollView)
            }

            (scrollView as? iOSCustomIbarotTextView)?.updateViewportAccessibilityMetadata()
            if !didClearSearchForCurrentDrag,
               ReaderSearchContextCoordinator.shouldClearAfterScroll(
                   startOffsetY: manualDragStartOffset.map(Double.init),
                   currentOffsetY: Double(scrollView.contentOffset.y),
                   viewportHeight: Double(scrollView.bounds.height),
                   isManualUserDrag: scrollView.isDragging || scrollView.isTracking,
                   hasActiveHighlight: parent.viewModel.hasActiveSearchHighlight
               ) {
                didClearSearchForCurrentDrag = true
                parent.onManualScrollAwayFromSearchResult?()
            }
            let offsetY = scrollView.contentOffset.y
            let contentHeight = scrollView.contentSize.height
            let boundsHeight = scrollView.bounds.height
            let adjustedTopInset = scrollView.adjustedContentInset.top
            let adjustedBottomInset = scrollView.adjustedContentInset.bottom

            // Pull-to-navigate single-source state machine handling (BUG-02 fix)
            let topOverscroll = -(offsetY + adjustedTopInset)
            let maxOffsetY = contentHeight + adjustedBottomInset - boundsHeight
            let effectiveMaxOffsetY = max(maxOffsetY, -adjustedTopInset)
            let bottomOverscroll = offsetY - effectiveMaxOffsetY

            let isRestoring = (scrollView as? iOSCustomIbarotTextView)?.isRestoringScroll ?? false
            ReaderNavigationChromeScrollReporter.report(scrollView, reader: parent.viewModel)
            let transition = pullStateMachine.handleScroll(
                topOverscroll: topOverscroll,
                bottomOverscroll: bottomOverscroll,
                isTracking: scrollView.isTracking,
                isRestoringScroll: isRestoring
            )

            if transition.shouldTriggerHaptic {
                hapticGenerator.impactOccurred()
            }

            switch transition.direction {
            case .prev:
                topIndicator?.updateProgress(transition.progress)
                bottomIndicator?.reset()
            case .next:
                bottomIndicator?.updateProgress(transition.progress)
                topIndicator?.reset()
            case nil:
                topIndicator?.reset()
                bottomIndicator?.reset()
            }
        }

        func updateLastKnownScrollPosition(from scrollView: UIScrollView) {
            guard let customTextView = scrollView as? iOSCustomIbarotTextView,
                  !customTextView.isRestoringScroll,
                  scrollView.window != nil,
                  scrollView.bounds.height > 0
            else { return }
            let topInset = max(scrollView.adjustedContentInset.top, scrollView.safeAreaInsets.top)
            let docY = max(0, scrollView.contentOffset.y + topInset)
            lastKnownScrollPosition = CGPoint(x: 0, y: docY)
        }

        func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {
            ReaderNavigationChromeScrollReporter.report(scrollView, reader: parent.viewModel, reachedTop: true)
            updateLastKnownScrollPosition(from: scrollView)
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            updateLastKnownScrollPosition(from: scrollView)

            defer {
                if !decelerate { manualDragStartOffset = nil }
                topIndicator?.reset()
                bottomIndicator?.reset()
            }

            if let direction = pullStateMachine.handleEndDragging(willDecelerate: decelerate) {
                switch direction {
                case .prev:
                    parent.onNavigatePrev?()
                case .next:
                    parent.onNavigateNext?()
                }
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            manualDragStartOffset = nil
            pullStateMachine.reset()
            updateLastKnownScrollPosition(from: scrollView)
        }

        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
            updateLastKnownScrollPosition(from: scrollView)
        }

        func textView(
            _ textView: UITextView,
            primaryActionFor textItem: UITextItem,
            defaultAction: UIAction
        ) -> UIAction? {
            // 1. Check if the item is a link
            if case let .link(url) = textItem.content {
                // 2. Extract your custom logic
                if url.scheme == "annotation",
                   let idString = url.host,
                   let annId = Int64(idString)
                {
                    // 3. Return an action that performs your logic
                    return UIAction { [weak self] _ in
                        self?.parent.onTapAnnotation?(annId)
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

            let menuChildren: [UIMenuElement] = if let existing = parent.viewModel.findBestAnnotation(for: sourceRange) {
                buildExistingAnnotationMenuChildren(for: existing)
            } else {
                buildNewAnnotationMenuChildren(sourceRange: sourceRange, sourceText: sourceText)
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
            actions.insert(customMenu, at: 1)
            return UIMenu(children: actions)
        }

        private func buildExistingAnnotationMenuChildren(for existing: Annotation) -> [UIMenuElement] {
            let editAction = UIAction(
                title: String(localized: .Annotation.editNote),
                image: UIImage(systemName: "square.and.pencil")
            ) { [weak self] _ in
                if let id = existing.id {
                    self?.parent.onTapAnnotation?(id)
                }
            }

            let deleteTitle = existing.note == nil ? String(localized: .Annotation.deleteHighlight) : String(localized: .Annotation.deleteHighlightNote)
            let deleteAction = UIAction(
                title: deleteTitle,
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                if let id = existing.id {
                    try? self?.parent.viewModel.deleteAnnotation(id: id)
                }
            }

            return [editAction, deleteAction]
        }

        private func buildNewAnnotationMenuChildren(sourceRange: NSRange, sourceText: String) -> [UIMenuElement] {
            let colors = Array(UserDefaults.standard.recentHighlightColors.prefix(UserDefaults.maxRecentColors))
            let highlightActions = colors.map { color in
                UIAction(
                    title: color.accessibilityName.capitalized,
                    image: UIImage(systemName: "circle.fill")?.withTintColor(color, renderingMode: .alwaysOriginal)
                ) { [weak self] _ in
                    self?.parent.onAddAnnotation?(sourceRange, .highlight, sourceText, color)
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
            ) { [weak self] _ in
                self?.parent.onAddAnnotation?(sourceRange, .underline, sourceText, underlineColor)
            }

            return [highlightMenu, underlineAction]
        }

        private func shareContent(sourceText: String, sourceRange: NSRange) -> String? {
            guard let selectedText = substring(sourceText, in: sourceRange)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !selectedText.isEmpty else { return nil }

            return parent.viewModel.getShareReference(for: selectedText)
        }

        private func substring(_ text: String, in range: NSRange) -> String? {
            guard range.location >= 0,
                  range.length > 0,
                  range.location + range.length <= (text as NSString).length else { return nil }

            return (text as NSString).substring(with: range)
        }

        private func presentShareSheet(
            content: String,
            from textView: UITextView,
            selectedRange: NSRange
        ) {
            guard let topVC = ReusableFunc.getTopViewController() else { return }

            let activityVC = UIActivityViewController(
                activityItems: [content],
                applicationActivities: nil
            )

            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = textView
                popover.sourceRect = selectionRect(in: textView, range: selectedRange)
                popover.permittedArrowDirections = [.up, .down]
            }

            topVC.present(activityVC, animated: true)
        }

        private func selectionRect(in textView: UITextView, range: NSRange) -> CGRect {
            guard let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end)
            else {
                return CGRect(
                    x: textView.bounds.midX,
                    y: textView.bounds.midY,
                    width: 1,
                    height: 1
                )
            }

            let rect = textView.firstRect(for: textRange)
            guard !rect.isNull, !rect.isInfinite else {
                return CGRect(
                    x: textView.bounds.midX,
                    y: textView.bounds.midY,
                    width: 1,
                    height: 1
                )
            }
            return rect
        }
    }
}
