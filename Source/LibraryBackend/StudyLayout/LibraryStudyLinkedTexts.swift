#if os(iOS)
import SwiftUI

struct LibraryStudyLinkedTexts: View {
    let links: [LibraryStudyLink]
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let columns: Int
    let width: CGFloat
    /// The commentator's name, when more than one speaks here.
    let showsNames: Bool
    /// Set under the text itself: every commentary has its buttons, and a long one
    /// scrolls in a box of its own, no higher than this, so that the page around it
    /// can still be moved. nil in a pane beside the text, which already scrolls.
    var boxLimit: CGFloat? = nil
    let onOpen: (TextLocator) -> Void
    @State private var snapshot: Snapshot?
    @State private var retry = 0
    @State private var expanded: Set<String> = []
    @State private var translated: Set<String> = []
    /// Estimated as long, but the whole comment turned out to fit in its box.
    @State private var fitting: Set<String> = []
    @State private var copied: String?
    @State private var division = LibraryStudyColumns.Division()
    @State private var shared: LibraryStudySharedText?
    private let bookmarks = LibraryStudyBookmarks.shared
    @Environment(\.otzariaHanlinChatOwner) private var hanlinOwner
    @State private var visiblePublications: [String: UUID] = [:]

    private var isUnderText: Bool { boxLimit != nil }

    private struct Request: Hashable {
        let source: String
        let links: [String]
        let mode: LibraryReaderTextMode
        let retry: Int
    }
    /// Loaded bodies and errors belong to this exact local request publication.
    /// A fresh task gets a new identity even if its semantic Request is equal.
    private struct Snapshot {
        let id = UUID()
        let request: Request
        var loaded: [String: [LibraryTextSegment]] = [:]
        var failures: [String: String] = [:]
    }

    private struct PlaceholderIdentity: Hashable {
        let publication: UUID
        let link: String
    }

    private struct Fragment: Identifiable {
        let link: LibraryStudyLink
        let context: LibraryStudyTextContext
        let continued: Bool
        let emphasis: [NSRange]
        var id: String { "\(link.id)|\(context.locator.persistenceKey)|\(context.fragmentRange.location)" }
    }

    private var request: Request {
        Request(source: model.requestKey, links: links.map(\.id), mode: reader.currentReaderTextMode, retry: retry)
    }

    private var currentSnapshot: Snapshot? {
        guard let snapshot, isCurrent(snapshot) else { return nil }
        return snapshot
    }

    /// Read ahead with the section, or for this verse alone.
    private func segments(_ link: LibraryStudyLink, accepted: Snapshot?) -> [LibraryTextSegment]? {
        model.texts[link.id] ?? accepted?.loaded[link.id]
    }

    private func isCurrent(_ snapshot: Snapshot) -> Bool {
        self.snapshot?.id == snapshot.id && snapshot.request == request && model.isCurrent(reader)
    }

    private func fragments(_ link: LibraryStudyLink, segments: [LibraryTextSegment], translated: Bool) -> [Fragment] {
        segments.flatMap { segment in
            let text = LibraryPresentationPolicy.text(source: segment.sourceText,
                translation: segment.translation, mode: translated ? .both : reader.currentReaderTextMode)
            let showsSource = translated || reader.currentReaderTextMode != .translation
            let emphasis = showsSource ? segment.sourceText.readerCommentaryEmphasis : []
            return LibraryStudyParagraphs.ranges(in: text).enumerated().map { index, range in
                Fragment(link: link, context: LibraryStudyTextContext(locator: segment.locator,
                    title: segment.heRef ?? link.source.heRef ?? link.source.displayRef,
                    documentText: text, fragmentRange: range, readerRange: nil), continued: index > 0,
                    emphasis: emphasis.compactMap { bold in
                        let part = NSIntersectionRange(bold, range)
                        return part.length > 0 ? NSRange(location: part.location - range.location, length: part.length) : nil
                    })
            }
        }
    }

    var body: some View {
        // Validate once per body, before creating any text/annotation context.
        let expected = request
        let accepted = currentSnapshot
        let speakers = speakers
        Group {
            if speakers.allSatisfy({ isSettled($0, accepted: accepted) }) {
                LibraryStudyColumns(count: columns, spacing: columns > 1 ? 24 : 14, division: division,
                                    key: "\(expected.hashValue)|\(reader.studyLayoutPreferences.commentarySize)",
                                    isLoaded: true) {
                    // One block per commentator: its name never parts from its words,
                    // and a new column always begins with a name.
                    ForEach(speakers) { speaker in
                        commentary(of: speaker, accepted: accepted)
                    }
                }
            } else {
                // The commentaries of a verse appear together, never one by one.
                versePlaceholder(publication: accepted)
            }
        }
        .task(id: expected) { beginPublication(expected) }
        .sheet(item: $shared) { LibraryStudyShareSheet(text: $0.text).presentationDetents([.medium, .large]) }
        .onDisappear { if let accepted { retire(accepted) } }
    }

    // MARK: One commentator

    private struct Speaker: Identifiable {
        let links: [LibraryStudyLink]
        var id: String { links[0].id }
    }
    private var speakers: [Speaker] {
        links.reduce(into: [[LibraryStudyLink]]()) { groups, link in
            if groups.last?.last?.groupID == link.groupID { groups[groups.count - 1].append(link) }
            else { groups.append([link]) }
        }.map(Speaker.init)
    }

    private enum Piece: Identifiable {
        case text(Fragment, lines: Int)
        case loading(LibraryStudyLink)
        case failure(LibraryStudyLink, String)
        var id: String {
            switch self {
            case .text(let fragment, _): fragment.id
            case .loading(let link): "loading|" + link.id
            case .failure(let link, _): "failure|" + link.id
            }
        }
    }

    /// What to show now, and whether the comment is a long one. A shortened
    /// comment shows twelve lines; later parts are not loaded before they are needed.
    private func pieces(_ speaker: Speaker, accepted: Snapshot?) -> (shown: [Piece], isLong: Bool) {
        var all: [(piece: Piece, letters: Int)] = [], letters = 0, isWaiting = false
        for link in speaker.links {
            if let failure = accepted?.failures[link.id] { all.append((.failure(link, failure), 0)); continue }
            guard let segments = segments(link, accepted: accepted) else {
                all.append((.loading(link), 0)); isWaiting = true
                continue
            }
            for fragment in fragments(link, segments: segments, translated: translated.contains(speaker.id)) {
                let count = Self.letterCount(fragment.context.text)
                all.append((.text(fragment, lines: 0), count)); letters += count
            }
        }
        guard columns > 1 || showsNames || isUnderText else { return (all.map(\.piece), false) }
        // Not worth a button for two or three more lines.
        let isLong = letters > letterLimit && (isWaiting || letters > letterLimit * 4 / 3)
            && !(fitting.contains(fitKey(speaker)) && !isWaiting)
        // A box holds the whole comment; what is out of sight in it loads on the way.
        if isLong, isUnderText || expanded.contains(speaker.id) { return (all.map(\.piece), true) }
        guard isLong else {
            // One placeholder at a time while the length is still unknown.
            let end = all.firstIndex { if case .loading = $0.piece { true } else { false } }
            return (all.prefix(end.map { $0 + 1 } ?? all.count).map(\.piece), false)
        }
        var shown: [Piece] = [], used = 0
        for item in all {
            guard used < letterLimit else { break }
            if case .text(let fragment, _) = item.piece, used + item.letters > letterLimit {
                shown.append(.text(fragment, lines: max(2, Self.collapsedLines * (letterLimit - used) / letterLimit)))
                break
            }
            shown.append(item.piece); used += item.letters
        }
        return (shown, true)
    }

    private func isSettled(_ speaker: Speaker, accepted: Snapshot?) -> Bool {
        awaited(speaker, accepted: accepted).isEmpty
    }

    /// The comments without which this commentator cannot be shown yet.
    private func awaited(_ speaker: Speaker, accepted: Snapshot?) -> [LibraryStudyLink] {
        let content = pieces(speaker, accepted: accepted)
        return content.isLong ? [] : content.shown.compactMap { if case .loading(let link) = $0 { link } else { nil } }
    }

    private func commentary(of speaker: Speaker, accepted: Snapshot?) -> some View {
        let content = pieces(speaker, accepted: accepted)
        return VStack(alignment: .leading, spacing: 4) {
            if showsNames { heading(speaker, accepted: accepted) }
            else if isUnderText {
                HStack(spacing: 0) { Spacer(minLength: 0); actionButtons(speaker, accepted: accepted) }
            }
            if !isFolded(speaker) {
                if isUnderText, content.isLong, !expanded.contains(speaker.id) {
                    let isComplete = !content.shown.contains { if case .loading = $0 { true } else { false } }
                    LibraryStudyCommentBox(height: boxHeight, identifier: "study-commentary-box-\(speaker.id)",
                                           isComplete: isComplete, onFit: { fitting.insert(fitKey(speaker)) }) {
                        texts(content.shown, accepted: accepted, inBox: true)
                    }
                } else {
                    texts(content.shown, accepted: accepted)
                }
                if content.isLong { lengthButton(speaker) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func texts(_ shown: [Piece], accepted: Snapshot?, inBox: Bool = false) -> some View {
        let source = model.requestKey
        ForEach(shown) { piece in
            switch piece {
            case .text(let fragment, let lines):
                LibraryStudyAnnotatedText(context: fragment.context, reader: reader,
                    fontSize: CGFloat(reader.studyLayoutPreferences.commentarySize),
                    commentaryFontName: reader.studyLayoutPreferences.commentaryFontName ?? HebrewFont.commentary.rawValue,
                    emphasis: fragment.emphasis,
                    alignment: columnWidth >= 260 ? .justified : nil,
                    lineLimit: lines,
                    sourceIsCurrent: { accepted.map(isCurrent) ?? (model.requestKey == source && model.isCurrent(reader)) }, onTap: nil)
                    .accessibilityIdentifier("study-commentary-\(fragment.context.locator.persistenceKey)")
            case .loading(let link):
                loadingPlaceholder(link, inBox: inBox, publication: accepted)
            case .failure(let link, let message):
                VStack(alignment: .leading, spacing: 8) {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                    Button(StudyWorkspaceText(locale: .current)("Try Again", "ניסיון נוסף")) { retry += 1 }
                        .font(.footnote)
                }
                .accessibilityIdentifier("study-commentary-error-\(link.id)")
            }
        }
    }

    // MARK: Length

    private static let collapsedLines = 12
    private var columnWidth: CGFloat { (width - CGFloat(columns - 1) * 24) / CGFloat(max(1, columns)) }
    /// About twelve lines at this width and size.
    private var letterLimit: Int {
        let perLine = columnWidth / ((isUnderText ? shownSize : CGFloat(reader.studyLayoutPreferences.commentarySize)) * 0.45)
        return Int(max(10, perLine) * CGFloat(Self.collapsedLines + 1))
    }
    /// With the system's text size, as `LibraryStudyTextBlock` draws it.
    private var shownSize: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: CGFloat(reader.studyLayoutPreferences.commentarySize))
    }
    /// The same twelve lines, or what the screen has room for.
    private var boxHeight: CGFloat {
        let lines = shownSize * 1.2 * max(1.18, CGFloat(TextViewState.shared.lineHeight)) * CGFloat(Self.collapsedLines)
        return min(lines, max(120, boxLimit ?? .infinity)).rounded()
    }
    /// What fits belongs to this very text at this very size.
    private func fitKey(_ speaker: Speaker) -> String {
        "\(speaker.id)|\(translated.contains(speaker.id))|\(reader.currentReaderTextMode)|\(letterLimit)|\(Int(boxHeight))"
    }
    /// Vowels and cantillation marks take no width.
    static func letterCount(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { (0x0591...0x05C7).contains($1.value) ? $0 : $0 + 1 }
    }

    private func lengthButton(_ speaker: Speaker) -> some View {
        let text = StudyWorkspaceText(locale: .current)
        let isCut = !expanded.contains(speaker.id)
        return Button {
            if isCut { expanded.insert(speaker.id) } else { expanded.remove(speaker.id) }
        } label: {
            Label(isCut ? (isUnderText ? text("Show All", "הצגת הפירוש המלא") : text("Continue Reading", "המשך הפירוש"))
                        : text("Show Less", "צמצום"),
                  icon: isUnderText ? (isCut ? .showWhole : .showInBox) : (isCut ? .expand : .collapse))
                .font(.footnote.weight(.medium))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.iosTint)
        .accessibilityIdentifier("study-commentary-length-\(speaker.id)")
    }

    @ViewBuilder
    private func loadingPlaceholder(_ link: LibraryStudyLink, inBox: Bool, publication: Snapshot?) -> some View {
        // Leaving the box makes a new placeholder before the old one disappears;
        // the old one must not take the new one's place away.
        let place = inBox ? "box|" + link.id : link.id
        if let publication {
            placeholderContent
                .onScrollVisibilityChange(threshold: 0.01) { visible in
                    setVisibility(visible, for: place, publication: publication)
                }
                .task(id: isVisible(place, publication: publication)) {
                    await hydrate(link, seenAs: place, publication: publication)
                }
                .onDisappear {
                    setVisibility(false, for: place, publication: publication)
                }
                // A new publication gets a fresh native visibility observation,
                // including when its placeholder is already inside the viewport.
                .id(PlaceholderIdentity(publication: publication.id, link: place))
        } else {
            placeholderContent
        }
    }

    private static let verse = "verse"

    @ViewBuilder
    private func versePlaceholder(publication: Snapshot?) -> some View {
        if let publication {
            placeholderContent
                .onScrollVisibilityChange(threshold: 0.01) { visible in
                    setVisibility(visible, for: Self.verse, publication: publication)
                }
                .task(id: isVisible(Self.verse, publication: publication)) {
                    await hydrateVerse(publication: publication)
                }
                .onDisappear { setVisibility(false, for: Self.verse, publication: publication) }
                .id(PlaceholderIdentity(publication: publication.id, link: Self.verse))
        } else {
            placeholderContent
        }
    }

    /// The section is being read ahead. A verse that is on screen before its
    /// turn, or whose reading failed, soon asks for its own comments.
    @MainActor
    private func hydrateVerse(publication: Snapshot) async {
        guard isVisible(Self.verse, publication: publication) else { return }
        if model.isPreparingTexts { try? await Task.sleep(for: .seconds(2)) }
        var asked = Set<String>()
        while !Task.isCancelled, let accepted = currentSnapshot, accepted.id == publication.id {
            let links = speakers.flatMap { awaited($0, accepted: accepted) }.filter { asked.insert($0.id).inserted }
            guard !links.isEmpty else { return }
            await withTaskGroup(of: Void.self) { reads in
                for link in links {
                    reads.addTask { await hydrate(link, seenAs: Self.verse, publication: publication) }
                }
            }
        }
    }

    /// Holds about four lines, so the columns barely move when the text arrives.
    private var placeholderContent: some View {
        ProgressView().controlSize(.small)
        .frame(maxWidth: .infinity, minHeight: CGFloat(reader.studyLayoutPreferences.commentarySize) * 5, alignment: .topLeading)
    }

    private func isVisible(_ place: String, publication: Snapshot) -> Bool {
        visiblePublications[place] == publication.id
    }

    @MainActor
    private func setVisibility(_ visible: Bool, for place: String, publication: Snapshot) {
        guard isCurrent(publication) else { return }
        if visible { visiblePublications[place] = publication.id }
        else { visiblePublications.removeValue(forKey: place) }
    }

    @MainActor
    private func beginPublication(_ expected: Request) {
        guard !Task.isCancelled, request == expected, model.isCurrent(reader) else { return }
        snapshot = Snapshot(request: expected)
        visiblePublications.removeAll()
    }

    @MainActor
    private func retire(_ publication: Snapshot) {
        guard snapshot?.id == publication.id else { return }
        snapshot = nil
        visiblePublications.removeAll()
    }

    // MARK: Name and actions

    /// The name opens every action. Under the text the common ones have buttons of their own too.
    private func heading(_ speaker: Speaker, accepted: Snapshot?) -> some View {
        let text = StudyWorkspaceText(locale: .current)
        let size = CGFloat(reader.studyLayoutPreferences.commentarySize)
        let isTranslated = translated.contains(speaker.id)
        let canTranslate = canTranslate(speaker, accepted: accepted)
        return HStack(spacing: 0) {
            Menu {
                Button { onOpen(speaker.links[0].source.locator) } label: {
                    Label(text("Open in a New Tab", "פתיחה בלשונית חדשה"), icon: .openInNewTab)
                }
                if canTranslate {
                    Button { toggleTranslation(speaker) } label: {
                        Label(isTranslated ? text("Hide Translation", "הסתרת התרגום") : text("Show Translation", "הצגת התרגום"), icon: .translation)
                    }
                }
                Divider()
                Button { withWholeText(of: speaker) { UIPasteboard.general.string = $0 } } label: {
                    Label(text("Copy with Source", "העתקה עם המקור"), icon: .copyWithSource)
                }
                Button { withWholeText(of: speaker) { shared = .init(text: $0) } } label: {
                    Label(text("Share with Source", "שיתוף עם המקור"), icon: .share)
                }
                if let hanlinOwner, let draft = draft(speaker, accepted: accepted) {
                    Button { hanlinOwner.openStudySelection(draft) } label: {
                        Label(text(.studyChat), icon: .studyChat)
                    }
                }
                Divider()
                Button {
                    var next = reader.studyLayoutPreferences
                    next.selectedGroupIDs = model.selectedGroupIDs(next).filter { $0 != speaker.links[0].groupID }
                    reader.studyLayoutPreferences = next
                } label: {
                    Label(text("Hide This Commentator", "הסתרת המפרש"), icon: .hide)
                }
                Button { reader.studyCommentatorsPresented = true } label: {
                    Label(text("Choose Commentators…", "בחירת מפרשים…"), icon: .commentators)
                }
            } label: {
                HStack(spacing: 7) {
                    Capsule().fill(Color("HeaderColor")).frame(width: 3, height: size * 0.95)
                    Text(LibraryStudyLayoutController.title(of: speaker.links[0].source))
                        .font(Font(HebrewFont.font(named: HebrewFont.commentary.rawValue, size: size * 0.97, weight: 700)))
                        .foregroundStyle(Color.primary)
                    Image(icon: .expand).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("study-commentary-name-\(speaker.id)")
            Spacer(minLength: 8)
            actionButtons(speaker, accepted: accepted)
        }
    }

    private func canTranslate(_ speaker: Speaker, accepted: Snapshot?) -> Bool {
        reader.currentReaderTextMode != .both && speaker.links.contains { link in
            segments(link, accepted: accepted)?.contains { $0.translation?.isEmpty == false } == true
        }
    }

    private func actionButtons(_ speaker: Speaker, accepted: Snapshot?) -> some View {
        let text = StudyWorkspaceText(locale: .current)
        let isTranslated = translated.contains(speaker.id), isFolded = isFolded(speaker)
        let isBookmarked = bookmarks.contains(speaker.links[0].source.locator)
        return HStack(spacing: 0) {
            // In a narrow column the name needs the room, and its menu has the translation too.
            if canTranslate(speaker, accepted: accepted), !isFolded, !(isUnderText && showsNames && columnWidth < 300) {
                actionButton(.translation, text("Translation", "תרגום"), isOn: isTranslated) { toggleTranslation(speaker) }
                    .accessibilityIdentifier("study-commentary-translation-\(speaker.id)")
            }
            if isUnderText {
                actionButton(.bookmark, isBookmarked ? text("Remove Bookmark", "הסרת הסימנייה") : text("Bookmark", "סימנייה"),
                             isOn: isBookmarked) { toggleBookmark(speaker, accepted: accepted) }
                    .accessibilityIdentifier("study-commentary-bookmark-\(speaker.id)")
                actionButton(copied == speaker.id ? .selected : .copy, text("Copy with Source", "העתקה עם המקור"),
                             isOn: copied == speaker.id) { copy(speaker) }
                    .accessibilityIdentifier("study-commentary-copy-\(speaker.id)")
                actionButton(isFolded ? .expand : .collapse,
                             isFolded ? text("Open Commentary", "פתיחת הפירוש") : text("Fold Commentary", "קיפול הפירוש"),
                             isOn: false) { toggleFold(speaker) }
                    .accessibilityIdentifier("study-commentary-fold-\(speaker.id)")
            }
        }
    }

    private func actionButton(_ icon: MaayanotIcon, _ title: String, isOn: Bool,
                              action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Image(icon: icon)
                .font(.system(size: min(22, CGFloat(reader.studyLayoutPreferences.commentarySize) * 0.85)))
                .symbolVariant(isOn ? .fill : .none)
                .foregroundStyle(isOn ? AnyShapeStyle(Color.iosTint) : AnyShapeStyle(.tertiary))
                // Three buttons and a name share a narrow column.
                .frame(width: isUnderText && columnWidth < 300 ? 34 : 44, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Kept with the folded verses, so a tab opens again as it was left.
    private static func foldKey(_ speaker: Speaker) -> String { "comment|" + speaker.id }

    private func isFolded(_ speaker: Speaker) -> Bool {
        isUnderText && reader.studyLayoutPreferences.collapsedSourceIDs.contains(Self.foldKey(speaker))
    }

    private func toggleFold(_ speaker: Speaker) {
        guard model.isCurrent(reader) else { return }
        var next = reader.studyLayoutPreferences
        if next.collapsedSourceIDs.remove(Self.foldKey(speaker)) == nil { next.collapsedSourceIDs.insert(Self.foldKey(speaker)) }
        reader.studyLayoutPreferences = next
    }

    private func copy(_ speaker: Speaker) {
        withWholeText(of: speaker) { whole in
            UIPasteboard.general.string = whole
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            copied = speaker.id
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copied == speaker.id { copied = nil }
            }
        }
    }

    private func toggleBookmark(_ speaker: Speaker, accepted: Snapshot?) {
        let source = speaker.links[0].source
        let words = speaker.links.lazy.compactMap { segments($0, accepted: accepted)?.first?.sourceText.readerPlainText }.first ?? ""
        bookmarks.toggle(.init(locator: source.locator, title: title(of: speaker), excerpt: String(words.prefix(160))))
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func title(of speaker: Speaker) -> String {
        let source = speaker.links[0].source
        return (LibraryPresentationPolicy.prefersHebrew() ? source.heRef : nil) ?? source.displayRef
    }

    private func toggleTranslation(_ speaker: Speaker) {
        if translated.remove(speaker.id) == nil { translated.insert(speaker.id) }
    }

    /// The whole comment, including parts that the page has not needed yet.
    private func withWholeText(of speaker: Speaker, _ action: @escaping @MainActor (String) -> Void) {
        let loaded = model.texts.merging(currentSnapshot?.loaded ?? [:]) { first, _ in first }, mode = reader.currentReaderTextMode, repository = model.repository
        Task { @MainActor in
            var parts: [String] = []
            for link in speaker.links {
                var segments = loaded[link.id]
                if segments == nil { segments = try? await repository.text(for: link) }
                parts += (segments ?? []).map { LibraryPresentationPolicy.text(source: $0.sourceText, translation: $0.translation, mode: mode) }
            }
            let title = title(of: speaker)
            guard parts.contains(where: { !$0.isEmpty }) else { return }
            action(parts.filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n\n(\(title))")
        }
    }

    private func draft(_ speaker: Speaker, accepted: Snapshot?) -> LibraryStudySelectionDraft? {
        guard let link = speaker.links.first, let segments = segments(link, accepted: accepted),
              let context = fragments(link, segments: segments, translated: false).first?.context else { return nil }
        return LibraryStudySelectionDraft(context: context,
            fragmentRange: NSRange(location: 0, length: (context.text as NSString).length))
    }

    @MainActor
    private func hydrate(_ link: LibraryStudyLink, seenAs place: String, publication: Snapshot) async {
        guard !Task.isCancelled, isCurrent(publication),
              isVisible(place, publication: publication),
              publication.request.links.contains(link.id),
              segments(link, accepted: publication) == nil,
              snapshot?.loaded[link.id] == nil, snapshot?.failures[link.id] == nil else { return }
        let repository = model.repository
        do {
            let segments = try await repository.text(for: link)
            guard !Task.isCancelled, isCurrent(publication),
                  isVisible(place, publication: publication) else { return }
            snapshot?.loaded[link.id] = segments
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, isCurrent(publication),
                  isVisible(place, publication: publication) else { return }
            // The source lists a comment that has no text of its own.
            if case LibraryBackendError.invalidResponse(LibraryStudyRepository.noMatchingText) = error {
                snapshot?.loaded[link.id] = []
            } else {
                snapshot?.failures[link.id] = error.localizedDescription
            }
        }
    }
}

/// A long commentary scrolls here, inside the page. Nothing frames it: the last
/// line only fades while there is more, and the system's indicator shows while it moves.
struct LibraryStudyCommentBox<Content: View>: View {
    let height: CGFloat
    let identifier: String
    /// Nothing of the content is still loading.
    let isComplete: Bool
    /// The whole content is laid out and needs no box.
    let onFit: () -> Void
    @ViewBuilder let content: Content
    @State private var edges = Edges(above: false, below: true, fits: false)

    struct Edges: Equatable {
        var above, below, fits: Bool

        init(above: Bool, below: Bool, fits: Bool) { self.above = above; self.below = below; self.fits = fits }
        init(offset: CGFloat, content: CGFloat, box: CGFloat, isComplete: Bool = true) {
            above = offset > 2
            below = offset + box < content - 2
            fits = isComplete && content > 0 && content <= box
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) { content }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: height)
        .onScrollGeometryChange(for: Edges.self) {
            Edges(offset: $0.contentOffset.y, content: $0.contentSize.height, box: $0.containerSize.height, isComplete: isComplete)
        } action: { _, value in
            edges = value
            if value.fits { onFit() }
        }
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(edges.above ? 0 : 1), .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: 20)
                Color.black
                LinearGradient(colors: [.black, .black.opacity(edges.below ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 28)
            }
        }
        .accessibilityIdentifier(identifier)
    }
}

struct LibraryStudySharedText: Identifiable {
    let id = UUID()
    let text: String
}

struct LibraryStudyShareSheet: UIViewControllerRepresentable {
    let text: String
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
