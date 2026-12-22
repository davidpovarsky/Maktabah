import SwiftUI

// The search-result card: one book is one inset-grouped section, and every
// found place in it is one `SearchResultCardRow`.

// MARK: - Shared look

/// The app tint, darkened in light mode so that small text and button labels
/// stay readable on the card.
struct SearchCardTint: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let tint = Color.accentColor
        return environment.colorScheme == .dark
            ? tint.resolve(in: environment)
            : tint.mix(with: .black, by: 0.3).resolve(in: environment)
    }
}

enum SearchCardMotion {
    static let toggle = Animation.snappy(duration: 0.30, extraBounce: 0)

    /// New content fades in after the card starts to grow and leaves at once.
    static func content(reduceMotion: Bool) -> AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.18).delay(0.06)),
            removal: .opacity.animation(.easeOut(duration: 0.12)))
    }
}

struct SearchCardButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? AnyShapeStyle(Color.appCellBackground) : AnyShapeStyle(SearchCardTint()))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(prominent ? AnyShapeStyle(SearchCardTint()) : AnyShapeStyle(Color.primary.opacity(0.05)), in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct SearchCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.05 : 0))
            .contentShape(Rectangle())
    }
}

// MARK: - Actions

/// The list's current callbacks. Rows keep this reference and compare only
/// their own values, so opening one row does not redraw the others.
@MainActor
final class SearchResultCardActions {
    var open: (SearchResultItem, SearchResultGroup) -> Void = { _, _ in }
    var toggle: (SearchResultGroup) -> Void = { _ in }
    var selectVersion: (Int, SearchResultGroup) -> Void = { _, _ in }
    var copy: (SearchResultItem) -> Void = { _ in }
    var copyText: (SearchResultItem) -> Void = { _ in }
    var searchInBook: ((SearchResultItem) -> Void)?
    var delete: (([SearchResultGroup]) -> Void)?
}

// MARK: - Row

struct SearchResultCardRow: View, Equatable {
    let group: SearchResultGroup
    let item: SearchResultItem
    let versionIndex: Int
    let isExpanded: Bool
    let bookTitle: String
    let keywords: [String]
    let mode: SearchMode
    let nearDistance: Int
    let canDelete: Bool
    let canSearchInBook: Bool
    let actions: SearchResultCardActions

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.group.id == rhs.group.id && lhs.item == rhs.item && lhs.versionIndex == rhs.versionIndex
            && lhs.group.versions.count == rhs.group.versions.count
            && lhs.isExpanded == rhs.isExpanded && lhs.bookTitle == rhs.bookTitle
            && lhs.keywords == rhs.keywords && lhs.mode == rhs.mode && lhs.nearDistance == rhs.nearDistance
            && lhs.canDelete == rhs.canDelete && lhs.canSearchInBook == rhs.canSearchInBook
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("otzaria_reader_unit_mode") private var otzariaUnitMode = "paragraph"

    @State private var resolvedHit: CachedSearchHit?
    @State private var segments: [SearchPreviewSegment] = []
    @State private var segmentsKey: String?
    @State private var showsPlaceholder = false
    @State private var placeholderShownAt: ContinuousClock.Instant?
    @State private var failure: String?
    @State private var retryToken = 0
    @State private var headerHeight: CGFloat = 44

    private var text: StudyWorkspaceText { .appLanguage }
    private var readerMode: LibraryReaderTextMode { TextViewState.shared.readerTextMode }

    var body: some View {
        let hit = item.hasResolvedSnippet ? nil : (resolvedHit ?? SearchResultSnippetProvider.original
            .cached(item, keywords, mode, nearDistance))
        let snippet = item.hasResolvedSnippet ? item.attributedText : hit?.snippet
        let content = SearchResultCardContent(
            segments: segmentsKey == previewKey ? segments : [],
            readerMode: readerMode, item: item, snippet: snippet, isExpanded: isExpanded,
            charactersBeforeMatch: typeSize.isAccessibilitySize ? 24 : 60)

        VStack(alignment: .leading, spacing: 0) {
            // The same view in both states, never animated: only the arrow turns.
            header(chapter: item.chapterTitle ?? hit?.chapterTitle)
                .transaction { $0.animation = nil }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                .padding(.bottom, -6)

            if !content.before.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(content.before) { contextLine($0) }
                }
                .padding(.bottom, 8)
                .transition(SearchCardMotion.content(reduceMotion: reduceMotion))
            }

            // This text stays the same view folded and expanded: it only moves
            // and loses its line limit, so the words being read never vanish.
            foundLine(content.found, badge: isExpanded ? 0 : hit?.remainingCount ?? 0)

            if isExpanded {
                expandedPart(content)
                    .transition(SearchCardMotion.content(reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 13)
        // Pinned to the top: centred, the place line and the arrow moved with
        // the cell's animated height while the row opened or folded.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Lines that fade out while the row shrinks stay inside its card.
        .clipped()
        .overlay(alignment: .top) { openArea(content) }
        .overlay(alignment: .topTrailing) { arrow }
        .overlay(alignment: .top) {
            if isExpanded {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: 1)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(text("Expanded search preview", "תצוגה מקדימה מורחבת"))
                    .accessibilityIdentifier("search-result-expanded-preview-\(item.stableID)")
            }
        }
        .task(id: snippetKey) { await resolveSnippet() }
        .task(id: isExpanded ? previewKey : nil) { await loadPreview() }
    }

    // MARK: Header

    private func header(chapter: String?) -> some View {
        HStack(spacing: 8) {
            if let chapter, chapter != "-", !chapter.isEmpty {
                Text(chapter)
                    .font(Font.custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 18))
            }
            Text(SearchResultRow.locationText(for: item))
                .font(.subheadline.weight(.semibold))
            if isTranslationHit {
                Text(text("Translation", "תרגום"))
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.05), in: .capsule)
            }
        }
        .lineLimit(1)
        .foregroundStyle(Color.primary.opacity(0.7))
        // Room for the arrow, which is drawn above the row.
        .padding(.trailing, 32)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityHidden(true)
    }

    private var isTranslationHit: Bool {
        guard item.backendLocator?.backend != .otzaria, let language = item.resultLanguage else { return false }
        return !language.isEmpty && language != "he"
    }

    /// Opens the book. It covers the whole folded row, and only the place line
    /// once the row is open, so the open text can be selected.
    private func openArea(_ content: SearchResultCardContent) -> some View {
        Button { actions.open(item, group) } label: {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(SearchCardPressStyle())
        .frame(maxHeight: isExpanded ? headerHeight : .infinity)
        .contextMenu { menu }
        .accessibilityLabel([bookTitle, SearchResultRow.locationText(for: item),
                             isTranslationHit ? text("Translation", "תרגום") : "",
                             isExpanded ? "" : String(content.found?.text.characters ?? AttributedString().characters)]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint(text("Opens the book", "פותח את הספר"))
        .accessibilityIdentifier("search-result-row-\(item.stableID)")
        .accessibilityActions {
            Button(isExpanded ? text("Collapse", "צמצום") : text("Expand", "הרחבה")) { actions.toggle(group) }
            Button(text("Copy", "העתקה")) { actions.copy(item) }
            if canSearchInBook {
                Button(text("Search in this book", "חיפוש בספר")) { actions.searchInBook?(item) }
            }
            if canDelete {
                Button(text("Delete", "מחיקה")) { actions.delete?([group]) }
            }
        }
    }

    private var arrow: some View {
        Button { actions.toggle(group) } label: {
            Image(systemName: "chevron.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                // The row itself changes without animation; only the arrow turns.
                .animation(reduceMotion ? nil : SearchCardMotion.toggle, value: isExpanded)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(minHeight: headerHeight)
        .padding(.top, 2)
        .padding(.trailing, 4)
        .accessibilityLabel(isExpanded ? text("Collapse", "צמצום") : text("Expand", "הרחבה"))
        .accessibilityValue(isExpanded ? text("Expanded", "מורחב") : text("Collapsed", "מצומצם"))
        .accessibilityIdentifier("search-result-preview-toggle-\(item.stableID)")
    }

    // MARK: Text

    @ViewBuilder
    private func foundLine(_ line: SearchResultCardContent.Line?, badge: Int) -> some View {
        if let line {
            Text(line.text)
                .font(font(for: line))
                .lineSpacing(3)
                .lineLimit(isExpanded ? nil : (typeSize.isAccessibilitySize ? 5 : 3))
                .multilineTextAlignment(.leading)
                // A new string replaces the old one at once: a cross-fade would
                // draw both, offset from each other, while the row resizes.
                .contentTransition(.identity)
                // Nor is its frame animated: a resized frame would show the new
                // string cut or out of place until the spring settles. The line
                // takes its new place at once; the card grows around it.
                .textSelection(.enabled)
                .foregroundStyle(.primary)
                .overlay(alignment: .bottomTrailing) {
                    if badge > 0 { SearchResultRow.remainingBadge(badge) }
                }
                .modifier(SearchCardTextFrame(isRTL: line.isRTL))
                // Its own height, never one interpolated by the row's spring.
                .fixedSize(horizontal: false, vertical: true)
                // After the frames: placed before them, the frames still
                // animated and drew the new line cut for its first frames.
                .transaction { $0.animation = nil }
                .accessibilityHidden(!isExpanded)
                .accessibilityIdentifier(line.id)
        } else {
            SearchPlaceholderLines(widths: [0.92, 0.64])
        }
    }

    private func contextLine(_ line: SearchResultCardContent.Line) -> some View {
        Text(line.text)
            .font(font(for: line))
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.primary.opacity(0.7))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(SearchCardTextFrame(isRTL: line.isRTL))
            .accessibilityIdentifier(line.id)
    }

    private func font(for line: SearchResultCardContent.Line) -> Font {
        item.usesLegacyStore && String(line.text.characters).containsArabicCharacters
            ? .custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 16) : .body
    }

    // MARK: Expanded part

    private func expandedPart(_ content: SearchResultCardContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let translation = content.translation {
                contextLine(translation).padding(.top, 6)
            }
            ForEach(content.after) { contextLine($0).padding(.top, 8) }
            if showsPlaceholder {
                SearchPlaceholderLines(widths: [0.92, 0.64])
                    .padding(.top, 3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(text("Loading full text", "טוען את הטקסט המלא"))
                    .accessibilityIdentifier("search-preview-loading-\(item.stableID)")
            }
            if content.lacksTranslation {
                note(text("There is no translation for this passage. The source is shown.",
                          "אין תרגום לקטע הזה. מוצג המקור."))
            }
            if failure != nil {
                note(text("The rest could not be loaded.", "לא ניתן לטעון את ההמשך."))
                    .accessibilityIdentifier("search-preview-error-\(item.stableID)")
            }
            actionRow.padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ value: String) -> some View {
        Text(value)
            .font(.footnote)
            .foregroundStyle(Color.primary.opacity(0.7))
            .padding(.top, 8)
    }

    @ViewBuilder
    private var actionRow: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) { openButton; secondButton; editionMenu }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { openButton; secondButton; Spacer(minLength: 8); editionMenu }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) { openButton; secondButton }
                    editionMenu
                }
            }
        }
    }

    private var openButton: some View {
        Button(text("Open", "פתיחה")) { actions.open(item, group) }
            .buttonStyle(SearchCardButtonStyle(prominent: true))
            .accessibilityIdentifier("search-result-open-\(item.stableID)")
    }

    @ViewBuilder
    private var secondButton: some View {
        if failure == nil {
            Button(text("Copy", "העתקה")) { actions.copy(item) }
                .buttonStyle(SearchCardButtonStyle())
        } else {
            Button(text("Try Again", "ניסיון חוזר")) { retryToken += 1 }
                .buttonStyle(SearchCardButtonStyle())
                .accessibilityIdentifier("search-preview-retry-\(item.stableID)")
        }
    }

    @ViewBuilder
    private var editionMenu: some View {
        if let title = editionName(item) {
            Menu {
                ForEach(Array(group.versions.enumerated()), id: \.offset) { index, version in
                    Button { actions.selectVersion(index, group) } label: {
                        if index == versionIndex {
                            Label(editionName(version) ?? "\(index + 1)", systemImage: "checkmark")
                        } else {
                            Text(editionName(version) ?? "\(index + 1)")
                        }
                    }
                    .accessibilityIdentifier("search-result-version-\(version.stableID)")
                }
            } label: {
                Text(text("Edition: \(title)", "מהדורה: \(title)"))
                    .font(.subheadline)
                    .foregroundStyle(SearchCardTint())
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search-result-versions-\(item.backendLocator?.persistenceKey ?? item.stableID)")
            .accessibilityValue("\(group.versions.count)")
        }
    }

    private func editionName(_ version: SearchResultItem) -> String? {
        if let title = version.versionTitle, !title.isEmpty { return title }
        return group.versions.count > 1 ? version.resultLanguage?.uppercased() : nil
    }

    // MARK: Menu

    @ViewBuilder
    private var menu: some View {
        Button(String(localized: "Open", defaultValue: "פתח"), systemImage: "book") { actions.open(item, group) }
        Button(String(localized: "Copy", defaultValue: "העתק"), systemImage: "doc.on.doc") { actions.copyText(item) }
        Button(String(localized: "Copy with source", defaultValue: "העתק עם מקור"), systemImage: "text.quote") {
            actions.copy(item)
        }
        if canSearchInBook {
            Button(String(localized: "Search in this book", defaultValue: "חפש בספר זה"), systemImage: "magnifyingglass") {
                actions.searchInBook?(item)
            }
        }
        if canDelete {
            Button(String(localized: "Delete", defaultValue: "מחק"), systemImage: "trash", role: .destructive) {
                actions.delete?([group])
            }
        }
    }

    // MARK: Loading

    private var snippetKey: AnyHashable? {
        item.hasResolvedSnippet || keywords.isEmpty ? nil
            : SearchResultSnippetProvider.original.requestID(item, keywords, mode, nearDistance)
    }

    /// The original archives resolve their snippet when the row is first shown.
    private func resolveSnippet() async {
        resolvedHit = nil
        guard let key = snippetKey else { return }
        try? await Task.sleep(for: .seconds(0.05))
        guard !Task.isCancelled else { return }
        let hit = await SearchResultSnippetProvider.original.resolve(item, keywords, mode, nearDistance)
        guard !Task.isCancelled, snippetKey == key else { return }
        resolvedHit = hit
    }

    private var previewKey: String {
        "\(item.stableID):\(item.backendLocator?.backend == .otzaria ? otzariaUnitMode : ""):\(retryToken)"
    }

    private func loadPreview() async {
        guard isExpanded, let locator = item.backendLocator, segmentsKey != previewKey else {
            showsPlaceholder = false
            return
        }
        let key = previewKey
        // Changes of the row's height are not animated (see the list's toggle);
        // the lines that appear fade in by their own transition.
        let motion: Animation? = nil
        if failure != nil { withAnimation(motion) { failure = nil } }
        // A fast load shows no placeholder; one that did appear stays long
        // enough not to flash.
        placeholderShownAt = nil
        let placeholder = Task { @MainActor in
            try await Task.sleep(for: SearchPlaceholderTiming.delay)
            try Task.checkCancellation()
            withAnimation(motion) { showsPlaceholder = true }
            placeholderShownAt = .now
        }
        defer { placeholder.cancel() }
        var loaded: [SearchPreviewSegment] = []
        var problem: String?
        do {
            let section: LibraryTextSection
            if locator.backend == .sefaria, let language = item.resultLanguage,
               let title = item.versionTitle, !title.isEmpty {
                section = try await BackendCoordinator.shared.section(at: locator,
                    version: LibraryTextVersionSelection(title: title, language: language))
            } else {
                section = try await BackendCoordinator.shared.section(at: locator)
            }
            loaded = SearchPreviewSegment.around(locator, in: section.segments, terms: item.highlightTerms ?? keywords)
        } catch {
            problem = error.localizedDescription
        }
        placeholder.cancel()
        // Superseded providers may throw an ordinary error after cancellation.
        // Only the current request may publish.
        guard !Task.isCancelled, key == previewKey else {
            showsPlaceholder = false
            return
        }
        if let shown = placeholderShownAt { try? await Task.sleep(until: shown + SearchPlaceholderTiming.minimum) }
        guard !Task.isCancelled, key == previewKey else {
            showsPlaceholder = false
            return
        }
        withAnimation(motion) {
            showsPlaceholder = false
            failure = problem ?? (loaded.isEmpty ? text("The text is empty.", "הטקסט ריק.") : nil)
            segments = loaded
            segmentsKey = failure == nil ? key : nil
        }
    }
}

/// Text keeps its own direction, and lines stay readable on a wide window.
private struct SearchCardTextFrame: ViewModifier {
    let isRTL: Bool

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 720, alignment: .leading)
            .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - What a row shows

/// The lines of one row: the found one, and in an open row those around it.
@MainActor
struct SearchResultCardContent {
    struct Line: Identifiable {
        let id: String
        let text: AttributedString
        let isRTL: Bool
    }

    var before: [Line] = []
    var found: Line?
    var translation: Line?
    var after: [Line] = []
    var lacksTranslation = false

    init(segments: [SearchPreviewSegment], readerMode: LibraryReaderTextMode, item: SearchResultItem,
         snippet: NSAttributedString?, isExpanded: Bool, charactersBeforeMatch: Int) {
        let snippetLine = snippet.map { value in
            Line(id: "search-result-text-\(item.stableID)",
                 text: SearchMatchStyle.display(value, charactersBeforeMatch: isExpanded ? nil : charactersBeforeMatch),
                 isRTL: value.string.isParagraphRTL)
        }
        found = snippetLine
        var passedMatch = false
        defer {
            if !isExpanded {
                // Once the book's own line is loaded, the folded row shows it
                // too, so opening and folding change only what is around it.
                if passedMatch, let line = found {
                    found = Line(id: snippetLine?.id ?? line.id,
                                 text: SearchMatchStyle.trimmed(line.text, charactersBeforeMatch: charactersBeforeMatch),
                                 isRTL: line.isRTL)
                }
                before = []; translation = nil; after = []; lacksTranslation = false
            }
        }
        for segment in segments {
            let primary = segment.primary.map {
                Line(id: "search-preview-source-\(item.stableID)-\(segment.id)", text: $0.text, isRTL: $0.isRTL)
            }
            let translated = segment.translation.map {
                Line(id: "search-preview-translation-\(item.stableID)-\(segment.id)", text: $0.text, isRTL: $0.isRTL)
            }
            let showsPrimary = readerMode == .source || readerMode == .both
                || translated == nil || segment.primary?.hasMarks == true
            let showsTranslation = readerMode == .translation || readerMode == .both
                || primary == nil || segment.translation?.hasMarks == true
            let shown = [showsPrimary ? primary : nil, showsTranslation ? translated : nil].compactMap { $0 }
            guard segment.isMatch else {
                if passedMatch { after += shown } else { before += shown }
                continue
            }
            passedMatch = true
            if segment.primary?.hasMarks != true, segment.translation?.hasMarks == true, let translated {
                // The words were found in the translation; its source gives it context.
                if showsPrimary, let primary { before.append(primary) }
                found = translated
            } else {
                found = showsPrimary ? primary : translated
                translation = showsPrimary && showsTranslation ? translated : nil
                lacksTranslation = readerMode == .translation && translated == nil
            }
        }
        // The page does not say which line was found: keep the result's own text.
        if !passedMatch { after = before + after; before = [] }
    }
}

// MARK: - Found words

extension SearchMatchStyle {
    /// Engines, the original archives and results saved by earlier versions mark
    /// the found words in different ways. All of them are shown with one style.
    static func display(_ value: NSAttributedString, charactersBeforeMatch: Int?) -> AttributedString {
        let string = value.string as NSString
        var marks: [NSRange] = []
        value.enumerateAttributes(in: NSRange(location: 0, length: value.length)) { attributes, range, _ in
            guard isMark(attributes) else { return }
            if let last = marks.last,
               string.substring(with: NSRange(location: NSMaxRange(last), length: range.location - NSMaxRange(last)))
                .allSatisfy(\.isWhitespace) {
                // Neighbouring words of one phrase are one mark.
                marks[marks.count - 1] = NSUnionRange(last, range)
            } else {
                marks.append(range)
            }
        }
        var start = 0
        if let limit = charactersBeforeMatch, let first = marks.first,
           let end = Range(NSRange(location: 0, length: first.location), in: value.string) {
            let prefix = value.string[end]
            if prefix.count > limit {
                let cut = prefix.index(prefix.endIndex, offsetBy: -limit)
                let word = prefix[cut...].firstIndex(where: \.isWhitespace).map { prefix.index(after: $0) } ?? cut
                start = NSRange(word..<prefix.endIndex, in: value.string).location
            }
        }
        var result = AttributedString(start > 0 ? "… " : "")
        var position = start
        for mark in marks {
            result += AttributedString(string.substring(with: NSRange(location: position, length: mark.location - position)))
            result += marked(string.substring(with: mark))
            position = NSMaxRange(mark)
        }
        result += AttributedString(string.substring(from: position))
        return result
    }

    /// Starts a line shortly before its first found word.
    static func trimmed(_ text: AttributedString, charactersBeforeMatch limit: Int) -> AttributedString {
        guard let first = text.runs.first(where: { $0.swiftUI.backgroundColor != nil })?.range.lowerBound else { return text }
        let prefix = text.characters[text.startIndex..<first]
        guard prefix.count > limit else { return text }
        let cut = prefix.index(prefix.endIndex, offsetBy: -limit)
        let start = prefix[cut...].firstIndex(where: \.isWhitespace).map { prefix.index(after: $0) } ?? cut
        return AttributedString("… ") + AttributedString(text[start...])
    }

    static func marked(_ word: String) -> AttributedString {
        var result = AttributedString(word)
        result.swiftUI.backgroundColor = Color(uiColor: background)
        result.inlinePresentationIntent = .stronglyEmphasized
        return result
    }

    private static func isMark(_ attributes: [NSAttributedString.Key: Any]) -> Bool {
        if attributes[marker] != nil || attributes[.backgroundColor] != nil { return true }
        guard let color = attributes[.foregroundColor] as? UIColor else { return false }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        return red > 0.7 && green < 0.5 && blue < 0.5
    }
}
