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

    private enum Hydration: Sendable {
        case loaded(String, [LibraryTextSegment])
        case failed(String, String)
        case cancelled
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
                    VStack(alignment: .leading, spacing: 8) {
                        referenceButton(link)
                        ProgressView().controlSize(.small)
                    }
                } else {
                    ForEach(fragments(link, segments: accepted?.loaded[link.id] ?? [])) { fragment in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                referenceButton(link)
                                if fragment.continued {
                                    Text(StudyWorkspaceText(locale: .current)("continued", "המשך"))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            LibraryStudyAnnotatedText(context: fragment.context, reader: reader,
                                fontSize: CGFloat(reader.studyLayoutPreferences.commentaryFontSize),
                                sourceIsCurrent: { accepted.map(isCurrent) ?? false }, onTap: nil)
                        }
                        .accessibilityIdentifier("study-commentary-\(fragment.context.locator.persistenceKey)")
                    }
                }
            }
        }
        .task(id: request) { await hydrate() }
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
    private func hydrate() async {
        guard !Task.isCancelled, model.isCurrent(reader) else { return }
        let expected = request
        let publication = Snapshot(request: expected)
        snapshot = publication
        let repository = model.repository
        await withTaskGroup(of: Hydration.self) { group in
            var iterator = links.makeIterator()
            func submit(_ link: LibraryStudyLink, into group: inout TaskGroup<Hydration>) {
                group.addTask { @MainActor in
                    do { return .loaded(link.id, try await repository.text(for: link)) }
                    catch is CancellationError { return .cancelled }
                    catch { return .failed(link.id, error.localizedDescription) }
                }
            }
            for _ in 0..<min(3, links.count) { if let link = iterator.next() { submit(link, into: &group) } }
            while let result = await group.next() {
                guard !Task.isCancelled, request == expected, model.isCurrent(reader),
                      snapshot?.id == publication.id else {
                    group.cancelAll(); return
                }
                switch result {
                case .loaded(let id, let text): snapshot?.loaded[id] = text
                case .failed(let id, let error): snapshot?.failures[id] = error
                case .cancelled: break
                }
                if let next = iterator.next() { submit(next, into: &group) }
            }
        }
    }
}
#endif
