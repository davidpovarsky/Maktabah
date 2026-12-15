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
    var byteID: Data { Data(id.utf8) }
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
    // A retry can reuse the exact same source key while an older load is suspended.
    @ObservationIgnored private var activeLoadID: UUID?
    @ObservationIgnored private var nativeAnchors: [String: OtzariaLineAnchor] = [:]
    @ObservationIgnored private var presentationIndex: LibraryStudyPresentationIndex?

    static func key(for reader: ReaderViewModel) -> String {
        let locator = reader.currentLocator ?? reader.currentBook?.backendLocator
        let edition = (try? JSONEncoder().encode(reader.selectedTextVersion.map { [$0.title, $0.language] }))?.base64EncodedString() ?? ""
        let currentToken = reader.contentLoadCoordinator.currentRequestToken()?.id.uuidString ?? ""
        let publishedToken = reader.loadedBackendContentToken?.id.uuidString ?? ""
        let failure: String
        if case .error(let message) = reader.state { failure = Data(message.utf8).base64EncodedString() }
        else { failure = "" }
        // Read observable publication/readiness values as well as the original
        // token. Equal-text editions still wake the host's existing task.
        return "\(locator.map(locatorKey) ?? String(reader.currentBook?.id ?? 0))|\(reader.currentContentId)|\(reader.currentReaderTextMode.rawValue)|\(sourceFingerprint(reader.contentText))|\(BackendCoordinator.shared.generation)|\(edition)|\(currentToken)|\(publishedToken)|\(reader.hasCurrentBackendContent)|\(failure)"
    }

    /// The controller's transient keys keep each provider work key byte-exact,
    /// including when Swift considers two work titles canonically equivalent.
    private static func locatorKey(_ locator: TextLocator) -> String {
        let work = Data(locator.workKey.utf8).base64EncodedString()
        let position: String
        switch locator.position {
        case .legacyLine(let line):
            position = "line:\(line)"
        case .canonicalRef(let ref):
            position = "ref:\(ref)"
        }
        return "\(locator.backend.rawValue)|\(work)|\(position)"
    }

    private func sourceBlock(matching locator: TextLocator?) -> LibraryStudySourceBlock? {
        guard let locator else { return nil }
        let key = Self.locatorKey(locator)
        return blocks.first { Self.locatorKey($0.locator) == key }
    }

    /// Task identity must distinguish the exact source representation: Swift
    /// String hashing treats canonically equivalent text as equal, but its
    /// original UTF-16 offsets can differ. Exact comparisons remain authoritative.
    private static func sourceFingerprint(_ text: String) -> Int {
        var hasher = Hasher()
        let usedContiguousBytes = text.utf8.withContiguousStorageIfAvailable { bytes in
            hasher.combine(bytes: UnsafeRawBufferPointer(bytes))
            return true
        } ?? false
        if !usedContiguousBytes {
            Data(text.utf8).withUnsafeBytes { hasher.combine(bytes: $0) }
        }
        return hasher.finalize()
    }

    func isCurrent(_ reader: ReaderViewModel) -> Bool {
        requestKey == Self.key(for: reader) && LibraryStudyTextRanges.sameBytes(sourceText, reader.contentText)
    }

    func load(_ reader: ReaderViewModel) async {
        let key = Self.key(for: reader)
        if requestKey == key, LibraryStudyTextRanges.sameBytes(sourceText, reader.contentText),
           !blocks.isEmpty, graph != nil {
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
        let loadID = UUID()
        activeLoadID = loadID
        requestKey = key
        sourceText = reader.contentText
        blocks = []; graph = nil; groups = []; nativeAnchors = [:]
        presentationIndex = nil
        error = nil; linksError = nil; isLoading = true; isLoadingLinks = false
        repository.invalidate()
        if reader.currentBook?.backendLocator != nil, !reader.hasCurrentBackendContent {
            if case .error(let message) = reader.state {
                error = message
                isLoading = false
            }
            return
        }
        let sourceVersion = reader.selectedTextVersion
        let generation = BackendCoordinator.shared.generation
        let contentID = reader.currentContentId
        let bookID = reader.currentBook?.id
        let originalText = reader.contentText
        let renderModel = reader.backendRenderModel
        let nativeMode = OtzariaMaktabahBridge.shared.currentReadingUnitMode
        do {
            let section: LibraryTextSection
            if let existing = reader.backendSection, reader.hasCurrentBackendContent {
                section = existing
            } else {
                guard let bookID else { throw LibraryBackendError.invalidResponse("Missing reader book") }
                let locator = reader.currentLocator ?? reader.currentBook?.backendLocator
                    ?? TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(contentID))
                if let sourceVersion {
                    section = try await BackendCoordinator.shared.section(at: locator, version: sourceVersion)
                } else {
                    section = try await BackendCoordinator.shared.section(at: locator)
                }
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
            guard activeLoadID == loadID, requestKey == key, Self.key(for: reader) == key,
                  generation == BackendCoordinator.shared.generation,
                  LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
            let nsSource = originalText as NSString
            let verifiedNative = nativeUnit.flatMap { LibraryStudyTextRanges.sameBytes($0.plainText, originalText) ? $0 : nil }
            var ranges: [String: NSRange] = [:]
            if let renderModel, LibraryStudyTextRanges.sameBytes(renderModel.text, originalText) {
                for segment in renderModel.renderedSegments { ranges[Self.locatorKey(segment.locator)] = segment.range }
            } else if let verifiedNative {
                for anchor in verifiedNative.lineAnchors {
                    let locator = TextLocator(backend: .otzaria, workKey: section.locator.workKey,
                                              position: .legacyLine(anchor.lineIndex))
                    let key = Self.locatorKey(locator)
                    ranges[key] = anchor.range
                    nativeAnchors[key] = anchor
                }
            }
            blocks = section.segments.map { segment in
                let range = ranges[Self.locatorKey(segment.locator)].flatMap { candidate -> NSRange? in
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
            let retained = sourceBlock(matching: preferences.activeSourceLocator)?.locator
            preferences.activeSourceLocator = entry ?? sourceBlock(matching: selected)?.locator
                ?? retained ?? blocks.first?.locator
            preferences.entrySourceCharacterIndex = nil
            reader.studyLayoutPreferences = preferences
            isLoading = false
            isLoadingLinks = true
            do {
                let result = try await repository.graph(for: section, sourceVersion: sourceVersion)
                guard !Task.isCancelled, activeLoadID == loadID, requestKey == key, Self.key(for: reader) == key,
                      LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
                presentationIndex = LibraryStudyPresentationIndex(graph: result, sourceLocators: blocks.map(\.locator))
                graph = result
                let grouped = Dictionary(grouping: result.links) { Data($0.groupID.utf8) }
                groups = grouped.values.compactMap { links in
                    guard let first = links.first else { return nil }
                    return LibraryStudyCommentaryGroup(id: first.groupID,
                        title: first.source.heCollectiveTitle ?? first.source.collectiveTitle ?? first.source.heRef ?? first.source.displayRef,
                        category: first.source.category, isCommentary: links.contains(where: \.isCommentary), count: links.count)
                }.sorted {
                    if $0.isCommentary != $1.isCommentary { return $0.isCommentary }
                    let order = $0.title.localizedStandardCompare($1.title)
                    if order == .orderedSame { return $0.byteID.lexicographicallyPrecedes($1.byteID) }
                    return order == .orderedAscending
                }
            } catch is CancellationError { return }
            catch {
                guard activeLoadID == loadID, requestKey == key, Self.key(for: reader) == key,
                      LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
                linksError = error.localizedDescription
            }
            isLoadingLinks = false
        } catch is CancellationError { return }
        catch {
            guard activeLoadID == loadID, requestKey == key, Self.key(for: reader) == key,
                  LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
            self.error = error.localizedDescription
            isLoading = false; isLoadingLinks = false
        }
    }

    func selectedGroupIDs(_ preferences: LibraryStudyLayoutPreferences) -> [String] {
        let available = Set(groups.map(\.byteID))
        return preferences.selectedGroupIDs?.filter { available.contains(Data($0.utf8)) }
            ?? Array(groups.filter(\.isCommentary).prefix(3).map(\.id))
    }

    func links(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        graph?.orderedLinks(for: locator, groups: groups) ?? []
    }

    /// A range relationship is printed once, at its first real source anchor.
    /// Its complete coverage remains available to semantic scroll synchronization.
    func displayedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] {
        guard graph != nil else { return [] }
        return presentationIndex?.displayedLinks(for: locator, groups: groups) ?? []
    }

    func displayedBlocks(groups: [String]) -> [LibraryStudySourceBlock] {
        guard graph != nil, let presentationIndex else { return [] }
        return blocks.filter { presentationIndex.hasDisplayedLinks(for: $0.locator, groups: groups) }
    }

    func paneTarget(for locator: TextLocator?, groups: [String]) -> String? {
        guard graph != nil else { return nil }
        return presentationIndex?.paneTarget(for: locator, groups: groups)
    }

    func restoreOriginalReader(_ reader: ReaderViewModel) {
        guard isCurrent(reader),
              let block = sourceBlock(matching: reader.studyLayoutPreferences.activeSourceLocator) else { return }
        reader.selectedSegmentLocator = block.locator
        if let anchor = nativeAnchors[Self.locatorKey(block.locator)] { reader.otzariaSelectedLineAnchor = anchor }
        reader.needsScrollRestore = true
    }

    func retry() {
        activeLoadID = nil
        requestKey = ""
        repository.invalidate()
    }
}
#endif
