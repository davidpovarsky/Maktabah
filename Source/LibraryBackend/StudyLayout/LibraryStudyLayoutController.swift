#if os(iOS)
import Foundation
import Observation

/// A source block keeps the original reader's UTF-16 offsets. Canonical
/// identities, never its visual column or an estimated scroll ratio, drive sync.
struct LibraryStudySourceBlock: Identifiable {
    let locator: TextLocator
    let title: String
    let text: String
    let readerRange: NSRange?
    var id: String { locator.persistenceKey }
}

struct LibraryStudyCommentaryGroup: Identifiable {
    let id: String
    let title: String
    let category: String
    let isCommentary: Bool
    let count: Int
}

@MainActor @Observable
final class LibraryStudyLayoutController {
    private(set) var blocks: [LibraryStudySourceBlock] = []
    private(set) var graph: LibraryStudyGraph?
    private(set) var groups: [LibraryStudyCommentaryGroup] = []
    private(set) var isLoading = false
    private(set) var isLoadingLinks = false
    private(set) var error: String?
    private(set) var linksError: String?
    private(set) var requestKey = ""
    private(set) var sourceText = ""
    @ObservationIgnored let repository = LibraryStudyRepository()
    @ObservationIgnored private var nativeAnchors: [String: OtzariaLineAnchor] = [:]

    static func key(for reader: ReaderViewModel) -> String {
        let locator = reader.currentLocator ?? reader.currentBook?.backendLocator
        return "\(locator?.persistenceKey ?? String(reader.currentBook?.id ?? 0))|\(reader.currentContentId)|\(reader.currentReaderTextMode.rawValue)|\(reader.contentText.hashValue)|\(BackendCoordinator.shared.generation)"
    }

    func isCurrent(_ reader: ReaderViewModel) -> Bool {
        requestKey == Self.key(for: reader) && sourceText == reader.contentText
    }

    func load(_ reader: ReaderViewModel) async {
        let key = Self.key(for: reader)
        if requestKey == key, !blocks.isEmpty, graph != nil {
            // Re-entering from Book can reuse data while the real native
            // viewport moved. Consume its fresh snapshot before returning.
            var preferences = reader.studyLayoutPreferences
            if let offset = preferences.entrySourceCharacterIndex {
                if let block = blocks.first(where: { $0.readerRange.map { NSLocationInRange(offset, $0) } ?? false }) {
                    preferences.activeSourceLocator = block.locator
                }
                preferences.entrySourceCharacterIndex = nil
                reader.studyLayoutPreferences = preferences
            }
            return
        }
        requestKey = key
        sourceText = reader.contentText
        blocks = []; graph = nil; groups = []; nativeAnchors = [:]
        error = nil; linksError = nil; isLoading = true; isLoadingLinks = false
        repository.invalidate()
        let generation = BackendCoordinator.shared.generation
        let contentID = reader.currentContentId
        let bookID = reader.currentBook?.id
        let originalText = reader.contentText
        let renderModel = reader.backendRenderModel
        let nativeMode = OtzariaMaktabahBridge.shared.currentReadingUnitMode
        do {
            let section: LibraryTextSection
            if let existing = reader.backendSection {
                section = existing
            } else {
                guard let bookID else { throw LibraryBackendError.invalidResponse("Missing reader book") }
                let locator = reader.currentLocator ?? reader.currentBook?.backendLocator
                    ?? TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(contentID))
                section = try await BackendCoordinator.shared.section(at: locator)
            }
            try Task.checkCancellation()
            var nativeUnit: OtzariaReadingUnit?
            if renderModel == nil, section.locator.backend == .otzaria, let bookID {
                nativeUnit = await Task.detached(priority: .userInitiated) {
                    let bridge = OtzariaMaktabahBridge.shared
                    return contentID == 0
                        ? bridge.getFirstReadingUnit(bookId: bookID, mode: nativeMode)
                        : bridge.getReadingUnit(bookId: bookID, containingLineIndex: contentID, mode: nativeMode)
                }.value
            }
            try Task.checkCancellation()
            guard requestKey == key, Self.key(for: reader) == key,
                  generation == BackendCoordinator.shared.generation else { return }
            let nsSource = originalText as NSString
            let verifiedNative = nativeUnit.flatMap { $0.plainText == originalText ? $0 : nil }
            var ranges: [TextLocator: NSRange] = [:]
            if let renderModel, renderModel.text == originalText {
                for segment in renderModel.renderedSegments { ranges[segment.locator] = segment.range }
            } else if let verifiedNative {
                for anchor in verifiedNative.lineAnchors {
                    let locator = TextLocator(backend: .otzaria, workKey: section.locator.workKey,
                                              position: .legacyLine(anchor.lineIndex))
                    ranges[locator] = anchor.range
                    nativeAnchors[locator.persistenceKey] = anchor
                }
            }
            blocks = section.segments.map { segment in
                let range = ranges[segment.locator].flatMap { candidate -> NSRange? in
                    guard candidate.location >= 0, candidate.location != NSNotFound,
                          candidate.length >= 0, candidate.location <= nsSource.length,
                          candidate.length <= nsSource.length - candidate.location else { return nil }
                    return candidate
                }
                return LibraryStudySourceBlock(locator: segment.locator,
                    title: segment.heRef ?? segment.locator.position.description,
                    text: range.map(nsSource.substring(with:)) ?? LibraryPresentationPolicy.text(
                        source: segment.sourceText, translation: segment.translation, mode: reader.currentReaderTextMode),
                    readerRange: range)
            }.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            var preferences = reader.studyLayoutPreferences
            let selected = reader.searchHighlightFocusLocator ?? reader.selectedSegmentLocator
            let entry = preferences.entrySourceCharacterIndex.flatMap { offset in
                blocks.first { $0.readerRange.map { NSLocationInRange(offset, $0) } ?? false }?.locator
            }
            let retained = preferences.activeSourceLocator.flatMap { locator in
                blocks.contains(where: { $0.locator == locator }) ? locator : nil
            }
            preferences.activeSourceLocator = entry ?? selected.flatMap { locator in
                blocks.contains(where: { $0.locator == locator }) ? locator : nil
            } ?? retained ?? blocks.first?.locator
            preferences.entrySourceCharacterIndex = nil
            reader.studyLayoutPreferences = preferences
            isLoading = false
            isLoadingLinks = true
            do {
                let result = try await repository.graph(for: section)
                guard !Task.isCancelled, requestKey == key, Self.key(for: reader) == key else { return }
                graph = result
                let grouped = Dictionary(grouping: result.links, by: \.groupID)
                groups = grouped.compactMap { id, links in
                    guard let first = links.first else { return nil }
                    return LibraryStudyCommentaryGroup(id: id,
                        title: first.source.heCollectiveTitle ?? first.source.collectiveTitle ?? first.source.heRef ?? first.source.displayRef,
                        category: first.source.category, isCommentary: links.contains(where: \.isCommentary), count: links.count)
                }.sorted {
                    if $0.isCommentary != $1.isCommentary { return $0.isCommentary }
                    return $0.title.localizedStandardCompare($1.title) == .orderedAscending
                }
            } catch is CancellationError { return }
            catch {
                guard requestKey == key, Self.key(for: reader) == key else { return }
                linksError = error.localizedDescription
            }
            isLoadingLinks = false
        } catch is CancellationError { return }
        catch {
            guard requestKey == key, Self.key(for: reader) == key else { return }
            self.error = error.localizedDescription
            isLoading = false; isLoadingLinks = false
        }
    }

    func selectedGroupIDs(_ preferences: LibraryStudyLayoutPreferences) -> [String] {
        let available = Set(groups.map(\.id))
        return preferences.selectedGroupIDs?.filter(available.contains)
            ?? Array(groups.filter(\.isCommentary).prefix(3).map(\.id))
    }

    func links(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        let order = Dictionary(uniqueKeysWithValues: groups.enumerated().map { ($1, $0) })
        return (graph?.links ?? []).filter {
            order[$0.groupID] != nil && $0.sourceLocators.contains(locator)
        }.sorted {
            let lhs = order[$0.groupID] ?? 0, rhs = order[$1.groupID] ?? 0
            return lhs == rhs ? $0.id < $1.id : lhs < rhs
        }
    }

    /// A range relationship is printed once, at its first real source anchor.
    /// Its complete coverage remains available to semantic scroll synchronization.
    func displayedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        links(for: locator, groups: groups).filter { link in
            blocks.first(where: { link.sourceLocators.contains($0.locator) })?.locator == locator
        }
    }

    func paneTarget(for locator: TextLocator?, groups: [String]) -> String? {
        guard let locator, let index = blocks.firstIndex(where: { $0.locator == locator }) else { return nil }
        let rows = blocks.enumerated().filter { !displayedLinks(for: $0.element.locator, groups: groups).isEmpty }
        if let covering = rows.first(where: { row in
            displayedLinks(for: row.element.locator, groups: groups).contains { $0.sourceLocators.contains(locator) }
        }) { return covering.element.id }
        return rows.last(where: { $0.offset <= index })?.element.id ?? rows.first?.element.id
    }

    func restoreOriginalReader(_ reader: ReaderViewModel) {
        guard isCurrent(reader), let locator = reader.studyLayoutPreferences.activeSourceLocator,
              blocks.contains(where: { $0.locator == locator }) else { return }
        reader.selectedSegmentLocator = locator
        if let anchor = nativeAnchors[locator.persistenceKey] { reader.otzariaSelectedLineAnchor = anchor }
        reader.needsScrollRestore = true
    }

    func retry() { requestKey = ""; repository.invalidate() }
}
#endif
