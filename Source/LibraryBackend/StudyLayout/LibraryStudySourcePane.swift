#if os(iOS)
import SwiftUI

struct LibraryStudySourcePane: View {
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let integrated: Bool
    let width: CGFloat
    let selectedGroups: [String]
    /// The source its actions belong to; they are the same for the same key.
    let sourceKey: String
    let sourceIsCurrent: () -> Bool
    let onOpen: (TextLocator) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.locale) private var locale
    @State private var visibleSourceID: String?
    /// The verse just tapped: it is already on screen and must not jump to the top.
    @State private var tapped: TextLocator?
    @State private var viewHeight: CGFloat = .infinity
    @State private var shared: LibraryStudySharedText?
    /// On a narrow screen each verse shows one commentator at a time ("" is all).
    @State private var chosenByVerse: [String: String] = [:]

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var preferences: LibraryStudyLayoutPreferences { reader.studyLayoutPreferences }
    private var columns: Int {
        LibraryStudyColumnPlan.columns(width: max(0, Double(width) - 40), requested: preferences.columns,
            fontSize: preferences.commentarySize, accessibility: dynamicType.isAccessibilitySize)
    }
    private var isNarrow: Bool { width < 520 }
    private var verseSize: CGFloat {
        TextViewState.shared.fontSize * (integrated ? (isNarrow ? 1.1 : 1.35) : 1)
    }
    /// A short verse stands centred above its commentaries, as in the printed page.
    private func alignment(of block: LibraryStudySourceBlock) -> NSTextAlignment {
        guard integrated, block.number != nil else { return block.number == nil ? .natural : .justified }
        let letters = CGFloat(LibraryStudyLinkedTexts.letterCount(block.text)) * verseSize * 0.47
        return letters < (width - 120) * 2.6 ? .center : .justified
    }

    private var highlightTerms: [String] {
        reader.highlightTerms ?? (reader.searchText.isEmpty ? [] : [reader.searchText])
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(model.blocks) { block in
                    VStack(alignment: .leading, spacing: 0) {
                        verse(block)
                        if integrated { commentaries(of: block) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, integrated ? 0 : 3)
                    .id(block.id)
                    .accessibilityIdentifier("study-source-block-\(block.id)")
                }
                sectionStatus
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $visibleSourceID, anchor: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewHeight = $0 }
        // Above the text, not in it: a row that disappears would move the page.
        .overlay(alignment: .top) {
            if integrated, model.isLoadingLinks { loadingCommentaries }
        }
        .modifier(LibraryStudyPullNavigation(reader: reader, sourceIsCurrent: sourceIsCurrent))
        .onScrollPhaseChange { _, phase in
            guard phase == .interacting, sourceIsCurrent(), model.isCurrent(reader) else { return }
            // Match the original reader's intentional manual-scroll semantics.
            // A recreated Book text view must not replay a stale navigation event
            // over the canonical position the user has reached in this layout.
            reader.clearSearchHighlight()
            reader.targetAnnotation = nil
            reader.annotationEvent = nil
        }
        .onAppear {
            guard sourceIsCurrent() else { return }
            visibleSourceID = preferences.activeSourceLocator?.persistenceKey ?? model.blocks.first?.id
        }
        .onChange(of: model.requestKey) { _, _ in
            guard sourceIsCurrent() else { return }
            visibleSourceID = preferences.activeSourceLocator?.persistenceKey
        }
        .onChange(of: visibleSourceID) { old, new in
            guard new != old, sourceIsCurrent(),
                  let block = model.blocks.first(where: { $0.id == new }), model.isCurrent(reader) else { return }
            var next = preferences; next.activeSourceLocator = block.locator; reader.studyLayoutPreferences = next
        }
        .onChange(of: preferences.activeSourceLocator) { _, value in
            guard sourceIsCurrent() else { return }
            if value == tapped { tapped = nil; return }
            if let value, model.blocks.contains(where: { $0.locator == value }), visibleSourceID != value.persistenceKey {
                visibleSourceID = value.persistenceKey
            }
        }
        .onChange(of: reader.searchHighlightFocusLocator) { _, locator in focus(locator) }
        .onChange(of: reader.selectedSegmentLocator) { _, locator in focus(locator) }
        .onChange(of: reader.targetAnnotation) { _, annotation in
            guard sourceIsCurrent(), let annotation, annotation.contentId == reader.currentContentId else { return }
            let range = annotation.rangeDiacritics
            if let block = model.blocks.first(where: { $0.readerRange.map { NSIntersectionRange($0, range).length > 0 } ?? false }) {
                focus(block.locator)
            }
        }
        .sheet(item: $shared) { LibraryStudyShareSheet(text: $0.text).presentationDetents([.medium, .large]) }
        .accessibilityIdentifier("study-source-scroll")
    }

    private func isCurrent(_ block: LibraryStudySourceBlock) -> Bool {
        !integrated && preferences.activeSourceLocator == block.locator
    }

    private func verse(_ block: LibraryStudySourceBlock) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if let number = block.number {
                if integrated { verseMenu(block, number: number) }
                else { LibraryStudyVerseNumber(number: number, textSize: verseSize, isCurrent: isCurrent(block)) }
            }
            LibraryStudyAnnotatedText(context: LibraryStudyTextContext(locator: block.locator,
                title: block.displayTitle, documentText: block.text,
                fragmentRange: NSRange(location: 0, length: (block.text as NSString).length),
                readerRange: block.readerRange), reader: reader,
                fontSize: verseSize, alignment: alignment(of: block),
                // Beside its commentary the current verse has its own soft mark.
                selected: integrated && reader.selectedSegmentLocator == block.locator,
                highlightTerms: highlightTerms,
                sourceIsCurrent: { sourceIsCurrent() && model.isCurrent(reader) }, onTap: { index in
                    tap(block, at: index)
                }, numberRange: writtenNumber(block), numberMenu: { writtenNumberMenu(block) })
            if integrated, !model.displayedLinks(for: block.locator, groups: selectedGroups).isEmpty { foldButton(block) }
        }
        .padding(.top, integrated ? 20 : 0)
        .padding(.horizontal, integrated ? 0 : 8)
        .background {
            if isCurrent(block) {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.iosTint.opacity(0.12))
            }
        }
    }

    private var loadingCommentaries: some View {
        ProgressView(text("Loading commentaries…", "טוען פירושים…"))
            .font(.footnote)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .padding(.top, 8)
            .allowsHitTesting(false)
    }

    private func isFolded(_ block: LibraryStudySourceBlock) -> Bool { preferences.collapsedSourceIDs.contains(block.id) }

    private func toggleFold(_ block: LibraryStudySourceBlock) {
        guard sourceIsCurrent(), model.isCurrent(reader) else { return }
        var next = preferences
        if next.collapsedSourceIDs.remove(block.id) == nil { next.collapsedSourceIDs.insert(block.id) }
        reader.studyLayoutPreferences = next
    }

    private func foldTitle(_ block: LibraryStudySourceBlock) -> String {
        isFolded(block) ? text("Show Commentaries", "הצגת הפירושים") : text("Hide Commentaries", "הסתרת הפירושים")
    }

    private func foldButton(_ block: LibraryStudySourceBlock) -> some View {
        Button { toggleFold(block) } label: {
            Image(icon: isFolded(block) ? .unfoldPassage : .foldPassage)
                .font(.system(size: 15))
                .foregroundStyle(.tertiary)
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(foldTitle(block))
        .accessibilityIdentifier("study-source-collapse-\(block.id)")
    }

    /// Otzaria's text already shows "(א)", so that number itself opens the menu
    /// that Sefaria's verses have beside them. A second number would repeat it.
    private func writtenNumber(_ block: LibraryStudySourceBlock) -> NSRange? {
        integrated && block.locator.backend == .otzaria ? ReaderPassageText.openingNumber(in: block.text) : nil
    }

    private func writtenNumberMenu(_ block: LibraryStudySourceBlock) -> UIMenu {
        let title = block.title == block.locator.position.description ? ReaderPassageText.sourceName(citation: reader.getCopyCitation())
            : block.displayTitle
        let quotation = ReaderPassageText.quotation(ReaderPassageText.withoutOpeningNumber(block.text), source: title)
        func action(_ title: String, _ icon: MaayanotIcon, _ perform: @escaping () -> Void) -> UIAction {
            UIAction(title: title, image: UIImage(icon: icon)) { _ in
                guard sourceIsCurrent(), model.isCurrent(reader) else { return }
                perform()
            }
        }
        return UIMenu(children: [
            action(text("Related Sources", "מקורות קשורים"), .relatedSources) { tap(block, at: 0) },
            action(text("Copy with Source", "העתקה עם המקור"), .copyWithSource) { UIPasteboard.general.string = quotation },
            action(text("Share with Source", "שיתוף עם המקור"), .share) { shared = .init(text: quotation) },
            UIMenu(options: .displayInline, children: [
                action(foldTitle(block), isFolded(block) ? .unfoldPassage : .foldPassage) { toggleFold(block) },
            ]),
        ])
    }

    private func verseMenu(_ block: LibraryStudySourceBlock, number: String) -> some View {
        let quotation = block.text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n(\(block.displayTitle))"
        return Menu {
            Button { tap(block, at: 0) } label: {
                Label(text("Related Sources", "מקורות קשורים"), icon: .relatedSources)
            }
            Button { UIPasteboard.general.string = quotation } label: {
                Label(text("Copy with Source", "העתקה עם המקור"), icon: .copyWithSource)
            }
            Button { shared = .init(text: quotation) } label: {
                Label(text("Share with Source", "שיתוף עם המקור"), icon: .share)
            }
            Divider()
            Button { toggleFold(block) } label: {
                Label(foldTitle(block), icon: isFolded(block) ? .unfoldPassage : .foldPassage)
            }
        } label: {
            LibraryStudyVerseNumber(number: number, textSize: verseSize).contentShape(Rectangle())
        }
        .accessibilityIdentifier("study-verse-menu-\(block.id)")
    }

    private func tap(_ block: LibraryStudySourceBlock, at index: Int) {
        guard sourceIsCurrent(), model.isCurrent(reader) else { return }
        guard integrated else {
            // The commentary is already beside the text: bring it to this verse.
            tapped = block.locator
            var next = preferences; next.activeSourceLocator = block.locator; reader.studyLayoutPreferences = next
            model.requestFollow()
            return
        }
        if let range = block.readerRange { reader.didTapReaderText(at: range.location + index) }
        else { reader.selectedSegmentLocator = block.locator; reader.readerInspectorVisible = true }
    }

    @ViewBuilder
    private func commentaries(of block: LibraryStudySourceBlock) -> some View {
        let links = model.displayedLinks(for: block.locator, groups: selectedGroups)
        let present = selectedGroups.filter { id in links.contains { $0.groupID == id } }
        let single = isNarrow && present.count > 1 ? chosenByVerse[block.id] ?? present[0] : ""
        VStack(alignment: .leading, spacing: 14) {
            if isNarrow, present.count > 1, !isFolded(block) { chips(block, groups: present, chosen: single) }
            if !links.isEmpty, !isFolded(block) {
                LibraryStudyLinkedTexts(links: single.isEmpty ? links : links.filter { $0.groupID == single },
                    model: model, reader: reader, columns: columns, width: width - 40,
                    showsNames: single.isEmpty, boxLimit: viewHeight * 0.45, onOpen: onOpen)
            }
            let others = otherCommentators(of: block)
            if others > 0, !isFolded(block) {
                Button { reader.studyCommentatorsPresented = true } label: {
                    Label(text("More on this passage (\(others))", "מפרשים נוספים לקטע (\(others))"), icon: .morePassageSources)
                        .font(.footnote)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("study-more-commentators-\(block.id)")
            }
            Divider().padding(.top, 8)
        }
        .padding(.top, links.isEmpty ? 6 : 18)
    }

    private func otherCommentators(of block: LibraryStudySourceBlock) -> Int {
        let others = model.groups.filter { $0.isCommentary && !selectedGroups.contains($0.id) }.map(\.id)
        return Set(model.displayedLinks(for: block.locator, groups: others).map(\.groupID)).count
    }

    private func chips(_ block: LibraryStudySourceBlock, groups: [String], chosen: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(groups + [""], id: \.self) { id in
                    Button {
                        chosenByVerse[block.id] = id
                    } label: {
                        Text(id.isEmpty ? text("All", "הכל") : model.groups.first { $0.id == id }?.title ?? "")
                            .font(.footnote.weight(id == chosen ? .semibold : .regular))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(id == chosen ? Color.iosTint : .secondary)
                    .accessibilityAddTraits(id == chosen ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private var sectionStatus: some View {
        if let error = model.linksError {
            Label(error, icon: .problem)
                .font(.footnote).foregroundStyle(.secondary).padding()
        } else if !model.isLoadingLinks, model.graph?.links.isEmpty == true {
            Text(text("No anchored commentaries are available for this section.", "אין פירושים מקושרים לקטע הזה."))
                .font(.footnote).foregroundStyle(.secondary).padding()
        }
        if let unanchored = model.graph?.unanchoredSources, !unanchored.isEmpty {
            DisclosureGroup(text("Additional section sources", "מקורות נוספים לקטע")) {
                ForEach(unanchored) { source in
                    Button(source.heRef ?? source.displayRef) { onOpen(source.locator) }
                        .padding(.vertical, 4)
                }
            }
            .font(.footnote).padding()
        }
    }

    private func focus(_ locator: TextLocator?) {
        guard sourceIsCurrent(), let locator, model.blocks.contains(where: { $0.locator == locator }) else { return }
        visibleSourceID = locator.persistenceKey
    }
}

/// The reader around it draws again for every window, menu and bar change. The
/// pane follows its own text and choices, so those must not reach each passage.
extension LibraryStudySourcePane: @MainActor Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.reader === rhs.reader && lhs.integrated == rhs.integrated
            && lhs.width == rhs.width && lhs.selectedGroups == rhs.selectedGroups && lhs.sourceKey == rhs.sourceKey
    }
}
#endif
