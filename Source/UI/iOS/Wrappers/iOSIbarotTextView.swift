import Combine
import SwiftUI
import UIKit

/// A customized UITextView designed specifically for Arabic text and annotations, mirroring AppKit's IbarotTextView behavior.
class iOSCustomIbarotTextView: UITextView {
    var onHighlight: ((NSRange, String) -> Void)?
    var onUnderline: ((NSRange, String) -> Void)?

    var currentRenderResult: ArabicRenderResult?
    var invalidateAnnotationMenu: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        invalidateAnnotationMenu?()
    }

    private struct ViewportAnchor {
        let sourceCharacterIndex: Int
        /// From the lower edge of the top bar, whose height differs between portrait and landscape.
        let verticalOffset: CGFloat
        /// The height between the bars when the place was taken.
        let freeHeight: CGFloat
    }

    /// Where the reader is: the passage the app brought it to (a found word, a tapped verse, a note), or the first
    /// line when the width changed. Kept until someone scrolls. One turn of the device is several changes of size
    /// and bars, and measuring the place again in the middle of them lost it for good.
    private var keptPlace: ViewportAnchor?
    /// What the text was laid out in when the place was last put on the screen.
    private var placedLayout: PlacedLayout?
    private var settlesUntil: CFTimeInterval = 0
    private var placements = 0
    /// UIKit moves the text along with a changing bar, also when the bar ends at the height it had.
    private var barsChangedAt: CFTimeInterval = 0
    /// UIKit's own corrections and ours are not a reader who scrolls away.
    private var keepsPlaceWhileMoving = false

    private struct PlacedLayout: Equatable {
        let size: CGSize, insets: UIEdgeInsets, textWidth: CGFloat, contentHeight: CGFloat

        func hasSameText(as other: PlacedLayout) -> Bool {
            size == other.size && textWidth == other.textWidth && contentHeight == other.contentHeight
        }
    }

    private var currentLayout: PlacedLayout {
        PlacedLayout(size: bounds.size, insets: adjustedContentInset,
                     textWidth: textContainer.size.width, contentHeight: contentSize.height)
    }

    override var bounds: CGRect {
        willSet {
            guard bounds.width > 0 else { return }
            let changesWidth = abs(newValue.width - bounds.width) > 0.5
            guard changesWidth || abs(newValue.height - bounds.height) > 0.5 else {
                // Moved in an unchanged layout: someone scrolled, also without a finger (VoiceOver, the status bar).
                // When UIKit moves the position itself, the heights or the bars have changed first.
                if keptPlace != nil, !keepsPlaceWhileMoving, abs(newValue.minY - bounds.minY) > 1,
                   CACurrentMediaTime() >= settlesUntil, CACurrentMediaTime() > barsChangedAt + 0.1,
                   placedLayout == currentLayout { releasePlace() }
                return
            }
            guard changesWidth || keptPlace != nil, !isDragging, !isDecelerating else { return }
            if keptPlace != nil {
                holdsPageStart = false
            } else if !holdsPageStart {
                keptPlace = captureViewportAnchor()
            }
            settlesUntil = CACurrentMediaTime() + 1
            placements = 0
        }
        didSet {
            // About 0.4 s after a turn UIKit replaces the estimated height by the real one and goes to the start of the
            // paragraph on the screen, and no layout pass follows by itself: the place was lost there (measured, app 16).
            if keptPlace != nil, !keepsPlaceWhileMoving, bounds.minY != oldValue.minY { setNeedsLayout() }
        }
    }

    func releasePlace() {
        keptPlace = nil
        placedLayout = nil
    }

    /// The same page drawn again, with other marks for example, keeps the place.
    func replaceReaderText(_ text: NSAttributedString) {
        let kept = keepsPlaceWhileMoving
        keepsPlaceWhileMoving = true
        attributedText = text
        keepsPlaceWhileMoving = kept
        placements = 0
    }

    /// Checked in every layout pass for as long as the place is kept, and not for a time after a turn: the bars, the
    /// text's width and its real height arrive when they arrive, and each can make UIKit move the position.
    private func keepPlace() {
        guard keptPlace != nil else { return }
        guard !isDragging, !isDecelerating else { releasePlace(); return }
        if CACurrentMediaTime() >= settlesUntil, let placedLayout, placedLayout.hasSameText(as: currentLayout),
           let line = keptLine() {
            let freeTop = contentOffset.y + adjustedContentInset.top
            if line.maxY > freeTop, line.minY < freeTop + freeHeight {
                // Only the bars came or went (a tap on the page): the text must not jump after them.
                self.placedLayout = currentLayout
                return
            }
        }
        // The limit only guards against heights that never agree.
        guard placements < 40 else { return }
        let before = contentOffset.y
        guard putPlaceBack() else { return }
        if abs(contentOffset.y - before) > 1 { placements += 1 }
        placedLayout = currentLayout
    }

    let state = TextViewState.shared

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        isEditable = false
        isSelectable = true
        textAlignment = .natural
        semanticContentAttribute = .unspecified
        backgroundColor = .clear

        // Disable scrolling if we want SwiftUI ScrollView to handle it,
        // or enable it if this textView takes the whole screen.
        isScrollEnabled = true
        contentInsetAdjustmentBehavior = .always
        // Text fades out under the bars instead of ending at a drawn line.
        if #available(iOS 26.0, *) {
            topEdgeEffect.style = .soft
            bottomEdgeEffect.style = .soft
        }
        textContainerInset = UIEdgeInsets(
            top: 10, left: 10, bottom: 10, right: 10
        )
        linkTextAttributes = [:]

        // Font setup defaults
        font = state.currentFont
    }

    override func layoutSubviews() {
        let kept = keepsPlaceWhileMoving
        keepsPlaceWhileMoving = true
        super.layoutSubviews()
        keepPlace()
        keepsPlaceWhileMoving = kept
        if pendingRestoreOffset != nil {
            applyPendingScrollRestore()
        }
        placePageStart()
        placeOpeningRange()
    }

    private var freeHeight: CGFloat {
        bounds.height - adjustedContentInset.top - adjustedContentInset.bottom
    }

    private func captureViewportAnchor() -> ViewportAnchor? {
        guard textStorage.length > 0 else { return nil }
        let freeTop = contentOffset.y + adjustedContentInset.top
        // Query the active engine before touching layoutManager: that getter
        // irreversibly switches a TextKit 2 UITextView into compatibility mode.
        if textLayoutManager != nil {
            let point = CGPoint(
                x: textContainerInset.left + textContainer.lineFragmentPadding + 1,
                y: contentOffset.y + adjustedContentInset.top + 1
            )
            guard let closest = closestPosition(to: textInputView.convert(point, from: self)) else { return nil }
            let rawIndex = offset(from: beginningOfDocument, to: closest)
            guard rawIndex >= 0, rawIndex <= textStorage.length else { return nil }
            let characterIndex = rawIndex < textStorage.length ? rawIndex
                : (textStorage.string as NSString).rangeOfComposedCharacterSequence(at: textStorage.length - 1).location
            guard let position = position(from: beginningOfDocument, offset: characterIndex) else { return nil }
            let caret = convert(caretRect(for: position), from: textInputView)
            guard caret.minY.isFinite, caret.height.isFinite, caret.height > 0 else { return nil }
            let sourceIndex = currentRenderResult?
                .sourceCharacterIndex(forDisplayedIndex: characterIndex) ?? characterIndex
            return ViewportAnchor(sourceCharacterIndex: sourceIndex,
                                  verticalOffset: caret.minY - freeTop, freeHeight: freeHeight)
        }
        layoutManager.ensureLayout(for: textContainer)

        let point = CGPoint(
            x: textContainerInset.left + textContainer.lineFragmentPadding + 1,
            y: contentOffset.y + adjustedContentInset.top + 1
        )
        let containerPoint = CGPoint(
            x: point.x - textContainerInset.left,
            y: point.y - textContainerInset.top
        )
        let glyphIndex = min(
            layoutManager.glyphIndex(for: containerPoint, in: textContainer),
            max(0, layoutManager.numberOfGlyphs - 1)
        )
        let characterIndex = min(
            layoutManager.characterIndexForGlyph(at: glyphIndex),
            max(0, textStorage.length - 1)
        )
        let glyphRect = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: glyphIndex, length: 1),
            in: textContainer
        )
        let verticalOffset = glyphRect.minY + textContainerInset.top - freeTop
        let sourceIndex = currentRenderResult?
            .sourceCharacterIndex(forDisplayedIndex: characterIndex) ?? characterIndex
        return ViewportAnchor(sourceCharacterIndex: sourceIndex, verticalOffset: verticalOffset, freeHeight: freeHeight)
    }

    /// The kept place as laid out now (TextKit 2 only).
    private func keptLine() -> CGRect? {
        guard let anchor = keptPlace, let textLayoutManager else { return nil }
        let source = NSRange(location: anchor.sourceCharacterIndex, length: 1)
        let displayedRange = currentRenderResult?.displayedRange(forSourceRange: source) ?? source
        guard displayedRange.location != NSNotFound, displayedRange.location < textStorage.length else { return nil }
        // All the text above, too. Its estimated height shrank with every turn, and at the third the place was measured
        // where the page showed other mishnayot. What is already laid out costs nothing again.
        textLayoutManager.ensureLayout(for: NSRange(location: 0, length: NSMaxRange(displayedRange)))
        guard let position = position(from: beginningOfDocument, offset: displayedRange.location) else { return nil }
        let caret = convert(caretRect(for: position), from: textInputView)
        guard caret.minY.isFinite, caret.height.isFinite, caret.height > 0 else { return nil }
        return caret
    }

    /// False while there is nothing to measure yet.
    private func putPlaceBack() -> Bool {
        guard let anchor = keptPlace, textStorage.length > 0, freeHeight > 0 else { return false }
        if let textLayoutManager {
            let minimumY = -adjustedContentInset.top
            // After a change of width everything above has only an estimated height, and so has the whole text,
            // until the page is laid out: the place is measured again, as in scrollReaderRangeToVisible.
            for _ in 0..<3 {
                guard let caret = keptLine() else { return false }
                // In a lower window the kept line stays in its upper third, with what follows it in view. Back in the
                // higher one it returns to where it was.
                let fits = freeHeight >= anchor.freeHeight * 0.9 && anchor.verticalOffset + caret.height <= freeHeight
                let offset = fits ? anchor.verticalOffset : min(anchor.verticalOffset, freeHeight / 3)
                let contentHeight = max(contentSize.height, caret.maxY + textContainerInset.bottom)
                let maximumY = max(minimumY, contentHeight - bounds.height + adjustedContentInset.bottom)
                let y = min(max(caret.minY - adjustedContentInset.top - offset, minimumY), maximumY)
                guard abs(contentOffset.y - y) > 1 else { break }
                // As in applyPendingScrollRestore: UIKit cuts a position below the height it knows.
                if contentHeight > contentSize.height { contentSize.height = contentHeight }
                setContentOffset(CGPoint(x: contentOffset.x, y: y), animated: false)
                textLayoutManager.textViewportLayoutController.layoutViewport()
            }
            updateViewportAccessibilityMetadata()
            return true
        }
        layoutManager.ensureLayout(for: textContainer)

        let displayedRange = currentRenderResult?.displayedRange(
            forSourceRange: NSRange(location: anchor.sourceCharacterIndex, length: 1)
        ) ?? NSRange(location: anchor.sourceCharacterIndex, length: 1)
        guard displayedRange.location != NSNotFound,
              displayedRange.location < textStorage.length else { return false }

        let glyphRange = layoutManager.glyphRange(
            forCharacterRange: NSRange(location: displayedRange.location, length: 1),
            actualCharacterRange: nil
        )
        guard glyphRange.location < layoutManager.numberOfGlyphs else { return false }
        let glyphRect = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: glyphRange.location, length: 1),
            in: textContainer
        )
        let proposedY = glyphRect.minY + textContainerInset.top - adjustedContentInset.top
            - min(anchor.verticalOffset, freeHeight / 3)
        let minimumY = -adjustedContentInset.top
        let maximumY = max(
            minimumY,
            contentSize.height - bounds.height + adjustedContentInset.bottom
        )
        setContentOffset(
            CGPoint(x: contentOffset.x, y: min(max(proposedY, minimumY), maximumY)),
            animated: false
        )
        updateViewportAccessibilityMetadata()
        return true
    }

    func updateViewportAccessibilityMetadata() {
        #if DEBUG
        guard let anchor = captureViewportAnchor() else { return }
        accessibilityHint = "source=\(anchor.sourceCharacterIndex);offset=\(anchor.verticalOffset);object=\(ObjectIdentifier(self).hashValue)"
        writeAcceptanceViewportReport(anchor)
        #endif
    }

    #if DEBUG
    private func writeAcceptanceViewportReport(_ anchor: ViewportAnchor) {
        guard let readyPath = ProcessInfo.processInfo.environment["MAKTABAH_SMOKE_READY_FILE"],
              !readyPath.isEmpty else { return }
        let report: [String: Any] = [
            "source": anchor.sourceCharacterIndex,
            "offset": Double(anchor.verticalOffset),
            "object": ObjectIdentifier(self).hashValue,
            "capturedAt": Date().timeIntervalSince1970,
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
            try data.write(to: URL(fileURLWithPath: readyPath + ".viewport.json"), options: .atomic)
        } catch {
            assertionFailure("Could not write viewport acceptance report: \(error)")
        }
    }
    #endif

    // MARK: - Actions for UIMenuController (Pre-iOS 16)

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(highlightSelection) || action == #selector(underlineSelection) {
            return selectedRange.length > 0
        }
        return super.canPerformAction(action, withSender: sender)
    }

    @objc func highlightSelection() {
        guard selectedRange.length > 0 else { return }
        let sourceRange = currentRenderResult?.remapSourceRange(selectedRange) ?? selectedRange
        let sourceText = currentRenderResult?.sourceText ?? text ?? ""
        onHighlight?(sourceRange, sourceText)
    }

    @objc func underlineSelection() {
        guard selectedRange.length > 0 else { return }
        let sourceRange = currentRenderResult?.remapSourceRange(selectedRange) ?? selectedRange
        let sourceText = currentRenderResult?.sourceText ?? text ?? ""
        onUnderline?(sourceRange, sourceText)
    }

    var pendingRestoreOffset: CGFloat?
    var isRestoringScroll: Bool = false
    /// A page opened at its start stays there while the opening animation is
    /// still changing its width and bars, until the reader or the app scrolls.
    private var holdsPageStart = false
    private var isPlacingPageStart = false

    /// The verse a page is opened for, until the page has a size.
    private var openingRange: NSRange?

    /// A page opened for a verse is first drawn at that verse. Moved there in a later step, it showed its beginning
    /// first, after a relaunch for up to a second. A page that has a place of its own is left alone.
    func openPage(at range: NSRange) {
        guard pendingRestoreOffset.map({ $0 <= 0 }) ?? holdsPageStart else { return }
        openingRange = range
        placeOpeningRange()
    }

    func forgetOpeningRange() { openingRange = nil }

    private func placeOpeningRange() {
        guard let range = openingRange, freeHeight > 0 else { return }
        openingRange = nil
        guard !isTracking, !isDragging, !isDecelerating else { return }
        let restoring = isRestoringScroll
        isRestoringScroll = true
        scrollReaderRangeToVisible(range)
        isRestoringScroll = restoring
    }

    private func placePageStart() {
        guard holdsPageStart, bounds.height > 0 else { return }
        guard !isTracking, !isDragging, !isDecelerating else { holdsPageStart = false; return }
        let top = -max(adjustedContentInset.top, safeAreaInsets.top)
        guard abs(contentOffset.y - top) > 0.5 else { return }
        isPlacingPageStart = true
        isRestoringScroll = true
        setContentOffset(CGPoint(x: 0, y: top), animated: false)
        isRestoringScroll = false
        isPlacingPageStart = false
    }

    override func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        // Any other deliberate move, such as to a verse, ends the hold.
        if !isPlacingPageStart {
            holdsPageStart = false
            if !keepsPlaceWhileMoving { releasePlace() }
        }
        super.setContentOffset(contentOffset, animated: animated)
    }

    override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        barsChangedAt = CACurrentMediaTime()
        if keptPlace != nil {
            placements = 0
            setNeedsLayout()
        }
        placePageStart()
    }

    @MainActor
    func applyPendingScrollRestore() {
        guard let targetDocY = pendingRestoreOffset, bounds.height > 0 else { return }
        pendingRestoreOffset = nil
        isRestoringScroll = true

        let effectiveTopInset = max(adjustedContentInset.top, safeAreaInsets.top)
        if targetDocY <= 0 {
            let topOffset = CGPoint(x: 0, y: -effectiveTopInset)
            setContentOffset(topOffset, animated: false)
            holdsPageStart = true
            isRestoringScroll = false
            return
        }

        if let tlm = textLayoutManager {
            let viewportHeight = max(bounds.height, 400)
            let targetLayoutY = targetDocY + viewportHeight
            tlm.enumerateTextLayoutFragments(
                from: tlm.documentRange.location,
                options: [.ensuresLayout]
            ) { fragment in
                fragment.layoutFragmentFrame.maxY < targetLayoutY
            }

            let laidOutHeight = tlm.usageBoundsForTextContainer.height + textContainerInset.top + textContainerInset.bottom
            if laidOutHeight > contentSize.height {
                contentSize = CGSize(width: bounds.width, height: laidOutHeight)
            }
        }

        let targetOffsetY = targetDocY - effectiveTopInset
        setContentOffset(CGPoint(x: 0, y: targetOffsetY), animated: false)
        textLayoutManager?.textViewportLayoutController.layoutViewport()

        DispatchQueue.main.async { [weak self] in
            self?.isRestoringScroll = false
        }
    }

    /// Focus original displayed text using TextKit 2's measured geometry.
    /// UITextView's range API can leave a laid-out TextKit 2 target offscreen,
    /// and stops at the first pixel that is visible, which is under a bar.
    @MainActor
    func scrollReaderRangeToVisible(_ range: NSRange) {
        guard range.location >= 0, range.length >= 0,
              range.location <= textStorage.length,
              range.length <= textStorage.length - range.location else { return }
        // A place kept from before a change of width is put back in the next layout, over this move:
        // it is settled first, and what the app was asked to show wins.
        if keptPlace != nil { layoutIfNeeded() }
        let kept = keepsPlaceWhileMoving
        keepsPlaceWhileMoving = true
        bringIntoView(range)
        keepsPlaceWhileMoving = kept
        // Measured as it will be put back, by the caret. Without a measure it goes to the upper third.
        let line = textLayoutManager != nil && freeHeight > 0
            ? firstLineRect(of: NSRange(location: range.location, length: 0)) : nil
        keptPlace = ViewportAnchor(
            sourceCharacterIndex: currentRenderResult?.sourceCharacterIndex(forDisplayedIndex: range.location) ?? range.location,
            verticalOffset: line.map { $0.minY - contentOffset.y - adjustedContentInset.top } ?? .greatestFiniteMagnitude,
            freeHeight: line == nil ? 0 : freeHeight
        )
        placements = 0
        placedLayout = currentLayout
    }

    private func bringIntoView(_ range: NSRange) {
        let insets = adjustedContentInset
        let freeHeight = self.freeHeight
        guard textLayoutManager != nil, freeHeight > 0, let target = firstLineRect(of: range) else {
            scrollRangeToVisible(range)
            return
        }
        // A tapped verse that is already in view must not jump.
        let freeTop = contentOffset.y + insets.top
        if target.minY >= freeTop, target.maxY <= freeTop + freeHeight - 12 { return }
        // Far text has only an estimated position until the page around it is
        // laid out, so the place is measured again after the first move.
        for _ in 0..<2 {
            guard let line = firstLineRect(of: range) else { return }
            let contentHeight = max(contentSize.height, line.maxY + textContainerInset.bottom)
            let lowest = max(-insets.top, contentHeight - bounds.height + insets.bottom)
            let y = min(max(line.minY - insets.top - freeHeight / 3, -insets.top), lowest)
            guard abs(contentOffset.y - y) > 1 else { return }
            setContentOffset(CGPoint(x: contentOffset.x, y: y), animated: false)
            textLayoutManager?.textViewportLayoutController.layoutViewport()
        }
    }

    /// The first line of displayed text, in the scroll view's own coordinates.
    private func firstLineRect(of range: NSRange) -> CGRect? {
        textLayoutManager?.ensureLayout(for: range)
        guard let start = position(from: beginningOfDocument, offset: range.location) else { return nil }
        let measured: CGRect
        if range.length == 0 {
            measured = caretRect(for: start)
        } else if let end = position(from: start, offset: range.length),
                  let selection = textRange(from: start, to: end) {
            measured = firstRect(for: selection)
        } else {
            return nil
        }
        guard !measured.isNull, !measured.isInfinite,
              measured.origin.x.isFinite, measured.origin.y.isFinite,
              measured.width.isFinite, measured.height.isFinite,
              measured.width >= 0, measured.height > 0 else { return nil }
        return convert(measured, from: textInputView)
    }

    @MainActor
    func highlighAndScrollToAnns(_ ann: Annotation, validating isCurrent: (() -> Bool)? = nil) async {
        guard isCurrent?() ?? true else { return }
        let range = displayedRange(for: ann)
        guard range.location >= 0, range.length > 0,
              range.location <= textStorage.length,
              range.length <= textStorage.length - range.location else { return }
        textLayoutManager?.ensureLayout(for: range)
        scrollReaderRangeToVisible(range)
        await popupText(for: [range], validating: isCurrent)
    }

    @MainActor
    func popupText(for ranges: [NSRange], validating isCurrent: (() -> Bool)? = nil) async {
        guard isCurrent?() ?? true else { return }
        textLayoutManager?.ensureLayout(for: ranges)

        try? await Task.sleep(for: .seconds(0.15))
        guard !Task.isCancelled, isCurrent?() ?? true else { return }

        let nsString = textStorage.string as NSString
        guard let firstRange = ranges.first,
              firstRange.location >= 0,
              firstRange.length > 0,
              firstRange.location + firstRange.length <= nsString.length else { return }

        let path = calculateHighlightPath(for: ranges)
        let totalRect = path.bounds
        guard !totalRect.isNull, totalRect.width > 0, totalRect.height > 0 else { return }

        let containerView = UIView(frame: totalRect)
        containerView.alpha = 0
        containerView.transform = CGAffineTransform(scaleX: 1.35, y: 1.4)

        let bgLayer = CAShapeLayer()
        let shiftedPath = UIBezierPath(cgPath: path.cgPath)
        shiftedPath.apply(CGAffineTransform(translationX: -totalRect.minX, y: -totalRect.minY))
        bgLayer.path = shiftedPath.cgPath
        bgLayer.fillColor = UIColor.systemYellow.cgColor
        containerView.layer.addSublayer(bgLayer)

        let textOverlay = createOverlayTextView(for: ranges, totalRect: totalRect)
        containerView.addSubview(textOverlay)
        addSubview(containerView)

        UIView.animate(
            withDuration: 0.25, delay: 0,
            usingSpringWithDamping: 0.45, initialSpringVelocity: 1.2,
            options: [],
            animations: {
                containerView.alpha = 1
                containerView.transform = .identity
            }
        ) { _ in
            UIView.animate(
                withDuration: 0.25, delay: 0,
                options: .curveEaseIn,
                animations: {
                    containerView.alpha = 0
                    containerView.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                }
            ) { _ in
                containerView.removeFromSuperview()
            }
        }
    }

    private func calculateHighlightPath(
        for ranges: [NSRange],
        in targetView: UITextView? = nil
    ) -> UIBezierPath {
        let tv = targetView ?? self
        let path = UIBezierPath()
        for range in ranges {
            guard let startPos = tv.position(from: tv.beginningOfDocument, offset: range.location),
                  let endPos = tv.position(from: startPos, offset: range.length),
                  let textRange = tv.textRange(from: startPos, to: endPos) else { continue }

            let rects = tv.selectionRects(for: textRange)
            for selectionRect in rects {
                let rect = selectionRect.rect
                guard rect.width > 0, rect.height > 0 else { continue }
                path.append(UIBezierPath(rect: rect.insetBy(dx: -2, dy: -2)))
            }
        }
        return path
    }

    private func createOverlayTextView(for ranges: [NSRange], totalRect: CGRect) -> UITextView {
        let fullText = textStorage.string as NSString
        let validRanges = ranges.filter {
            $0.location >= 0 && $0.length > 0 && $0.location + $0.length <= fullText.length
        }
        guard let first = validRanges.first else { return UITextView() }

        // 1. Ambil batas paragraf penuh yang menaungi ranges agar word-wrap & RTL identik
        let combinedRange = validRanges.dropFirst().reduce(first) { NSUnionRange($0, $1) }
        let paragraphRange = fullText.paragraphRange(for: combinedRange)

        // 2. Salin hanya attributed string untuk paragraf tersebut
        let attrText = NSMutableAttributedString(
            attributedString: textStorage.attributedSubstring(from: paragraphRange)
        )
        let fullRangeLocal = NSRange(location: 0, length: attrText.length)

        attrText.addAttribute(.foregroundColor, value: UIColor.clear, range: fullRangeLocal)
        attrText.removeAttribute(.link, range: fullRangeLocal)
        attrText.removeAttribute(.backgroundColor, range: fullRangeLocal)
        attrText.removeAttribute(.underlineStyle, range: fullRangeLocal)
        attrText.removeAttribute(.underlineColor, range: fullRangeLocal)

        let localRanges: [NSRange] = validRanges.map {
            NSRange(location: $0.location - paragraphRange.location, length: $0.length)
        }
        for rng in localRanges {
            guard rng.location >= 0, rng.location + rng.length <= attrText.length else { continue }
            attrText.addAttribute(.foregroundColor, value: UIColor.black, range: rng)
        }

        // 3. Konfigurasi properti UITextView SEBELUM mengisi attributedText
        // agar UIKit tidak menimpa NSParagraphStyle (lineHeight).
        let textOverlay = UITextView(
            frame: CGRect(x: 0, y: 0, width: bounds.width, height: max(bounds.height, totalRect.height * 2))
        )
        textOverlay.backgroundColor = .clear
        textOverlay.isScrollEnabled = false
        textOverlay.isEditable = false
        textOverlay.isSelectable = false
        textOverlay.textAlignment = textAlignment
        textOverlay.semanticContentAttribute = semanticContentAttribute
        textOverlay.textContainerInset = textContainerInset
        textOverlay.textContainer.lineFragmentPadding = textContainer.lineFragmentPadding
        textOverlay.clipsToBounds = false

        textOverlay.attributedText = attrText

        // 4. Pastikan TextKit 2 merampungkan layout untuk paragraf ini
        let fitSize = textOverlay.sizeThatFits(
            CGSize(width: bounds.width, height: .greatestFiniteMagnitude)
        )
        textOverlay.frame.size = CGSize(width: bounds.width, height: max(fitSize.height, totalRect.height))
        textOverlay.textLayoutManager?.ensureLayout(for: localRanges)
        textOverlay.layoutIfNeeded()

        // 5. Anchor langsung menggunakan koordinat selectionRects di dalam textOverlay sendiri
        let overlayRect = calculateHighlightPath(for: localRanges, in: textOverlay).bounds
        if !overlayRect.isNull, overlayRect.width > 0, overlayRect.height > 0 {
            textOverlay.frame.origin = CGPoint(x: -overlayRect.minX, y: -overlayRect.minY)
        } else {
            textOverlay.frame.origin = CGPoint(x: -totalRect.minX, y: -totalRect.minY)
        }

        return textOverlay
    }

    func displayedRange(for annotation: Annotation) -> NSRange {
        displayedRange(forStoredRange: annotation.rangeDiacritics)
    }

    private func displayedRange(forStoredRange range: NSRange) -> NSRange {
        currentRenderResult?.displayedRange(forSourceRange: range) ?? range
    }
}

#if !MAKTABAH_EXTENSION
final class IbarotContainerView: UIView {
    weak var scrollView: UIScrollView?
    private weak var registeredHost: UIViewController?

    /// Adds only what UIKit's own safe area is missing.
    var barInsets = EdgeInsets() {
        didSet { if barInsets != oldValue { applyBarInsets() } }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        applyBarInsets()
    }

    /// The pull indicators stand clear of the same bars as the text.
    fileprivate var topIndicatorOffset: NSLayoutConstraint?
    fileprivate var bottomIndicatorOffset: NSLayoutConstraint?

    private func applyBarInsets() {
        topIndicatorOffset?.constant = max(barInsets.top, safeAreaInsets.top) + 8
        bottomIndicatorOffset?.constant = -max(barInsets.bottom, safeAreaInsets.bottom) - 8
        guard let scrollView else { return }
        let top = max(0, barInsets.top - safeAreaInsets.top)
        let bottom = max(0, barInsets.bottom - safeAreaInsets.bottom)
        guard abs(scrollView.contentInset.top - top) > 0.5 || abs(scrollView.contentInset.bottom - bottom) > 0.5 else { return }
        scrollView.contentInset.top = top
        scrollView.contentInset.bottom = bottom
        scrollView.verticalScrollIndicatorInsets.top = top
        scrollView.verticalScrollIndicatorInsets.bottom = bottom
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        syncContentScrollViewRegistration(active: window != nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if window != nil {
            syncContentScrollViewRegistration(active: true)
        }
    }

    private func syncContentScrollViewRegistration(active: Bool) {
        if active {
            guard let scrollView, let host = findHostingViewController() else { return }
            if registeredHost !== host ||
                host.contentScrollView(for: .top) !== scrollView ||
                host.contentScrollView(for: .bottom) !== scrollView
            {
                host.setContentScrollView(scrollView, for: [.top, .bottom])
                registeredHost = host
            }
        } else if let host = registeredHost {
            if host.contentScrollView(for: .top) === scrollView {
                host.setContentScrollView(nil, for: .top)
            }
            if host.contentScrollView(for: .bottom) === scrollView {
                host.setContentScrollView(nil, for: .bottom)
            }
            registeredHost = nil
        }
    }

    private func findHostingViewController() -> UIViewController? {
        var responder: UIResponder? = self
        while let next = responder?.next {
            if let vc = next as? UIViewController {
                return vc
            }
            responder = next
        }
        return nil
    }
}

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

// Downstream one-shot focus state for the original native reader. Render-only
// updates must not replay a completed navigation or revive an older callback.
private struct ReaderFocusScrollIdentity: Equatable {
    let reader: ObjectIdentifier
    let bookID: Int?
    let contentID: Int
    let contentRequestID: UUID?
    let sourceRange: NSRange
}

private struct ReaderFocusScrollState {
    struct Ticket: Equatable {
        let id = UUID()
        let identity: ReaderFocusScrollIdentity
    }

    private var current: Ticket?
    private var consumed = false

    mutating func observe(_ identity: ReaderFocusScrollIdentity?) {
        guard current?.identity != identity else { return }
        current = identity.map { Ticket(identity: $0) }
        consumed = false
    }

    var pending: Ticket? { consumed ? nil : current }

    mutating func consume(_ ticket: Ticket) -> Bool {
        guard current == ticket, !consumed else { return false }
        consumed = true
        return true
    }

    mutating func suppressCurrent() {
        consumed = true
    }
}

/// The same indicator for readers that scroll in SwiftUI.
struct PullNavigationIndicator: UIViewRepresentable {
    let direction: PullDirection
    let progress: CGFloat

    func makeUIView(context: Context) -> PullNavigationIndicatorView {
        let view = PullNavigationIndicatorView(direction: direction)
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PullNavigationIndicatorView, context: Context) {
        if progress > 0 { view.updateProgress(progress) } else { view.reset() }
    }
}

/// SwiftUI Wrapper for iOSCustomIbarotTextView
struct iOSIbarotTextView: UIViewRepresentable {
    @Environment(\.maayanotNativeRoutingSession) private var nativeRoutingSession
    @Environment(iOSNavigationManager.self) private var navigationManager: iOSNavigationManager?
    #if !MAKTABAH_EXTENSION
    @Environment(\.otzariaHanlinChatOwner) private var hanlinOwner
    #endif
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

    /// Bars covering the page, as SwiftUI lays them out.
    var barInsets = EdgeInsets()

    var state = TextViewState.shared

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UIView {
        let container = IbarotContainerView()
        container.clipsToBounds = true
        container.backgroundColor = UIColor(state.backgroundColor.color)

        let textView = iOSCustomIbarotTextView()
        textView.accessibilityIdentifier = "reader-text"
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.delegate = context.coordinator
        textView.invalidateAnnotationMenu = { [weak coordinator = context.coordinator] in
            coordinator?.retirePendingShareSource()
            coordinator?.retireAnnotationMenu()
        }
        textView.alwaysBounceVertical = true
        // Draws the enhanced underline, as in the original.
        textView.textLayoutManager?.delegate = textView
        container.scrollView = textView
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
            topIndicator.heightAnchor.constraint(equalToConstant: 44),

            bottomIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            bottomIndicator.heightAnchor.constraint(equalToConstant: 44),
        ])

        // Not the safe area guide: a full-screen reader has none, and the
        // indicators would hide behind the toolbars.
        let topOffset = topIndicator.topAnchor.constraint(equalTo: container.topAnchor, constant: 8)
        let bottomOffset = bottomIndicator.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
        NSLayoutConstraint.activate([topOffset, bottomOffset])
        container.topIndicatorOffset = topOffset
        container.bottomIndicatorOffset = bottomOffset

        context.coordinator.topIndicator = topIndicator
        context.coordinator.bottomIndicator = bottomIndicator

        return container
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.retirePendingShareSource()
        coordinator.retireAnnotationMenu()
        (uiView.subviews.first as? iOSCustomIbarotTextView)?.invalidateAnnotationMenu = nil
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let textView = (uiView as? IbarotContainerView)?.scrollView as? iOSCustomIbarotTextView
                ?? uiView.subviews.first as? iOSCustomIbarotTextView
        else { return }

        let targetBg = UIColor(state.backgroundColor.color)
        if uiView.backgroundColor != targetBg {
            uiView.backgroundColor = targetBg
        }

        context.coordinator.parent = self
        (uiView as? IbarotContainerView)?.barInsets = barInsets
        updateTextAlignmentAndSemantics(for: textView)
        if context.coordinator.restoredContentId != viewModel.currentContentId
            || context.coordinator.restoredBookId != viewModel.currentBook?.id {
            textView.releasePlace() // a place in the page before this one
            textView.forgetOpeningRange()
        }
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
            lineHeight: state.lineHeight,
            correctionMarks: correctionMarks
        )

        if let lastKey = context.coordinator.lastRenderKey, lastKey == currentKey,
           SourceTextIdentity.sameBytes(lastKey.text, currentKey.text),
           let cached = context.coordinator.lastRenderedContent
        {
            return cached
        }

        context.coordinator.animationTask?.cancel()
        context.coordinator.renderGeneration += 1
        let newlyRendered = renderAttributedContent(
            textView: textView,
            context: context,
            isSearchEventForThisContent: isSearchEventForThisContent
        )
        context.coordinator.lastRenderKey = currentKey
        context.coordinator.lastRenderedContent = newlyRendered

        textView.replaceReaderText(newlyRendered.attributedString)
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
        let correctionMarks: [CorrectionMark]
    }

    struct RenderedAttributedContent {
        let attributedString: NSMutableAttributedString
        let searchRanges: [NSRange]
    }

    /// Words that wait for review. The marks are of this text only while the page and its lines are the same.
    private var correctionMarks: [CorrectionMark] {
        #if MAKTABAH_EXTENSION
        return []
        #else
        guard let model = viewModel.backendRenderModel, SourceTextIdentity.sameBytes(model.text, text) else { return [] }
        return TextCorrections.shared.marks(in: model)
        #endif
    }

    /// Bold where the source has it, such as the words a commentary quotes.
    private func applySourceEmphasis(to attributed: NSMutableAttributedString, renderResult: ArabicRenderResult) {
        guard let model = viewModel.backendRenderModel, model.mode != .translation,
              SourceTextIdentity.sameBytes(model.text, text) else { return }
        for rendered in model.renderedSegments {
            // "Rashi on Berakhot": a work about another work.
            let isCommentary = rendered.locator.workKey.contains(" on ")
            let raw = rendered.segment.sourceText
            for bold in isCommentary ? raw.readerCommentaryEmphasis : raw.readerBoldRanges {
                let range = renderResult.displayedRange(forSourceRange:
                    NSRange(location: rendered.visualRange.location + bold.location, length: bold.length))
                guard range.location != NSNotFound, range.location >= 0, range.length > 0,
                      NSMaxRange(range) <= attributed.length,
                      let font = attributed.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont else { continue }
                attributed.addAttribute(.font, value: HebrewFont.font(named: state.fontName, size: font.pointSize, weight: 700), range: range)
            }
        }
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
        applySourceEmphasis(to: attributedString, renderResult: renderResult)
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
        CorrectionMark.apply(correctionMarks, to: attributedString, renderResult)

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
                highlightTerms: highlightTerms,
                colorsFollow: viewModel.searchText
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
        let coordinator = context.coordinator
        let contentRequestID = viewModel.contentLoadCoordinator.currentRequestToken()?.id
        coordinator.segmentFocusScroll.observe(selectedSegmentRange.map {
            ReaderFocusScrollIdentity(
                reader: ObjectIdentifier(viewModel),
                bookID: viewModel.currentBook?.id,
                contentID: viewModel.currentContentId,
                contentRequestID: contentRequestID,
                sourceRange: $0
            )
        })
        guard textView.window != nil else { return }

        let renderGeneration = coordinator.renderGeneration
        let contentID = viewModel.currentContentId
        let bookID = viewModel.currentBook?.id
        let isCurrentRender = { [weak coordinator, weak viewModel, weak textView] in
            guard let coordinator, let viewModel, let textView else { return false }
            return coordinator.parent.viewModel === viewModel
                && coordinator.renderGeneration == renderGeneration
                && viewModel.currentContentId == contentID
                && viewModel.currentBook?.id == bookID
                && viewModel.contentLoadCoordinator.currentRequestToken()?.id == contentRequestID
                && textView.currentRenderResult?.sourceText.utf8.elementsEqual(viewModel.contentText.utf8) == true
                && textView.window != nil
                && !textView.isDragging && !textView.isTracking && !textView.isDecelerating
        }

        if let target = targetAnnotation {
            coordinator.segmentFocusScroll.suppressCurrent()
            let hasNewAnnotationEvent = annotationEvent.map {
                coordinator.lastHandledAnnotationEventId != $0.id
            } ?? false
            guard target.contentId == contentID,
                  coordinator.lastHandledTargetAnnotation != target
                    || hasNewAnnotationEvent else { return }
            coordinator.animationTask?.cancel()
            coordinator.animationTask = Task { @MainActor [weak textView, weak coordinator] in
                guard !Task.isCancelled, isCurrentRender(), let coordinator,
                      coordinator.parent.viewModel.targetAnnotation == target,
                      coordinator.parent.viewModel.annotationEvent?.id == annotationEvent?.id else { return }
                coordinator.lastHandledTargetAnnotation = target
                coordinator.lastHandledAnnotationEventId = annotationEvent?.id
                await textView?.highlighAndScrollToAnns(target, validating: isCurrentRender)
            }
            return
        }
        coordinator.lastHandledTargetAnnotation = nil

        if let event = annotationEvent,
           event.annotation.contentId == contentID,
           coordinator.lastHandledAnnotationEventId != event.id
        {
            coordinator.segmentFocusScroll.suppressCurrent()
            coordinator.animationTask?.cancel()
            coordinator.animationTask = Task { @MainActor [weak textView, weak coordinator] in
                guard !Task.isCancelled, isCurrentRender(), let coordinator,
                      coordinator.parent.viewModel.annotationEvent?.id == event.id else { return }
                coordinator.lastHandledAnnotationEventId = event.id
                await textView?.highlighAndScrollToAnns(event.annotation, validating: isCurrentRender)
            }
        }

        if let event = searchEvent,
           event.contentId == contentID,
           !searchRanges.isEmpty || event.isTOC,
           coordinator.lastHandledSearchEventId != event.id
        {
            coordinator.segmentFocusScroll.suppressCurrent()
            coordinator.animationTask?.cancel()
            coordinator.animationTask = Task { @MainActor [weak textView, weak coordinator] in
                guard !Task.isCancelled, isCurrentRender(), let coordinator,
                      coordinator.parent.viewModel.searchEvent?.id == event.id else { return }
                coordinator.lastHandledSearchEventId = event.id
                if let firstRange = textView.flatMap({ self.foundWords(in: $0, searchRanges: searchRanges) }) ?? searchRanges.first {
                    textView?.textLayoutManager?.ensureLayout(for: firstRange)
                    textView?.scrollReaderRangeToVisible(firstRange)
                    await textView?.popupText(for: searchRanges, validating: isCurrentRender)
                } else if event.isTOC, let tv = textView {
                    let effectiveTopInset = max(tv.adjustedContentInset.top, tv.safeAreaInsets.top)
                    tv.setContentOffset(CGPoint(x: 0, y: -effectiveTopInset), animated: true)
                }
            }
        } else if let ticket = coordinator.segmentFocusScroll.pending,
                  let renderResult = textView.currentRenderResult {
            let displayedSelected = renderResult.displayedRange(forSourceRange: ticket.identity.sourceRange)
            if displayedSelected.location != NSNotFound, displayedSelected.length > 0 {
                textView.openPage(at: foundWords(in: textView, searchRanges: searchRanges, within: displayedSelected, consuming: false)
                    ?? displayedSelected)
                DispatchQueue.main.async { [weak textView, weak coordinator, weak viewModel] in
                    guard isCurrentRender(), let textView, let coordinator, let viewModel,
                          viewModel.selectedSegmentRange == ticket.identity.sourceRange,
                          displayedSelected.location >= 0,
                          displayedSelected.location <= textView.textStorage.length,
                          displayedSelected.length <= textView.textStorage.length - displayedSelected.location,
                          coordinator.segmentFocusScroll.consume(ticket) else { return }
                    textView.textLayoutManager?.ensureLayout(for: displayedSelected)
                    textView.scrollReaderRangeToVisible(displayedSelected)
                    // A long paragraph can hold the found words far below its start. In the same pass, so that its start is
                    // not shown first; found words already in view move nothing.
                    if let found = foundWords(in: textView, searchRanges: searchRanges, within: displayedSelected) {
                        textView.scrollReaderRangeToVisible(found)
                    }
                }
            }
        }
    }

    /// The found words that the opened search card shows. Once for each opened result: later moves in the book, and a
    /// restored one, keep their own place.
    private func foundWords(in textView: iOSCustomIbarotTextView, searchRanges: [NSRange], within part: NSRange? = nil,
                            consuming: Bool = true) -> NSRange? {
        guard let passage = viewModel.searchPassage else { return nil }
        if consuming { viewModel.searchPassage = nil }
        let part = part ?? NSRange(location: 0, length: textView.textStorage.length)
        let marks = searchRanges.filter { $0.location >= part.location && NSMaxRange($0) <= NSMaxRange(part) }
            .map { NSRange(location: $0.location - part.location, length: $0.length) }
        guard !marks.isEmpty else { return nil }
        return SearchFoundSpot.find(in: (textView.textStorage.string as NSString).substring(with: part), marks: marks, passage: passage,
                                    searched: FtsQueryParser.extractKeywords(query: viewModel.searchText, mode: .contains))
            .map { NSRange(location: $0.location + part.location, length: $0.length) }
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
        var restoredBookId: Int?
        var restoredContentId: Int?
        var lastKnownScrollPosition: CGPoint?
        var lastHandledSearchEventId: UUID?
        var lastHandledAnnotationEventId: UUID?
        var lastHandledTargetAnnotation: Annotation?
        fileprivate var segmentFocusScroll = ReaderFocusScrollState()
        var lastRenderKey: RenderCacheKey?
        var lastRenderedContent: RenderedAttributedContent?
        var lastBackgroundColorIndex: Int?
        var animationTask: Task<Void, Never>?
        var renderGeneration: Int = 0 {
            willSet {
                if newValue != renderGeneration { retirePendingShareSource() }
                if newValue != renderGeneration { retireAnnotationMenu() }
            }
        }
        private var annotationMenuSource: ReaderAnnotationMenuSource?
        private var annotationMenuSelection: NSRange?
        private var miniAppsMenuLifetime: AnnotationLocalEditorLifetime?
        private var miniAppsMenuRetirements: [AnyCancellable] = []
        private var shareMenuSource: OtzariaReaderStudyViewWitness?
        private var pendingShareSource: OtzariaReaderStudyViewWitness?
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
            retirePendingShareSource()
            if let selection = annotationMenuSelection, selection != textView.selectedRange {
                retireAnnotationMenu()
            }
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
            segmentFocusScroll.suppressCurrent()
            animationTask?.cancel()
            if let event = parent.searchEvent, event.contentId == parent.viewModel.currentContentId {
                lastHandledSearchEventId = event.id
            }
            if let event = parent.annotationEvent, event.annotation.contentId == parent.viewModel.currentContentId {
                lastHandledAnnotationEventId = event.id
            }
            if let target = parent.targetAnnotation, target.contentId == parent.viewModel.currentContentId {
                lastHandledTargetAnnotation = target
            }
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
            case _ where !scrollView.isTracking:
                break // released: let the fade finish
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
            let pos = CGPoint(x: 0, y: docY)
            lastKnownScrollPosition = pos
            parent.viewModel.recordLiveScrollPosition(pos)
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
            let originalParent = parent
            // 1. Check if the item is a link
            if case let .link(url) = textItem.content {
                #if !MAKTABAH_EXTENSION
                if url.scheme == CorrectionMark.scheme, let id = url.host {
                    let range = textItem.range
                    return UIAction { [weak textView] _ in
                        if let textView { CorrectionPresenter.showStatus(of: id, range: range, in: textView) }
                    }
                }
                #endif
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
                title: MaayanotName.addOns.text,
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
                #if canImport(iTorahCommunicationKit) && !MAKTABAH_EXTENSION
                if let meeting = originalParent.navigationManager?.readerMeeting, meeting.connected {
                    let hebrew = Locale.current.language.languageCode?.identifier == "he"
                    let publish = UIAction(title:hebrew ? "הצגת הבחירה בחברותא" : "Present selection in meeting",
                                           image:UIImage(systemName:"person.2")) { [weak meeting] _ in
                        Task { @MainActor in await meeting?.presentSelection(shareSource) }
                    }
                    actions.insert(publish,at:2)
                }
                #endif
            }

            let customMenu = UIMenu(
                title: String(localized: .annotation),
                image: UIImage(systemName: "highlighter"),
                children: menuChildren
            )
            if !menuChildren.isEmpty { actions.insert(customMenu, at: 1) }
            #if !MAKTABAH_EXTENSION
            var passage = passageActions(in: textView, sourceText: sourceText, sourceRange: sourceRange,
                original: originalParent, lifetime: miniAppsLifetime)
            if let model = originalParent.viewModel.backendRenderModel, SourceTextIdentity.sameBytes(model.text, sourceText),
               let target = TextCorrections.shared.target(in: model, range: sourceRange, version: {
                   originalParent.viewModel.displayedTextVersion(for: $0)?.title
               }) {
                passage.append(CorrectionPresenter.action(for: target, range: range, in: textView,
                                                          identifier: "reader-suggest-correction") { [weak self] in
                    guard let self else { return false }
                    return self.miniAppsMenuLifetime === miniAppsLifetime && miniAppsLifetime.isCurrent
                        && self.parent.viewModel === originalParent.viewModel
                })
            }
            // Straight after the system's own Copy, as the reader looks for them there.
            actions.insert(contentsOf: passage, at: min(1, actions.count))
            #endif
            return UIMenu(children: actions)
        }


        #if !MAKTABAH_EXTENSION
        /// Copy with source, search and ask, for the words selected on the book page.
        private func passageActions(in textView: UITextView, sourceText: String, sourceRange: NSRange, original: iOSIbarotTextView,
                                    lifetime: AnnotationLocalEditorLifetime) -> [UIMenuElement] {
            guard let selected = substring(sourceText, in: sourceRange)?
                .trimmingCharacters(in: .whitespacesAndNewlines), !selected.isEmpty else { return [] }
            let reader = original.viewModel
            let words = StudyWorkspaceText(locale: .current)
            let referenced = reader.getCopyReference(for: ReaderPassageText.withoutDirectionMarks(selected), at: sourceRange)
            // A menu left open over a book that was since replaced does nothing.
            func action(_ title: String, _ icon: MaayanotIcon, _ identifier: String,
                        attributes: UIMenuElement.Attributes = [], _ perform: @escaping () -> Void) -> UIAction {
                UIAction(title: title, image: UIImage(icon: icon), identifier: .init(identifier),
                         attributes: attributes) { [weak self] _ in
                    guard let self, self.miniAppsMenuLifetime === lifetime, lifetime.isCurrent,
                          self.parent.viewModel === reader else { return }
                    perform()
                }
            }
            var result: [UIMenuElement] = [
                action(words("Copy with Source", "העתקה עם המקור"), .copyWithSource, "reader-copy-source") {
                    UIPasteboard.general.string = referenced
                },
            ]
            if let manager = original.navigationManager, let query = ReaderPassageText.searchQuery(from: selected) {
                result.append(action(words(.searchEverywhere), .search, "reader-search-selection") {
                    manager.searchEverywhere(query)
                })
            }
            let source = reader.getCopyCitation(at: sourceRange)
            let locator = MaayanotShortcutNote.locator(of: sourceRange, in: reader)
            result.append(action(MaayanotShortcutNote.title(words), .noteElsewhere, "reader-shortcut-note",
                                 attributes: MaayanotShortcutNote.accepts(selected) ? [] : .disabled) { [weak textView] in
                MaayanotShortcutNote.write(selected, source: source, locator: locator,
                                           in: textView?.window?.windowScene)
            })
            // Our rows; they are made in MaayanotShortcutNote and absent until the shortcut knows them.
            if let more = MaayanotShortcutNote.menu(words, text: selected, perform: { [weak self, weak textView] action in
                guard let self, self.miniAppsMenuLifetime === lifetime, lifetime.isCurrent,
                      self.parent.viewModel === reader else { return }
                MaayanotShortcutNote.write(selected, as: action, source: source, locator: locator,
                                           in: textView?.window?.windowScene)
            }) { result.append(more) }
            if let owner = original.hanlinOwner {
                let draft = ReaderPassageText.composerText(selected, source: ReaderPassageText.sourceName(citation: reader.getCopyCitation(at: sourceRange)))
                result.append(action(MaayanotHanlinNames.ask(words), .assistant, "reader-ask-assistant",
                                     attributes: draft.utf8.count <= 32_768 ? [] : .disabled) {
                    owner.openQuotation(draft)
                })
            }
            return result
        }
        #endif

        fileprivate func retirePendingShareSource() {
            pendingShareSource?.retire()
            pendingShareSource = nil
        }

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
                    let geometry = MaayanotNativeSavedResultsGeometry.evidence(textView)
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

        /// Local Share binds the actual original window and selected Reader.
        /// It does not borrow History/native-routing admission: that separate
        /// API requires an authoritative workspace unavailable in legacy layout.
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
            let owner = MaayanotNativeComponentSourceObservation(publications: [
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
                        let geometry = MaayanotNativeSavedResultsGeometry.evidence(textView)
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

        private static func sameShareLocator(_ lhs: String?, _ rhs: String?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): return true
            case let (lhs?, rhs?): return SourceTextIdentity.sameBytes(lhs, rhs)
            default: return false
            }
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
            selectedRange: NSRange,
            presenter: UIViewController,
            source: OtzariaReaderStudyViewWitness
        ) {
            do {
                let activityVC = try source.read {
                    let activityVC = UIActivityViewController(activityItems: [content], applicationActivities: nil)
                    if let popover = activityVC.popoverPresentationController {
                        popover.sourceView = textView
                        popover.sourceRect = selectionRect(in: textView, range: selectedRange)
                        popover.permittedArrowDirections = [.up, .down]
                    }
                    return activityVC
                }
                try source.perform {
                    presenter.present(activityVC, animated: true)
                }
            } catch {
                // A retained menu cannot renew itself from the replacement
                // Reader or scene. The next original interaction may capture one.
                return
            }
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
#endif
