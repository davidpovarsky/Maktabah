import SwiftUI

// The search-result card: one book is one inset-grouped section, and every
// found place in it is the rows of `SearchResultPlacePart`.

// MARK: - Shared look

/// The app tint, darkened in light mode so that small text and button labels
/// stay readable on the card.
struct SearchCardTint: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let tint = Color.accentColor.resolve(in: environment)
        return environment.colorScheme == .dark ? tint : Self.deepened(tint)
    }

    /// A power darkens the weak channels more than the strong one, so the text
    /// stays brown. Mixing with black left it looking grey beside the tint.
    static func deepened(_ tint: Color.Resolved) -> Color.Resolved {
        Color.Resolved(colorSpace: .sRGB, red: pow(tint.red, 1.4), green: pow(tint.green, 1.4),
                       blue: pow(tint.blue, 1.4), opacity: tint.opacity)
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
/// their own values, so opening one place does not redraw the others.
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

// MARK: - One place

/// What one found place shows, the same for each of its rows.
struct SearchResultPlace: Equatable {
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
    /// About as many characters as fill the folded found line.
    let charactersShown: Int
    /// The place's first row is the card's top edge: the first place of a card without a title.
    let startsCard: Bool

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.group.id == rhs.group.id && lhs.item == rhs.item && lhs.versionIndex == rhs.versionIndex
            && lhs.group.versions.count == rhs.group.versions.count
            && lhs.isExpanded == rhs.isExpanded && lhs.bookTitle == rhs.bookTitle
            && lhs.keywords == rhs.keywords && lhs.mode == rhs.mode && lhs.nearDistance == rhs.nearDistance
            && lhs.canDelete == rhs.canDelete && lhs.canSearchInBook == rhs.canSearchInBook
            && lhs.charactersShown == rhs.charactersShown && lhs.startsCard == rhs.startsCard
    }
}

/// What one place has loaded. Its rows share it.
@MainActor @Observable
final class SearchResultPlaceState {
    var resolvedHit: CachedSearchHit?
    var segments: [SearchPreviewSegment] = []
    var segmentsKey: String?
    var showsPlaceholder = false
    var placeholderShownAt: ContinuousClock.Instant?
    var failure: String?
    var retryToken = 0
    /// The height of the row under the found line, up to the card's corner radius.
    var heightBelow: CGFloat = 0
}

/// The loaded state of each place, kept while the results stay.
@MainActor
final class SearchResultPlaceStates {
    private var states: [String: SearchResultPlaceState] = [:]

    func state(for id: String) -> SearchResultPlaceState {
        if let state = states[id] { return state }
        let state = SearchResultPlaceState()
        states[id] = state
        return state
    }

    func keep(only ids: Set<String>) {
        states = states.filter { ids.contains($0.key) }
    }
}

/// The rows of one place, top to bottom. A card is one List section, and
/// each place in it is these rows:
///
/// 1. `head`: the place and the arrow. It never moves.
/// 2. `above`: the lines before the found one, shown when open.
/// 3. `found`: the found line. The same words folded and open, so it keeps its
///    height (SearchResultCardContent).
/// 4. `below`: the rest of the found line, the lines after it, the buttons
///    and the edition, shown when open.
///
/// `above` and `below` are always in the list and grow from no height. Their
/// cells keep the card's background while they grow, so the card stays one
/// piece with no gap, and no row that is already shown changes its height:
/// UIKit keeps a cell's content centred while the cell's height animates,
/// which drew the place line missing and the found line cut while a single
/// row opened (docs/FORK_DECISIONS.md, "Search cards open in rows").
enum SearchResultPlacePart: CaseIterable {
    case head, above, found, below
}

struct SearchResultPlaceRow: View, Equatable {
    let place: SearchResultPlace
    let part: SearchResultPlacePart
    let state: SearchResultPlaceState
    let actions: SearchResultCardActions

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.place == rhs.place && lhs.part == rhs.part && lhs.state === rhs.state
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("otzaria_reader_unit_mode") private var otzariaUnitMode = "paragraph"

    private var text: StudyWorkspaceText { .appLanguage }
    private var readerMode: LibraryReaderTextMode { TextViewState.shared.readerTextMode }
    private var group: SearchResultGroup { place.group }
    private var item: SearchResultItem { place.item }
    private var isExpanded: Bool { place.isExpanded }

    var body: some View {
        let hit = item.hasResolvedSnippet ? nil : (state.resolvedHit ?? SearchResultSnippetProvider.original
            .cached(item, place.keywords, place.mode, place.nearDistance))
        let snippet = item.hasResolvedSnippet ? item.attributedText : hit?.snippet
        // Only the row's opening is animated; the text that replaces the snippet comes after it, at once.
        let awaitsText = item.backendLocator != nil && state.segmentsKey != previewKey && state.failure == nil
        let content = SearchResultCardContent(
            segments: state.segmentsKey == previewKey ? state.segments : [],
            readerMode: readerMode, item: item, snippet: snippet, isExpanded: isExpanded, awaitsText: awaitsText,
            charactersBeforeMatch: typeSize.isAccessibilitySize ? 24 : 60,
            charactersShown: place.charactersShown, searched: place.keywords)
        // The growing rows are laid out for the open state even while folded,
        // so their full height is measured before they open: the first frame
        // of an opening already grows toward the right height.
        let open = isExpanded ? content : SearchResultCardContent(
            segments: state.segmentsKey == previewKey ? state.segments : [],
            readerMode: readerMode, item: item, snippet: snippet, isExpanded: true, awaitsText: awaitsText,
            charactersBeforeMatch: typeSize.isAccessibilitySize ? 24 : 60,
            charactersShown: place.charactersShown, searched: place.keywords)

        switch part {
        case .head:
            headRow(chapter: item.chapterTitle ?? hit?.chapterTitle, content: content)
        case .above:
            growing(isExpanded && !open.before.isEmpty) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(open.before) { contextLine($0) }
                }
                .padding(.top, 2)
                // The found row, which goes on with the last line, has its own space above.
                .padding(.bottom, open.before.last?.isPartOfFound == true ? 0 : 8)
            }
        case .found:
            foundRow(content.found, badge: isExpanded ? 0 : hit?.remainingCount ?? 0, content: content)
                .task(id: snippetKey) { await resolveSnippet() }
                .task(id: isExpanded ? previewKey : nil) { await loadPreview() }
        case .below:
            growing(isExpanded) {
                expandedPart(open)
                    .padding(.bottom, 13)
            }
            .overlay(alignment: .top) {
                if isExpanded {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: 1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(text("Expanded search preview", "תצוגה מקדימה מורחבת"))
                        .accessibilityIdentifier("search-result-expanded-preview-\(item.stableID)")
                }
            }
        }
    }

    /// A row that grows from no height when it opens and shrinks back when it
    /// folds. Its content is laid out at full size from the start and shown
    /// through the growing cell, top first; it fades in as it appears.
    @ViewBuilder
    private func growing<Content: View>(_ shown: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        SearchCardGrowingRow(shown: shown) {
            content()
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(shown ? 1 : 0)
                .animation(fade(shown), value: shown)
        }
        // Folded, its content is there but hidden: not read by VoiceOver and
        // not tappable through the rows around it.
        .accessibilityHidden(!shown)
        .allowsHitTesting(shown)
    }

    /// New lines fade in after their row starts to grow and leave at once.
    private func fade(_ shown: Bool) -> Animation {
        guard shown else { return Animation.easeOut(duration: 0.12) }
        return reduceMotion ? Animation.easeOut(duration: 0.2) : Animation.easeOut(duration: 0.18).delay(0.06)
    }

    // MARK: Head

    private func headRow(chapter: String?, content: SearchResultCardContent) -> some View {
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
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, -6)
        // Without a title above it this row forms the card's corners, which the system limits to half its height.
        .frame(minHeight: place.startsCard ? SearchCardFoundBackground.minimumEndRowHeight : nil)
        .overlay { openArea(content) }
        .overlay(alignment: .trailing) { arrow }
    }

    /// Only what the source says; the language of the hit is no evidence (SefariaSearchResponseDTO).
    private var isTranslationHit: Bool { item.isTranslation == true }

    /// Opens the book from the place line. VoiceOver reads the place, and in a
    /// folded place its found text, here.
    private func openArea(_ content: SearchResultCardContent) -> some View {
        Button { actions.open(item, group) } label: {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(SearchCardPressStyle())
        .modifier(SearchResultPlaceMenu(place: place, state: state, actions: actions))
        .accessibilityLabel([place.bookTitle, SearchResultRow.locationText(for: item),
                             isTranslationHit ? text("Translation", "תרגום") : "",
                             isExpanded ? "" : content.found?.spoken ?? ""]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint(text("Opens the book", "פותח את הספר"))
        .accessibilityIdentifier("search-result-row-\(item.stableID)")
        .accessibilityActions {
            Button(isExpanded ? text("Collapse", "צמצום") : text("Expand", "הרחבה")) { actions.toggle(group) }
            Button(text("Copy", "העתקה")) { actions.copy(item) }
            if place.canSearchInBook {
                Button(text("Search in this book", "חיפוש בספר")) { actions.searchInBook?(item) }
            }
            if place.canDelete {
                Button(text("Delete", "מחיקה")) { actions.delete?([group]) }
            }
        }
    }

    /// Only the arrow opens and folds the place.
    private var arrow: some View {
        Button { actions.toggle(group) } label: {
            Image(icon: .expand)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 4)
        .accessibilityLabel(isExpanded ? text("Collapse", "צמצום") : text("Expand", "הרחבה"))
        .accessibilityValue(isExpanded ? text("Expanded", "מורחב") : text("Collapsed", "מצומצם"))
        .accessibilityIdentifier("search-result-preview-toggle-\(item.stableID)")
    }

    // MARK: Found line

    /// The same words and frame folded and open. A tap on the folded line opens
    /// the book; the open line can be selected.
    @ViewBuilder
    private func foundRow(_ line: SearchResultCardContent.Line?, badge: Int, content: SearchResultCardContent) -> some View {
        Group {
            if let line {
                Text(line.text)
                    .font(font(for: line))
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .contentTransition(.identity)
                    .textSelection(.enabled)
                    .foregroundStyle(.primary)
                    .overlay(alignment: .bottomTrailing) {
                        SearchResultRow.remainingBadge(max(badge, 1))
                            .opacity(badge > 0 ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .modifier(SearchCardTextFrame(isRTL: line.isRTL))
                    .fixedSize(horizontal: false, vertical: true)
                    // The whole line, also the parts shown in the rows above
                    // and below it, so it is read once and in order.
                    .accessibilityLabel(line.spoken ?? String(line.text.characters))
                    .accessibilityHidden(!isExpanded)
                    .accessibilityIdentifier(line.id)
            } else {
                SearchPlaceholderLines(widths: [0.92, 0.64])
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 13)
        .overlay {
            if !isExpanded {
                Button { actions.open(item, group) } label: {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(SearchCardPressStyle())
                .modifier(SearchResultPlaceMenu(place: place, state: state, actions: actions))
                .accessibilityHidden(true)
            }
        }
    }

    private func contextLine(_ line: SearchResultCardContent.Line) -> some View {
        Text(line.text)
            .font(font(for: line))
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.primary.opacity(line.isPartOfFound ? 1 : 0.7))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(SearchCardTextFrame(isRTL: line.isRTL))
            .accessibilityHidden(line.isPartOfFound)
            .accessibilityIdentifier(line.id)
    }

    private func font(for line: SearchResultCardContent.Line) -> Font {
        item.usesLegacyStore && String(line.text.characters).containsArabicCharacters
            ? .custom(ArabicFont.kfgqpcUthmanTahaNaskh.rawValue, size: 16) : .body
    }

    // MARK: Below

    private func expandedPart(_ content: SearchResultCardContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let rest = content.foundRest {
                contextLine(rest).padding(.bottom, 2)
            }
            if let translation = content.translation {
                contextLine(translation).padding(.top, 6)
            }
            ForEach(content.after) { contextLine($0).padding(.top, 8) }
            if state.showsPlaceholder {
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
            if state.failure != nil {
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
        if state.failure == nil {
            Button(text("Copy", "העתקה")) { actions.copy(item) }
                .buttonStyle(SearchCardButtonStyle())
        } else {
            Button(text("Try Again", "ניסיון חוזר")) { state.retryToken += 1 }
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
                        if index == place.versionIndex {
                            Label(editionName(version) ?? "\(index + 1)", icon: .selected)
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

    // MARK: Loading

    private var snippetKey: AnyHashable? {
        item.hasResolvedSnippet || place.keywords.isEmpty ? nil
            : SearchResultSnippetProvider.original.requestID(item, place.keywords, place.mode, place.nearDistance)
    }

    /// The original archives resolve their snippet when the place is first shown.
    private func resolveSnippet() async {
        state.resolvedHit = nil
        guard let key = snippetKey else { return }
        try? await Task.sleep(for: .seconds(0.05))
        guard !Task.isCancelled else { return }
        let hit = await SearchResultSnippetProvider.original.resolve(item, place.keywords, place.mode, place.nearDistance)
        guard !Task.isCancelled, snippetKey == key else { return }
        state.resolvedHit = hit
    }

    private var previewKey: String {
        "\(item.stableID):\(item.backendLocator?.backend == .otzaria ? otzariaUnitMode : ""):\(state.retryToken)"
    }

    private func loadPreview() async {
        // Writes only real changes: every write of this shared state redraws
        // the place's rows, and one that comes while the rows grow must not
        // add a layout pass of its own.
        guard isExpanded, let locator = item.backendLocator, state.segmentsKey != previewKey else {
            if state.showsPlaceholder { state.showsPlaceholder = false }
            return
        }
        let key = previewKey
        let motion = reduceMotion ? nil : SearchCardMotion.toggle
        if state.failure != nil { withAnimation(motion) { state.failure = nil } }
        // A fast load shows no placeholder; one that did appear stays long
        // enough not to flash.
        if state.placeholderShownAt != nil { state.placeholderShownAt = nil }
        let placeholder = Task { @MainActor in
            try await Task.sleep(for: SearchPlaceholderTiming.delay)
            try Task.checkCancellation()
            withAnimation(motion) { state.showsPlaceholder = true }
            state.placeholderShownAt = .now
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
            loaded = SearchPreviewSegment.around(locator, in: section.segments, terms: item.highlightTerms ?? place.keywords,
                                                  passage: item.foundPassage(searched: place.keywords), searched: place.keywords)
        } catch {
            problem = error.localizedDescription
        }
        placeholder.cancel()
        // Superseded providers may throw an ordinary error after cancellation.
        // Only the current request may publish.
        guard !Task.isCancelled, key == previewKey else {
            if state.showsPlaceholder { state.showsPlaceholder = false }
            return
        }
        if let shown = state.placeholderShownAt { try? await Task.sleep(until: shown + SearchPlaceholderTiming.minimum) }
        guard !Task.isCancelled, key == previewKey else {
            if state.showsPlaceholder { state.showsPlaceholder = false }
            return
        }
        // The loaded lines take their place at once: the found line may change
        // its text here, and it is not resized by an animation.
        state.showsPlaceholder = false
        state.failure = problem ?? (loaded.isEmpty ? text("The text is empty.", "הטקסט ריק.") : nil)
        state.segments = loaded
        state.segmentsKey = state.failure == nil ? key : nil
    }
}

// MARK: - Long press

/// The long press of a place, the same wherever its card is touched. The card
/// is several List rows, and without a preview of its own each row lifted
/// alone: the name, the place or the text.
struct SearchResultPlaceMenu: ViewModifier {
    let place: SearchResultPlace
    let state: SearchResultPlaceState
    let actions: SearchResultCardActions

    func body(content: Content) -> some View {
        content.contextMenu { menu } preview: { SearchResultPlacePreview(place: place, state: state) }
    }

    @ViewBuilder
    private var menu: some View {
        let item = place.item
        Button(String(localized: "Open", defaultValue: "פתח"), icon: .openBook) { actions.open(item, place.group) }
        Button(String(localized: "Copy", defaultValue: "העתק"), icon: .copy) { actions.copyText(item) }
        Button(String(localized: "Copy with source", defaultValue: "העתק עם מקור"), icon: .copyWithSource) {
            actions.copy(item)
        }
        if place.canSearchInBook {
            Button(String(localized: "Search in this book", defaultValue: "חפש בספר זה"), icon: .search) {
                actions.searchInBook?(item)
            }
        }
        if place.canDelete {
            Button(String(localized: "Delete", defaultValue: "מחק"), icon: .delete, role: .destructive) {
                actions.delete?([place.group])
            }
        }
    }
}

/// The book's name, the place and the found text together, as on the card.
private struct SearchResultPlacePreview: View {
    let place: SearchResultPlace
    let state: SearchResultPlaceState
    private var width: CGFloat? { MaayanotApp.isIpad ? 320 : nil }

    var body: some View {
        let item = place.item
        let hit = item.hasResolvedSnippet ? nil : (state.resolvedHit ?? SearchResultSnippetProvider.original
            .cached(item, place.keywords, place.mode, place.nearDistance))
        let found = SearchResultCardContent(
            segments: [], readerMode: TextViewState.shared.readerTextMode, item: item,
            snippet: item.hasResolvedSnippet ? item.attributedText : hit?.snippet, isExpanded: false, awaitsText: false,
            charactersBeforeMatch: 60, charactersShown: place.charactersShown, searched: place.keywords).found
        VStack(alignment: .leading, spacing: 8) {
            if !place.bookTitle.isEmpty {
                Text(place.bookTitle).font(.headline)
            }
            Text(SearchResultRow.locationText(for: item))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary.opacity(0.7))
            if let found {
                Text(found.text)
                    .font(.body)
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .modifier(SearchCardTextFrame(isRTL: found.isRTL))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        // The iPad shows a preview at most 343 points wide beside its menu, but keeps the height it had at its own
        // width: a wider one lost the book's name and the last lines.
        .frame(minWidth: width, idealWidth: width ?? 480, maxWidth: width ?? 560, alignment: .leading)
        .background(Color.appCellBackground)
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

// MARK: - Growing rows

/// A row of a place that grows from no height. The List takes a row's new
/// height in one step when only its final height changes, so the found line
/// and the cards below jumped while the lines faded in (build 5, measured
/// frame by frame). Here the height follows the opening's progress frame by
/// frame (an Animatable value moved by the toggle's spring), and the List
/// gets a new height in every frame: the rows below and the found line move
/// with the spring. Reduce Motion: the toggle has no animation, so the row
/// takes its height at once. docs/FORK_DECISIONS.md, "Search cards open in rows".
struct SearchCardGrowingRow<Content: View>: View {
    let shown: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The content's own height, measured at full size.
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // Lines that arrive while the row is open (the loaded text)
                // grow it with the same spring instead of moving the rows below
                // in one step; a folded row has nothing to show yet.
                let animated = shown && fullHeight > 0 && !reduceMotion
                withAnimation(animated ? SearchCardMotion.toggle : nil) { fullHeight = height }
            }
            .modifier(SearchCardGrowingHeight(progress: shown ? 1 : 0, fullHeight: fullHeight))
    }
}

/// The visible part of a growing row: `progress` of its full height, top first.
struct SearchCardGrowingHeight: ViewModifier, Animatable {
    var progress: Double
    var fullHeight: CGFloat

    // Animatable is not main-actor isolated; the values are plain numbers.
    nonisolated var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(progress, fullHeight) }
        set { progress = newValue.first; fullHeight = newValue.second }
    }

    func body(content: Content) -> some View {
        content
            .frame(height: SearchCardGrowth.height(progress: progress, fullHeight: fullHeight), alignment: .top)
            .clipped()
            // A List pads a row around its text baselines. Those of the hidden
            // text lie outside a folded row, which then took about 20 pt of
            // blank card instead of none (SearchCardGrowthTests).
            .alignmentGuide(.firstTextBaseline) { $0[.top] }
            .alignmentGuide(.lastTextBaseline) { $0[.bottom] }
    }
}

/// Pure, so it is tested (SearchCardGrowthTests).
enum SearchCardGrowth {
    /// The folded height of the last row of a card; the List rounds it up to one pixel.
    static let lastRowHeight: CGFloat = 0.01
    /// The highest that one pixel can be, on a screen without scaling.
    static let foldedPixel: CGFloat = 1

    static func height(progress: Double, fullHeight: CGFloat) -> CGFloat {
        max(0, fullHeight * CGFloat(min(max(progress, 0), 1)))
    }
}

/// The found line's background. The system rounds a card's last cell; in a
/// folded card that is a row without height, which showed square corners. So the
/// found line draws them, and gives them up as the row below it grows.
struct SearchCardFoundBackground: View {
    /// The radius the system gives the other corners of the card.
    static let cornerRadius: CGFloat = 26
    /// The system limits a cell's corners to half its height, so a card's first and last rows are at least this high.
    static let minimumEndRowHeight = 2 * cornerRadius
    let endsCard: Bool
    let state: SearchResultPlaceState

    static func radius(endsCard: Bool, heightBelow: CGFloat) -> CGFloat {
        endsCard ? max(0, cornerRadius - max(0, heightBelow)) : 0
    }

    var body: some View {
        let radius = Self.radius(endsCard: endsCard, heightBelow: state.heightBelow)
        UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
            .fill(Color.appCellBackground)
    }
}

/// The background of the row below the found line. Folded at the end of a card, that row is one pixel, which would
/// square off the corners the found line rounds above it, so it is clear until it grows.
struct SearchCardBelowBackground: View {
    let state: SearchResultPlaceState

    var body: some View {
        Color.appCellBackground.opacity(state.heightBelow > SearchCardGrowth.foldedPixel ? 1 : 0)
    }
}

// MARK: - What a place shows

/// The lines of one place: the found one, and in an open place those around it.
///
/// Folded, the found line is the result's own text: it starts shortly before
/// the first found word and holds about three lines. Open, once the book's text
/// has loaded (`awaitsText`), it is the same words in the book's line, so its
/// row keeps its height but for a reference the index leaves out; the row above
/// shows what comes before them and the row below the rest, and the three read
/// on as one text. VoiceOver reads the whole line once, on the found row.
@MainActor
struct SearchResultCardContent {
    struct Line: Identifiable {
        let id: String
        var text: AttributedString
        let isRTL: Bool
        /// What VoiceOver reads, when it is more than `text`.
        var spoken: String?
        /// A piece of the found line shown beside it; read with the found line.
        var isPartOfFound = false
    }

    var before: [Line] = []
    var found: Line?
    var foundRest: Line?
    var translation: Line?
    var after: [Line] = []
    var lacksTranslation = false

    init(segments: [SearchPreviewSegment], readerMode: LibraryReaderTextMode, item: SearchResultItem,
         snippet: NSAttributedString?, isExpanded: Bool, awaitsText: Bool = false, charactersBeforeMatch: Int, charactersShown: Int,
         searched: [String] = []) {
        let snippetLine = snippet.map { value in
            Line(id: "search-result-text-\(item.stableID)",
                 text: SearchMatchStyle.display(value, charactersBeforeMatch: nil),
                 isRTL: value.string.isParagraphRTL)
        }
        found = snippetLine
        var passedMatch = false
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

        // Folded, always the result's own text: the book's line, loaded when the place opens, has
        // references and points that the search index leaves out, and the card came back changed.
        let foldedLine = (snippetLine ?? found).map { line in
            var line = line
            line.text = SearchMatchStyle.singleSpaced(line.text)
            return line
        }
        if let foldedLine {
            let parts = SearchMatchStyle.split(foldedLine.text, charactersBeforeMatch: charactersBeforeMatch,
                                               charactersShown: charactersShown, searched: searched)
            let folded = Line(id: foldedLine.id, text: (parts.start.characters.isEmpty ? AttributedString() : AttributedString("… "))
                    + parts.shown
                    + (parts.rest.characters.isEmpty ? AttributedString() : AttributedString(" …")),
                              isRTL: foldedLine.isRTL, spoken: String(foldedLine.text.characters))
            if isExpanded, !awaitsText, var whole = found {
                // One line, as folded: with its breaks it would be taller, and its row should keep its height.
                whole.text = SearchMatchStyle.singleSpaced(whole.text)
                // The pieces of the open line follow each other, so nothing stands between them.
                let pieces = SearchMatchStyle.split(whole.text, around: parts.shown)
                    ?? SearchMatchStyle.split(whole.text, charactersBeforeMatch: charactersBeforeMatch,
                                              charactersShown: charactersShown, searched: searched)
                found = Line(id: whole.id, text: pieces.shown, isRTL: whole.isRTL, spoken: String(whole.text.characters))
                if !pieces.start.characters.isEmpty {
                    before.append(Line(id: "search-found-start-\(item.stableID)", text: pieces.start,
                                       isRTL: whole.isRTL, isPartOfFound: true))
                }
                if !pieces.rest.characters.isEmpty {
                    foundRest = Line(id: "search-found-rest-\(item.stableID)", text: pieces.rest,
                                     isRTL: whole.isRTL, isPartOfFound: true)
                }
            } else {
                found = folded
            }
        }
        if !isExpanded {
            before = []; foundRest = nil; translation = nil; after = []; lacksTranslation = false
        }
    }
}

// MARK: - Found words

extension SearchResultItem {
    /// The words around this result's find, for the open card and the reader (SearchFoundSpot).
    func foundPassage(searched: [String]) -> String {
        let text = SearchMatchStyle.display(attributedText, charactersBeforeMatch: nil)
        return SearchFoundSpot.passage(of: Array(text.characters), marks: SearchMatchStyle.marks(in: text), searched: searched)
    }

    func foundPassage(query: String) -> String {
        foundPassage(searched: FtsQueryParser.extractKeywords(query: query, mode: .contains))
    }
}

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

    /// The found line in three: what comes before the part a folded card shows, that part, and the rest
    /// (SearchFoundLineText.shown).
    static func split(_ text: AttributedString, charactersBeforeMatch: Int, charactersShown: Int, searched: [String] = [])
        -> (start: AttributedString, shown: AttributedString, rest: AttributedString) {
        let line = Array(text.characters), marks = marks(in: text)
        func shown(from mark: Range<Int>?) -> Range<Int> {
            SearchFoundLineText.shown(of: line, mark: mark, charactersBefore: charactersBeforeMatch, count: charactersShown)
        }
        // From the first found word, as long as the find that the open card and the reader lead to is in it.
        var place = shown(from: marks.first)
        if let best = SearchFoundSpot.best(of: marks, in: line, searched: searched), best.upperBound > place.upperBound {
            place = shown(from: best)
        }
        return split(text, at: place)
    }

    /// The book's whole line in three, cut at the words the folded card shows.
    static func split(_ text: AttributedString, around folded: AttributedString)
        -> (start: AttributedString, shown: AttributedString, rest: AttributedString)? {
        SearchFoundLineText.place(of: Array(folded.characters), in: Array(text.characters), marks: marks(in: text))
            .map { split(text, at: $0) }
    }

    private static func split(_ text: AttributedString, at place: Range<Int>)
        -> (start: AttributedString, shown: AttributedString, rest: AttributedString) {
        let from = text.characters.index(text.startIndex, offsetBy: place.lowerBound)
        let to = text.characters.index(from, offsetBy: place.count)
        var rest = AttributedString(text[to...])
        while let first = rest.characters.first, first.isWhitespace { rest.characters.removeFirst() }
        return (AttributedString(text[..<from]), AttributedString(text[from..<to]), rest)
    }

    /// The found words, counted in characters.
    static func marks(in text: AttributedString) -> [Range<Int>] {
        text.runs.filter { $0.swiftUI.backgroundColor != nil }.map {
            let start = text.characters.distance(from: text.startIndex, to: $0.range.lowerBound)
            return start..<start + text.characters.distance(from: $0.range.lowerBound, to: $0.range.upperBound)
        }
    }

    /// The same marked text on one line (SearchFoundLineText).
    static func singleSpaced(_ text: AttributedString) -> AttributedString {
        let runs = text.runs.map { (attributes: $0.attributes, text: String(text.characters[$0.range])) }
        return zip(runs, SearchFoundLineText.singleSpaced(runs.map(\.text))).reduce(into: AttributedString()) {
            $0 += AttributedString($1.1, attributes: $1.0.attributes)
        }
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

    static func isMark(_ attributes: [NSAttributedString.Key: Any]) -> Bool {
        if attributes[marker] != nil || attributes[.backgroundColor] != nil { return true }
        guard let color = attributes[.foregroundColor] as? UIColor else { return false }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        return red > 0.7 && green < 0.5 && blue < 0.5
    }
}
