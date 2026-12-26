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
    let rank: Int?
    var era: LibraryStudyCommentator.Era { LibraryStudyCommentator.era(rank: rank, category: category) }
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
    /// Texts of the chosen comments, by link, read ahead of the reader.
    private(set) var texts: [String: [LibraryTextSegment]] = [:]
    private(set) var isPreparingTexts = false
    /// A new value for every graph, also when its source is the same.
    private(set) var linksRevision = 0
    /// Mikraot Gedolot opens complete: its page waits until the first verses
    /// have their commentaries, but never longer than `longestHold`.
    private(set) var isHoldingPage = false
    @ObservationIgnored let repository = LibraryStudyRepository()
    @ObservationIgnored private var nativeAnchors: [String: OtzariaLineAnchor] = [:]
    @ObservationIgnored private var presentationIndex: LibraryStudyPresentationIndex?
    @ObservationIgnored private var unpublishedTexts: [String: [LibraryTextSegment]] = [:]
    @ObservationIgnored private var publishing: Task<Void, Never>?
    @ObservationIgnored private var holdLimit: Task<Void, Never>?
    private static let longestHold = Duration.seconds(5)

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
        return "\(locator?.persistenceKey ?? String(reader.currentBook?.id ?? 0))|\(reader.currentContentId)|\(reader.currentReaderTextMode.rawValue)|\(sourceFingerprint(reader.contentText))|\(BackendCoordinator.shared.generation)|\(edition)|\(currentToken)|\(publishedToken)|\(reader.hasCurrentBackendContent)|\(failure)"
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
        requestKey = key
        sourceText = reader.contentText
        blocks = []; graph = nil; groups = []; nativeAnchors = [:]
        presentationIndex = nil
        texts = [:]; unpublishedTexts = [:]; publishing?.cancel(); publishing = nil
        isPreparingTexts = false
        error = nil; linksError = nil; isLoading = true; isLoadingLinks = false
        holdPage()
        repository.invalidate()
        if reader.currentBook?.backendLocator != nil, !reader.hasCurrentBackendContent {
            if case .error(let message) = reader.state {
                error = message
                isLoading = false
                releasePage()
            }
            return
        }
        let sourceVersion = reader.selectedTextVersion
        let generation = BackendCoordinator.shared.generation
        let contentID = reader.currentContentId
        let bookID = reader.currentBook?.id
        let originalText = reader.contentText
        let renderModel = reader.backendRenderModel
        let nativeMode = OtzariaMaayanotBridge.shared.currentReadingUnitMode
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
                    let bridge = OtzariaMaayanotBridge.shared
                    return contentID == 0
                        ? bridge.getFirstReadingUnit(bookId: bookID, mode: nativeMode)
                        : bridge.getReadingUnit(bookId: bookID, containingLineIndex: contentID, mode: nativeMode)
                }.value
            }
            try Task.checkCancellation()
            guard requestKey == key, Self.key(for: reader) == key,
                  generation == BackendCoordinator.shared.generation,
                  LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
            let nsSource = originalText as NSString
            let verifiedNative = nativeUnit.flatMap { LibraryStudyTextRanges.sameBytes($0.plainText, originalText) ? $0 : nil }
            var ranges: [TextLocator: NSRange] = [:]
            if let renderModel, LibraryStudyTextRanges.sameBytes(renderModel.text, originalText) {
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
                let result = try await repository.graph(for: section, sourceVersion: sourceVersion)
                guard !Task.isCancelled, requestKey == key, Self.key(for: reader) == key,
                      LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
                presentationIndex = LibraryStudyPresentationIndex(graph: result, sourceLocators: blocks.map(\.locator))
                isPreparingTexts = true
                graph = result
                linksRevision += 1
                let grouped = Dictionary(grouping: result.links, by: \.groupID)
                groups = grouped.compactMap { id, links in
                    guard let first = links.first else { return nil }
                    return LibraryStudyCommentaryGroup(id: id,
                        title: Self.title(of: first.source),
                        category: first.source.category, isCommentary: links.contains(where: \.isCommentary), count: links.count,
                        rank: LibraryStudyCommentator.rank(of: first.source))
                }.sorted {
                    if $0.isCommentary != $1.isCommentary { return $0.isCommentary }
                    if $0.rank != $1.rank { return ($0.rank ?? .max) < ($1.rank ?? .max) }
                    return $0.title.localizedStandardCompare($1.title) == .orderedAscending
                }
            } catch is CancellationError { return }
            catch {
                guard requestKey == key, Self.key(for: reader) == key,
                      LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
                linksError = error.localizedDescription
                releasePage()
            }
            isLoadingLinks = false
        } catch is CancellationError { return }
        catch {
            guard requestKey == key, Self.key(for: reader) == key,
                  LibraryStudyTextRanges.sameBytes(originalText, reader.contentText) else { return }
            self.error = error.localizedDescription
            isLoading = false; isLoadingLinks = false
            releasePage()
        }
    }

    // MARK: Reading ahead

    /// Reads the comments of these commentators for the whole section, from the
    /// current verse onwards, so that they are there before the reader arrives.
    /// What fails here is read again when its verse is on screen.
    func prepare(groups: [String], reader: ReaderViewModel) async {
        guard let graph, isCurrent(reader) else { return }
        let key = requestKey, repository = repository
        let active = reader.studyLayoutPreferences.activeSourceLocator
        let start = blocks.firstIndex { $0.locator == active } ?? 0
        let order = Array(blocks[start...]) + blocks[..<start].reversed()
        func missing(_ blocks: some Sequence<LibraryStudySourceBlock>) -> [LibraryStudyLink] {
            var seen = Set<String>()
            return blocks.flatMap { displayedLinks(for: $0.locator, groups: groups) }
                .filter { texts[$0.id] == nil && seen.insert($0.id).inserted }
        }
        isPreparingTexts = true
        var firstScreen = Set(missing(order.prefix(3)).map(\.id))
        if firstScreen.isEmpty { releasePage() }
        var batches = LibraryStudyTextBatches.plan(missing(order), section: graph.sectionLocator).makeIterator()
        // The embedded engine reads verse by verse, so it gets more at a time.
        let readsAtOnce = graph.sectionLocator.backend == .sefariaEmbedded ? 6 : 4
        await withTaskGroup(of: [String: [LibraryTextSegment]]?.self) { reads in
            func readNext() {
                guard !Task.isCancelled, let batch = batches.next() else { return }
                reads.addTask { try? await repository.texts(for: batch) }
            }
            for _ in 0..<readsAtOnce { readNext() }
            for await result in reads {
                guard !Task.isCancelled, requestKey == key else { continue }
                if let result {
                    unpublishedTexts.merge(result) { first, _ in first }
                    let wasWaiting = !firstScreen.isEmpty
                    firstScreen.subtract(result.keys)
                    if wasWaiting, firstScreen.isEmpty {
                        publishTexts()
                        releasePage()
                    } else {
                        publishTextsSoon()
                    }
                }
                readNext()
            }
        }
        guard !Task.isCancelled, requestKey == key else { return }
        publishTexts()
        isPreparingTexts = false
        releasePage()
    }

    /// Many small answers become few changes of the page.
    private func publishTextsSoon() {
        guard publishing == nil else { return }
        publishing = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            self?.publishTexts()
        }
    }

    private func publishTexts() {
        publishing?.cancel(); publishing = nil
        guard !unpublishedTexts.isEmpty else { return }
        texts.merge(unpublishedTexts) { first, _ in first }
        unpublishedTexts = [:]
    }

    private func holdPage() {
        isHoldingPage = true
        holdLimit?.cancel()
        holdLimit = Task { [weak self] in
            try? await Task.sleep(for: Self.longestHold)
            guard !Task.isCancelled else { return }
            self?.isHoldingPage = false
        }
    }

    private func releasePage() {
        holdLimit?.cancel(); holdLimit = nil
        if isHoldingPage { isHoldingPage = false }
    }

    func selectedGroupIDs(_ preferences: LibraryStudyLayoutPreferences) -> [String] {
        let available = Set(groups.map(\.id))
        return preferences.selectedGroupIDs?.filter(available.contains)
            ?? defaultGroupIDs
    }

    /// The five best-known commentaries on this text, or its first three.
    var defaultGroupIDs: [String] {
        let commentaries = groups.filter(\.isCommentary)
        let known = commentaries.filter { LibraryStudyCommentator.isDefault(rank: $0.rank) }.prefix(5)
        return (known.isEmpty ? commentaries.prefix(3) : known).map(\.id)
    }

    static func title(of source: LibraryRelatedSource) -> String {
        let names = LibraryPresentationPolicy.prefersHebrew()
            ? [source.heCollectiveTitle, source.collectiveTitle, source.heRef]
            : [source.collectiveTitle, source.heCollectiveTitle, source.displayRef]
        return LibraryStudyCommentator.shortTitle(names.compactMap { $0 }.first { !$0.isEmpty } ?? source.displayRef)
    }

    /// Where a commentary discusses this verse: at the verse itself, at an
    /// earlier one that covers it, or nowhere.
    func coverage(of locator: TextLocator?, groups: [String]) -> LibraryStudySourceBlock? {
        guard graph != nil, let id = presentationIndex?.coveringTarget(for: locator, groups: groups) else { return nil }
        return blocks.first { $0.id == id }
    }

    /// A tap on the text brings a pane that was scrolled by hand back to it.
    private(set) var followRequest = 0
    func requestFollow() { followRequest += 1 }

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
        guard isCurrent(reader), let locator = reader.studyLayoutPreferences.activeSourceLocator,
              blocks.contains(where: { $0.locator == locator }) else { return }
        reader.selectedSegmentLocator = locator
        if let anchor = nativeAnchors[locator.persistenceKey] { reader.otzariaSelectedLineAnchor = anchor }
        reader.needsScrollRestore = true
    }

    func retry() { requestKey = ""; repository.invalidate() }
}
#endif
