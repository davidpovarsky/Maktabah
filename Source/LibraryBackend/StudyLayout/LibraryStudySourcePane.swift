#if os(iOS)
import SwiftUI

struct LibraryStudySourcePane: View {
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let integrated: Bool
    let width: CGFloat
    let selectedGroups: [String]
    let sourceIsCurrent: () -> Bool
    let onOpen: (TextLocator) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.locale) private var locale
    @State private var visibleSourceID: String?

    private var text: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    private var preferences: LibraryStudyLayoutPreferences { reader.studyLayoutPreferences }
    private var columns: Int {
        LibraryStudyColumnPlan.columns(width: max(0, Double(width) - 40), requested: preferences.columns,
            fontSize: preferences.commentaryFontSize, accessibility: dynamicType.isAccessibilitySize)
    }
    private var highlightTerms: [String] {
        reader.highlightTerms ?? (reader.searchText.isEmpty ? [] : [reader.searchText])
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(model.blocks) { block in
                    VStack(alignment: .leading, spacing: 12) {
                        sourceHeader(block)
                        LibraryStudyAnnotatedText(context: LibraryStudyTextContext(locator: block.locator,
                            title: block.title, documentText: block.text,
                            fragmentRange: NSRange(location: 0, length: (block.text as NSString).length),
                            readerRange: block.readerRange), reader: reader,
                            selected: reader.selectedSegmentLocator == block.locator,
                            highlightTerms: highlightTerms,
                            sourceIsCurrent: { sourceIsCurrent() && model.isCurrent(reader) }, onTap: { index in
                                guard sourceIsCurrent(), model.isCurrent(reader) else { return }
                                if let range = block.readerRange { reader.didTapReaderText(at: range.location + index) }
                                else { reader.selectedSegmentLocator = block.locator; reader.readerInspectorVisible = true }
                            })
                        if integrated, !preferences.collapsedSourceIDs.contains(block.id) {
                            let links = model.displayedLinks(for: block.locator, groups: selectedGroups)
                            if !links.isEmpty {
                                LibraryStudyLinkedTexts(links: links, model: model, reader: reader,
                                    columns: columns, onOpen: onOpen)
                                    .padding(.top, 6)
                            }
                        }
                        Divider()
                    }
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .id(block.id)
                    .accessibilityIdentifier("study-source-block-\(block.id)")
                }
                sectionStatus
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $visibleSourceID, anchor: .top)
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
        .accessibilityIdentifier("study-source-scroll")
    }

    private func sourceHeader(_ block: LibraryStudySourceBlock) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(block.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color("HeaderColor"))
            Spacer(minLength: 0)
            #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
            if BackendComposition.hasWorkLinkCandidate(block.locator) {
                StudyWorkLinkMenu(source: block.locator, request: model.requestKey,
                    label: text("Commentary editions", "מהדורות הפירוש"),
                    failure: text("Edition unavailable", "המהדורה אינה זמינה"),
                    isCurrent: { sourceIsCurrent() && model.isCurrent(reader) }, onOpen: onOpen)
                    .id(block.locator.persistenceKey)
            }
            #endif
            if integrated, !model.displayedLinks(for: block.locator, groups: selectedGroups).isEmpty {
                Button {
                    guard sourceIsCurrent(), model.isCurrent(reader) else { return }
                    var next = preferences
                    if next.collapsedSourceIDs.contains(block.id) { next.collapsedSourceIDs.remove(block.id) }
                    else { next.collapsedSourceIDs.insert(block.id) }
                    reader.studyLayoutPreferences = next
                } label: {
                    Image(systemName: preferences.collapsedSourceIDs.contains(block.id) ? "chevron.down" : "chevron.up")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preferences.collapsedSourceIDs.contains(block.id)
                    ? text("Show commentaries", "הצגת המפרשים") : text("Hide commentaries", "הסתרת המפרשים"))
                .accessibilityIdentifier("study-source-collapse-\(block.id)")
            }
        }
        .accessibilityAddTraits(.isHeader)
    }

    private var hasCompanion: Bool {
        #if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
        model.blocks.contains { BackendComposition.hasWorkLinkCandidate($0.locator) }
        #else
        false
        #endif
    }

    @ViewBuilder
    private var sectionStatus: some View {
        if let error = model.linksError {
            Label(error, systemImage: "exclamationmark.circle")
                .font(.footnote).foregroundStyle(.secondary).padding()
        } else if !model.isLoadingLinks, model.graph?.links.isEmpty == true, !hasCompanion {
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

#if canImport(MaktabahVector) && !MAKTABAH_EXTENSION
/// Appears alongside the source in both integrated and split layouts, including
/// sections for which the independent edition-specific graph has no edges.
private struct StudyWorkLinkMenu: View {
    let source: TextLocator
    let request, label, failure: String
    let isCurrent: () -> Bool
    let onOpen: (TextLocator) -> Void
    @State private var choices: [BackendComposition.WorkLinkChoice] = []
    @State private var selected: BackendComposition.WorkLinkChoice?
    @State private var failed = false

    var body: some View {
        HStack {
            if !choices.isEmpty {
                Menu {
                    ForEach(choices) { choice in
                        Button("\(choice.title) · \(choice.versionTitle)") {
                            guard isCurrent(), BackendComposition.isCurrent(choice) else { return }
                            selected = choice
                        }
                    }
                } label: {
                    Image(systemName: "book.pages")
                }
                .disabled(selected != nil)
                .accessibilityLabel(label)
                .accessibilityIdentifier("study-work-links-\(source.persistenceKey)")
            }
            if failed { Text(failure).font(.caption).foregroundStyle(.secondary) }
        }
        .task(id: request) {
            choices = []
            failed = false
            selected = nil
            do {
                let values = try await BackendComposition.workLinkChoices(from: source)
                guard !Task.isCancelled, isCurrent() else { return }
                choices = values
            } catch {
                if !Task.isCancelled && isCurrent() { failed = true }
            }
        }
        .task(id: selected?.editionID) {
            guard let choice = selected, choice.source == source, isCurrent() else { return }
            defer { if !Task.isCancelled { selected = nil } }
            failed = false
            do {
                let target = try await BackendComposition.workLinkTarget(choice)
                guard !Task.isCancelled, isCurrent(), BackendComposition.isCurrent(choice) else { return }
                onOpen(target)
            } catch {
                if !Task.isCancelled && isCurrent() { failed = true }
            }
        }
    }
}
#endif
#endif
