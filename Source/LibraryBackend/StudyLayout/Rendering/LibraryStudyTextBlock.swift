#if os(iOS)
import SwiftUI
import UIKit

/// Words that this learner corrected and that wait for review. The text itself stays as it is in the book.
struct CorrectionMark: Equatable {
    static let scheme = "correction"

    let id: String
    let range: NSRange

    /// Dots under the words, and a tap that tells what became of them. A note on the same words keeps its own tap.
    static func apply(_ marks: [CorrectionMark], to text: NSMutableAttributedString, _ rendered: ArabicRenderResult) {
        for mark in marks {
            let range = rendered.displayedRange(forSourceRange: mark.range)
            guard range.location != NSNotFound, range.location >= 0, range.length > 0, NSMaxRange(range) <= text.length else { continue }
            text.addAttributes([.underlineStyle: NSUnderlineStyle([.thick, .patternDot]).rawValue,
                                .underlineColor: UIColor.header], range: range)
            guard let url = URL(string: "\(scheme)://\(mark.id)") else { continue }
            var free: [NSRange] = []
            text.enumerateAttribute(.link, in: range) { link, part, _ in
                if link == nil { free.append(part) }
            }
            for part in free { text.addAttribute(.link, value: url, range: part) }
        }
    }
}

/// A measured paragraph in a study layout. Text processing, Unicode mappings,
/// native selection and annotation drawing belong to the original reader.
/// The caller owns the document and translates block-local ranges when needed.
@MainActor
struct LibraryStudyTextBlock: UIViewRepresentable {
    let text: String
    let locator: TextLocator
    var fontSize: CGFloat? = nil
    /// Set for commentaries only: they read lighter than the studied text.
    var commentaryFontName: String? = nil
    var emphasis: [NSRange] = []
    var alignment: NSTextAlignment? = nil
    /// Longer text ends in "…" until the caller lifts the limit.
    var lineLimit = 0
    var annotations: [Annotation] = []
    var selectedSourceRange: NSRange? = nil
    var highlightTerms: [String] = []
    /// What was typed: each of its words has one colour.
    var highlightQuery = ""
    var direction: LibraryTextDirection = .natural
    var accessibilityIdentifier: String? = nil
    var onSelection: ((TextLocator, NSRange, String) -> Void)? = nil
    var onAddAnnotation: ((TextLocator, NSRange, AnnotationMode, String, UIColor) -> Void)? = nil
    var onTapAnnotation: ((TextLocator, Int64) -> Void)? = nil
    var onDeleteAnnotation: ((TextLocator, Int64) -> Void)? = nil
    /// Adds the real application's contextual tools without a reader model per
    /// paragraph. Actions receive the exact document identity and source range.
    var selectionActions: ((TextLocator, NSRange, String, UITextView) -> [UIMenuElement])? = nil
    var onTapCharacter: ((TextLocator, Int) -> Void)? = nil
    /// A verse number written inside the text itself, and the menu it opens.
    var numberRange: NSRange? = nil
    var numberMenu: (() -> UIMenu)? = nil
    var correctionMarks: [CorrectionMark] = []
    var onTapCorrection: ((String, NSRange, UITextView) -> Void)? = nil

    @Environment(\.sizeCategory) private var sizeCategory
    private var state = TextViewState.shared

    init(
        text: String,
        locator: TextLocator,
        fontSize: CGFloat? = nil,
        commentaryFontName: String? = nil,
        emphasis: [NSRange] = [],
        alignment: NSTextAlignment? = nil,
        lineLimit: Int = 0,
        annotations: [Annotation] = [],
        selectedSourceRange: NSRange? = nil,
        highlightTerms: [String] = [],
        highlightQuery: String = "",
        direction: LibraryTextDirection = .natural,
        accessibilityIdentifier: String? = nil,
        onSelection: ((TextLocator, NSRange, String) -> Void)? = nil,
        onAddAnnotation: ((TextLocator, NSRange, AnnotationMode, String, UIColor) -> Void)? = nil,
        onTapAnnotation: ((TextLocator, Int64) -> Void)? = nil,
        onDeleteAnnotation: ((TextLocator, Int64) -> Void)? = nil,
        onTapCharacter: ((TextLocator, Int) -> Void)? = nil,
        selectionActions: ((TextLocator, NSRange, String, UITextView) -> [UIMenuElement])? = nil,
        numberRange: NSRange? = nil,
        numberMenu: (() -> UIMenu)? = nil,
        correctionMarks: [CorrectionMark] = [],
        onTapCorrection: ((String, NSRange, UITextView) -> Void)? = nil
    ) {
        self.text = text
        self.locator = locator
        self.fontSize = fontSize
        self.commentaryFontName = commentaryFontName
        self.emphasis = emphasis
        self.alignment = alignment
        self.lineLimit = lineLimit
        self.annotations = annotations
        self.selectedSourceRange = selectedSourceRange
        self.highlightTerms = highlightTerms
        self.highlightQuery = highlightQuery
        self.direction = direction
        self.accessibilityIdentifier = accessibilityIdentifier
        self.onSelection = onSelection
        self.onAddAnnotation = onAddAnnotation
        self.onTapAnnotation = onTapAnnotation
        self.onDeleteAnnotation = onDeleteAnnotation
        self.onTapCharacter = onTapCharacter
        self.selectionActions = selectionActions
        self.numberRange = numberRange
        self.numberMenu = numberMenu
        self.correctionMarks = correctionMarks
        self.onTapCorrection = onTapCorrection
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> iOSCustomIbarotTextView {
        let view = LibraryStudyBlockUIKitTextView()
        view.isScrollEnabled = false
        view.alwaysBounceVertical = false
        view.contentInsetAdjustmentBehavior = .never
        view.textContainerInset = UIEdgeInsets(top: 5, left: 0, bottom: 5, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.widthTracksTextView = true
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.backgroundColor = .clear
        view.linkTextAttributes = [:]

        let coordinator = context.coordinator
        view.onHighlight = { [weak coordinator] range, source in
            coordinator?.addAnnotation(range: range, source: source, mode: .highlight,
                color: UserDefaults.standard.recentHighlightColors.first ?? .yellow)
        }
        view.onUnderline = { [weak coordinator] range, source in
            coordinator?.addAnnotation(range: range, source: source, mode: .underline,
                color: UserDefaults.standard.recentUnderlineColors.first ?? .label)
        }

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.didTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = coordinator
        view.addGestureRecognizer(tap)
        for recognizer in view.gestureRecognizers ?? [] where recognizer is UILongPressGestureRecognizer {
            tap.require(toFail: recognizer)
        }
        return view
    }

    func updateUIView(_ view: iOSCustomIbarotTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        view.accessibilityIdentifier = accessibilityIdentifier ?? "reader-study-text-\(locator.persistenceKey)"

        let key = RenderKey(
            locator: locator, text: text, fontName: state.fontName, commentaryFontName: commentaryFontName, emphasis: emphasis, alignment: alignment, lineLimit: lineLimit,
            sourceFontSize: state.fontSize, requestedFontSize: fontSize,
            lineHeight: state.lineHeight, showHarakat: state.showHarakat,
            clickableAnnotations: state.clickableAnnotation,
            enhancedUnderline: state.enhancedUnderline,
            annotations: annotations, selectedRange: selectedSourceRange,
            highlightTerms: highlightTerms, highlightQuery: highlightQuery, direction: direction,
            numberRange: numberRange, correctionMarks: correctionMarks,
            sizeCategory: String(describing: sizeCategory)
        )
        // Canonically equal text may have different UTF-16 offsets. Keep
        // cached layout and captured selection bound to the exact source.
        let sameSource = coordinator.lastKey.map { LibraryStudyTextRanges.sameBytes($0.text, text) } == true
        guard coordinator.lastKey != key || !sameSource else { return }

        let sameDocument = coordinator.lastKey?.locator == locator && sameSource
        let previousSelection = sameDocument ? coordinator.mappedSelection(in: view)?.sourceRange : nil
        coordinator.isApplyingContent = true
        defer { coordinator.isApplyingContent = false }

        // A block deliberately has no synthetic book/content ID: its prepared
        // text must never pollute the original whole-page cache under that ID.
        let renderer = ArabicTextRenderer()
        let result = renderer.render(text: text, highlightColor: UIColor.header,
            showHarakat: state.showHarakat, isMultiLanguage: true)
        let attributed = NSMutableAttributedString(attributedString: result.attributedString)
        view.textContainer.maximumNumberOfLines = lineLimit
        view.textContainer.lineBreakMode = lineLimit > 0 ? .byTruncatingTail : .byWordWrapping
        applyTypography(to: attributed, traits: view.traitCollection)
        for source in emphasis {
            let range = result.displayedRange(forSourceRange: source)
            guard Self.valid(range, length: attributed.length),
                  let size = (attributed.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont)?.pointSize else { continue }
            attributed.addAttributes([
                .font: HebrewFont.font(named: commentaryFontName ?? state.fontName, size: size, weight: 700),
                .foregroundColor: UIColor.label,
            ], range: range)
        }
        let boundedAnnotations = annotations.filter {
            Self.valid($0.rangeDiacritics, length: (text as NSString).length)
        }
        renderer.applyAnnotations(boundedAnnotations, to: attributed, showHarakat: state.showHarakat,
            replacementEvents: result.replacementEvents, harakatEvents: result.harakatEvents,
            cleaningEvents: result.cleaningEvents)

        if state.clickableAnnotation {
            attributed.enumerateAttribute(NSAttributedString.Key("annotationID"),
                in: NSRange(location: 0, length: attributed.length)) { value, range, _ in
                if let id = value as? Int64, let url = URL(string: "annotation://\(id)") {
                    attributed.addAttribute(.link, value: url, range: range)
                }
            }
        }
        CorrectionMark.apply(correctionMarks, to: attributed, result)
        if !highlightTerms.isEmpty {
            _ = attributed.highlightSearchText(searchText: "", mode: nil,
                baseColor: .highlightText, nearDistance: 10, highlightTerms: highlightTerms, colorsFollow: highlightQuery)
        }
        if let selectedSourceRange, Self.valid(selectedSourceRange, length: (text as NSString).length) {
            let displayed = result.displayedRange(forSourceRange: selectedSourceRange)
            if Self.valid(displayed, length: attributed.length) {
                ReaderSelectionBackground.apply(to: attributed, range: displayed,
                    attribute: .backgroundColor, color: UIColor.systemBlue.withAlphaComponent(0.14))
            }
        }

        if let numberRange, Self.valid(numberRange, length: (text as NSString).length) {
            let displayed = result.displayedRange(forSourceRange: numberRange)
            // A mark on the number stays reachable: its link comes first.
            if Self.valid(displayed, length: attributed.length),
               attributed.attribute(.link, at: displayed.location, effectiveRange: nil) == nil {
                attributed.addAttribute(.textItemTag, value: Self.numberTag, range: displayed)
            }
        }

        let styledResult = ArabicRenderResult(sourceText: result.sourceText,
            attributedString: attributed, replacementEvents: result.replacementEvents,
            footnoteRanges: result.footnoteRanges, harakatEvents: result.harakatEvents,
            cleaningEvents: result.cleaningEvents)
        coordinator.renderResult = styledResult
        coordinator.lastKey = key
        view.currentRenderResult = styledResult
        // Set paragraph semantics before attributedText so UIKit cannot replace
        // the original renderer's line-height attributes afterwards.
        switch direction {
        case .leftToRight:
            view.semanticContentAttribute = .forceLeftToRight
        case .rightToLeft:
            view.semanticContentAttribute = .forceRightToLeft
        case .natural:
            view.semanticContentAttribute = .unspecified
        }
        view.attributedText = attributed
        if let previousSelection {
            let displayed = styledResult.displayedRange(forSourceRange: previousSelection)
            if Self.valid(displayed, length: attributed.length) { view.selectedRange = displayed }
        } else if !sameDocument {
            view.selectedRange = NSRange(location: 0, length: 0)
        }
        view.invalidateIntrinsicContentSize()
        view.setNeedsLayout()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: iOSCustomIbarotTextView,
                     context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        guard size.height.isFinite else { return nil }
        return CGSize(width: width, height: ceil(max(1, size.height)))
    }

    static func dismantleUIView(_ uiView: iOSCustomIbarotTextView, coordinator: Coordinator) {
        uiView.delegate = nil
        uiView.onHighlight = nil
        uiView.onUnderline = nil
        coordinator.renderResult = nil
        coordinator.lastKey = nil
    }

    /// Derive an immutable style from the original attributed output. This
    /// retains imported font faces, ligature fallbacks and smaller footnotes;
    /// changing a commentary size never changes TextViewState.shared.
    private func applyTypography(to text: NSMutableAttributedString, traits: UITraitCollection) {
        let baseSize = max(1, state.fontSize)
        let requested = fontSize.map { min(64, max(12, $0)) } ?? baseSize
        let scaled = UIFontMetrics(forTextStyle: .body).scaledValue(for: requested, compatibleWith: traits)
        let scale = scaled / baseSize
        let bodyFace = state.currentFont.fontName
        let full = NSRange(location: 0, length: text.length)
        text.enumerateAttribute(.font, in: full) { value, range, _ in
            guard let font = value as? UIFont else { return }
            let size = max(1, font.pointSize * scale)
            // Footnote and ligature fallbacks keep their own face.
            let face = commentaryFontName.flatMap { name in
                font.fontName == bodyFace ? HebrewFont.font(named: name, size: size, weight: 400) : nil
            }
            text.addAttribute(.font, value: face ?? font.withSize(size), range: range)
        }
        if commentaryFontName != nil {
            // One quiet colour for the body, a lighter one for its citations;
            // the reader's coloured punctuation is for the studied text.
            text.addAttribute(.foregroundColor, value: UIColor.label.withAlphaComponent(0.82), range: full)
            for citation in Self.citations.matches(in: text.string, range: full) {
                text.addAttribute(.foregroundColor, value: UIColor.label.withAlphaComponent(0.6), range: citation.range)
            }
        }
        text.enumerateAttribute(.paragraphStyle, in: full) { value, range, _ in
            guard let paragraph = ((value as? NSParagraphStyle) ?? state.paragraphStyle)
                .mutableCopy() as? NSMutableParagraphStyle else { return }
            switch direction {
            case .leftToRight:
                paragraph.alignment = .left
                paragraph.baseWritingDirection = .leftToRight
            case .rightToLeft:
                paragraph.alignment = .right
                paragraph.baseWritingDirection = .rightToLeft
            case .natural:
                paragraph.alignment = .natural
                paragraph.baseWritingDirection = .natural
            }
            if let alignment { paragraph.alignment = alignment }
            // Smaller letters need the air that the text gets from its vowels.
            if commentaryFontName != nil { paragraph.lineHeightMultiple = max(1.18, paragraph.lineHeightMultiple) }
            text.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }
    }

    static let numberTag = "study-verse-number"
    private static let citations = try! NSRegularExpression(pattern: #"\([^()\n]{2,60}\)"#)

    private static func valid(_ range: NSRange, length: Int) -> Bool {
        range.location != NSNotFound && range.location >= 0 && range.length > 0 &&
            range.location <= length && range.length <= length - range.location
    }

    fileprivate struct RenderKey: Equatable {
        let locator: TextLocator
        let text: String
        let fontName: String
        let commentaryFontName: String?
        let emphasis: [NSRange]
        let alignment: NSTextAlignment?
        let lineLimit: Int
        let sourceFontSize: CGFloat
        let requestedFontSize: CGFloat?
        let lineHeight: Double
        let showHarakat: Bool
        let clickableAnnotations: Bool
        let enhancedUnderline: Bool
        let annotations: [Annotation]
        let selectedRange: NSRange?
        let highlightTerms: [String]
        let highlightQuery: String
        let direction: LibraryTextDirection
        let numberRange: NSRange?
        let correctionMarks: [CorrectionMark]
        let sizeCategory: String
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: LibraryStudyTextBlock
        fileprivate var lastKey: RenderKey?
        var renderResult: ArabicRenderResult?
        var isApplyingContent = false
        private var lastSelectionChange: Date?

        init(_ parent: LibraryStudyTextBlock) { self.parent = parent }

        func mappedSelection(in view: UITextView, range: NSRange? = nil) -> MappedSelection? {
            guard let result = renderResult, LibraryStudyTextRanges.sameBytes(result.sourceText, parent.text) else { return nil }
            let mapping = ClosureRangeMappingProvider { result.remapSourceRange($0) }
            let mapped = ReaderSelectionRangeMapper().mapSelection(
                displayedRange: range ?? view.selectedRange, sourceText: result.sourceText,
                displayedText: view.text, segmentIdentifier: parent.locator.persistenceKey,
                mappingProvider: mapping)
            guard case .success(let value) = mapped else { return nil }
            return value
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isApplyingContent else { return }
            if textView.selectedRange.length > 0 {
                lastSelectionChange = Date()
                if let selection = mappedSelection(in: textView) {
                    parent.onSelection?(parent.locator, selection.sourceRange, selection.fullSourceText)
                }
            }
        }

        @objc func didTap(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended, recognizer.numberOfTouches == 1,
                  let view = recognizer.view as? UITextView,
                  view.selectedRange.length == 0, !view.isDragging, !view.isDecelerating,
                  let result = renderResult, LibraryStudyTextRanges.sameBytes(result.sourceText, parent.text) else { return }
            let point = recognizer.location(in: view)
            guard view.bounds.contains(point), let position = view.closestPosition(to: point) else { return }
            let displayedIndex = view.offset(from: view.beginningOfDocument, to: position)
            guard displayedIndex >= 0, displayedIndex < view.textStorage.length,
                  view.textStorage.attribute(.link, at: displayedIndex, effectiveRange: nil) == nil,
                  // The number opens its own menu; the tap must not also open the sources.
                  view.textStorage.attribute(.textItemTag, at: displayedIndex, effectiveRange: nil) == nil else { return }
            parent.onTapCharacter?(parent.locator, result.sourceCharacterIndex(forDisplayedIndex: displayedIndex))
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let view = gestureRecognizer.view as? UITextView else { return false }
            return view.selectedRange.length == 0 && !view.isDragging && !view.isDecelerating &&
                (lastSelectionChange.map { Date().timeIntervalSince($0) >= 0.35 } ?? true)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem,
                      defaultAction: UIAction) -> UIAction? {
            // No primary action: a tap on the verse number opens its menu.
            if case .tag(LibraryStudyTextBlock.numberTag) = textItem.content { return nil }
            if case .link(let url) = textItem.content, url.scheme == CorrectionMark.scheme, let id = url.host {
                let range = textItem.range
                return UIAction { [weak self, weak textView] _ in
                    guard let self, let textView else { return }
                    self.parent.onTapCorrection?(id, range, textView)
                }
            }
            guard case .link(let url) = textItem.content,
                  url.scheme == "annotation", let raw = url.host, let id = Int64(raw) else {
                return defaultAction
            }
            let expectedLocator = parent.locator
            let expectedText = parent.text
            return UIAction { [weak self] _ in
                guard let self, self.isCurrent(expectedLocator, text: expectedText) else { return }
                self.parent.onTapAnnotation?(expectedLocator, id)
            }
        }

        func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem,
                      defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            guard case .tag(LibraryStudyTextBlock.numberTag) = textItem.content else { return .init(menu: defaultMenu) }
            return parent.numberMenu.map { .init(menu: $0()) }
        }

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let selection = mappedSelection(in: textView, range: range) else { return nil }
            let locator = parent.locator
            let source = selection.fullSourceText
            let sourceRange = selection.sourceRange
            var actions = suggestedActions
            let existing = parent.annotations.first { annotation in
                let stored = annotation.rangeDiacritics
                return LibraryStudyTextBlock.valid(stored, length: (source as NSString).length) &&
                    NSIntersectionRange(stored, sourceRange).length > 0
            }
            var annotationActions: [UIMenuElement] = []
            if let id = existing?.id {
                if parent.onTapAnnotation != nil {
                    annotationActions.append(UIAction(title: String(localized: .Annotation.editNote),
                        image: UIImage(icon: .addNote)) { [weak self] _ in
                        guard let self, self.isCurrent(locator, text: source) else { return }
                        self.parent.onTapAnnotation?(locator, id)
                    })
                }
                if parent.onDeleteAnnotation != nil {
                    annotationActions.append(UIAction(title: String(localized: .Annotation.deleteHighlightNote),
                        image: UIImage(icon: .delete), attributes: .destructive) { [weak self] _ in
                        guard let self, self.isCurrent(locator, text: source) else { return }
                        self.parent.onDeleteAnnotation?(locator, id)
                    })
                }
            } else if parent.onAddAnnotation != nil {
                let recent = Array(UserDefaults.standard.recentHighlightColors.prefix(UserDefaults.maxRecentColors))
                let colors: [UIColor] = recent.isEmpty ? [.yellow] : recent
                let highlights = colors.map { color in
                    UIAction(title: color.accessibilityName.capitalized,
                        image: UIImage(icon: .markColor)?.withTintColor(color, renderingMode: .alwaysOriginal)) { [weak self] _ in
                        guard let self, self.isCurrent(locator, text: source) else { return }
                        self.addAnnotation(range: sourceRange, source: source, mode: .highlight, color: color)
                    }
                }
                annotationActions.append(UIMenu(title: String(localized: .Annotation.highlight),
                    options: .displayInline, children: highlights))
                let color = UserDefaults.standard.recentUnderlineColors.first ?? .label
                annotationActions.append(UIAction(title: String(localized: "Underline"),
                    image: UIImage(icon: .underline)) { [weak self] _ in
                    guard let self, self.isCurrent(locator, text: source) else { return }
                    self.addAnnotation(range: sourceRange, source: source, mode: .underline, color: color)
                })
            }
            if !annotationActions.isEmpty {
                actions.insert(UIMenu(title: String(localized: .annotation),
                    image: UIImage(icon: .highlight), children: annotationActions), at: min(1, actions.count))
            }
            if let custom = parent.selectionActions?(locator, sourceRange, source, textView), !custom.isEmpty {
                actions.insert(contentsOf: custom, at: min(1, actions.count))
            }
            return UIMenu(children: actions)
        }

        fileprivate func addAnnotation(range: NSRange, source: String, mode: AnnotationMode, color: UIColor) {
            guard LibraryStudyTextRanges.sameBytes(source, parent.text),
                  renderResult.map({ LibraryStudyTextRanges.sameBytes($0.sourceText, source) }) == true,
                  LibraryStudyTextBlock.valid(range, length: (source as NSString).length),
                  Range(range, in: source) != nil else { return }
            parent.onAddAnnotation?(parent.locator, range, mode, source, color)
        }

        private func isCurrent(_ locator: TextLocator, text: String) -> Bool {
            parent.locator == locator && LibraryStudyTextRanges.sameBytes(parent.text, text) &&
                renderResult.map({ LibraryStudyTextRanges.sameBytes($0.sourceText, text) }) == true
        }
    }
}

/// Paragraphs are measured by their enclosing study surface. The original
/// whole-page viewport receipt must not be overwritten by a paragraph reflow.
@MainActor
private final class LibraryStudyBlockUIKitTextView: iOSCustomIbarotTextView {
    override func updateViewportAccessibilityMetadata() { }
}
#endif
