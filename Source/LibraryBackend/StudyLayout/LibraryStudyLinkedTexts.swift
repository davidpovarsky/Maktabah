#if os(iOS)
import SwiftUI

struct LibraryStudyLinkedTexts: View {
    let links: [LibraryStudyLink]
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let columns: Int
    let onOpen: (TextLocator) -> Void
    @State private var snapshot: Snapshot?
    @State private var retry = 0
    @State private var visiblePublications: [String: UUID] = [:]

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
        var id: String { "\(link.id)|\(context.locator.persistenceKey)|\(context.fragmentRange.location)" }
    }

    private var request: Request {
        Request(source: model.requestKey, links: links.map(\.id), mode: reader.currentReaderTextMode, retry: retry)
    }

    private var currentSnapshot: Snapshot? {
        guard let snapshot, isCurrent(snapshot) else { return nil }
        return snapshot
    }

    private func isCurrent(_ snapshot: Snapshot) -> Bool {
        self.snapshot?.id == snapshot.id && snapshot.request == request && model.isCurrent(reader)
    }

    private func fragments(_ link: LibraryStudyLink, segments: [LibraryTextSegment]) -> [Fragment] {
        segments.flatMap { segment in
            let text = LibraryPresentationPolicy.text(source: segment.sourceText,
                translation: segment.translation, mode: reader.currentReaderTextMode)
            return LibraryStudyParagraphs.ranges(in: text).enumerated().map { index, range in
                Fragment(link: link, context: LibraryStudyTextContext(locator: segment.locator,
                    title: segment.heRef ?? link.source.heRef ?? link.source.displayRef,
                    documentText: text, fragmentRange: range, readerRange: nil), continued: index > 0)
            }
        }
    }

    var body: some View {
        // Validate once per body, before creating any text/annotation context.
        let expected = request
        let accepted = currentSnapshot
        LibraryStudyColumns(count: columns) {
            ForEach(links) { link in
                if let failure = accepted?.failures[link.id] {
                    VStack(alignment: .leading, spacing: 8) {
                        referenceButton(link)
                        Text(failure).font(.caption).foregroundStyle(.secondary)
                        Button(StudyWorkspaceText(locale: .current)("Retry", "ניסיון נוסף")) { retry += 1 }
                    }
                    .accessibilityIdentifier("study-commentary-error")
                } else if accepted?.loaded[link.id] == nil {
                    loadingPlaceholder(link, publication: accepted)
                } else {
                    ForEach(fragments(link, segments: accepted?.loaded[link.id] ?? [])) { fragment in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                referenceButton(link)
                                if fragment.continued {
                                    Text(StudyWorkspaceText(locale: .current)("continued", "המשך"))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            LibraryStudyAnnotatedText(context: fragment.context, reader: reader,
                                fontSize: CGFloat(reader.studyLayoutPreferences.commentaryFontSize),
                                sourceIsCurrent: { accepted.map(isCurrent) ?? false }, onTap: nil)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.primary.opacity(0.04))
                        )
                        .accessibilityIdentifier("study-commentary-\(fragment.context.locator.persistenceKey)")
                    }
                }
            }
        }
        .task(id: expected) { beginPublication(expected) }
        .onDisappear { if let accepted { retire(accepted) } }
    }

    @ViewBuilder
    private func loadingPlaceholder(_ link: LibraryStudyLink, publication: Snapshot?) -> some View {
        if let publication {
            placeholderContent(link)
                .onScrollVisibilityChange(threshold: 0.01) { visible in
                    setVisibility(visible, for: link, publication: publication)
                }
                .task(id: isVisible(link, publication: publication)) {
                    await hydrate(link, publication: publication)
                }
                .onDisappear {
                    setVisibility(false, for: link, publication: publication)
                }
                // A new publication gets a fresh native visibility observation,
                // including when its placeholder is already inside the viewport.
                .id(PlaceholderIdentity(publication: publication.id, link: link.id))
        } else {
            placeholderContent(link)
        }
    }

    private func placeholderContent(_ link: LibraryStudyLink) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            referenceButton(link)
            ProgressView().controlSize(.small)
        }
    }

    private func isVisible(_ link: LibraryStudyLink, publication: Snapshot) -> Bool {
        visiblePublications[link.id] == publication.id
    }

    @MainActor
    private func setVisibility(_ visible: Bool, for link: LibraryStudyLink, publication: Snapshot) {
        guard isCurrent(publication), publication.request.links.contains(link.id) else { return }
        if visible { visiblePublications[link.id] = publication.id }
        else { visiblePublications.removeValue(forKey: link.id) }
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

    private func referenceButton(_ link: LibraryStudyLink) -> some View {
        Button { onOpen(link.source.locator) } label: {
            Text(link.source.heRef ?? link.source.displayRef)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color("HeaderColor"))
        .accessibilityHint(StudyWorkspaceText(locale: .current)("Open source in a new tab", "פתיחת המקור בלשונית חדשה"))
    }

    @MainActor
    private func hydrate(_ link: LibraryStudyLink, publication: Snapshot) async {
        guard !Task.isCancelled, isCurrent(publication),
              isVisible(link, publication: publication),
              publication.request.links.contains(link.id),
              snapshot?.loaded[link.id] == nil, snapshot?.failures[link.id] == nil else { return }
        let repository = model.repository
        do {
            let segments = try await repository.text(for: link)
            guard !Task.isCancelled, isCurrent(publication),
                  isVisible(link, publication: publication) else { return }
            snapshot?.loaded[link.id] = segments
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, isCurrent(publication),
                  isVisible(link, publication: publication) else { return }
            snapshot?.failures[link.id] = error.localizedDescription
        }
    }
}
#endif
