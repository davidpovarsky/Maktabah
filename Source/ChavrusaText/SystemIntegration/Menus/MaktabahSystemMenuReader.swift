#if os(iOS)
import UIKit

/// A menu is allowed to operate on the exact original selected reader only.
/// In particular, the original convenience activeTab's first-tab fallback is
/// intentionally not used to select a menu owner.
@MainActor
final class MaktabahSystemMenuReader {
    let source: MaktabahSystemMenuSource
    let tabID: UUID
    private weak var originalReader: ReaderViewModel?
    private weak var originalBook: BooksData?
    private weak var originalTOC: BookTOCViewModel?
    private let modeRevision: UInt64
    private let bookRevision: UInt64

    init?(source: MaktabahSystemMenuSource) {
        guard let manager = source.owner(), manager.currentMode == .viewer,
              source.isAvailable(destination: "native.library"),
              let id = manager.activeTabId,
              let modeRevision = manager.nativeModePresentationRevision,
              let bookRevision = manager.selectedBookPresentationRevision else { return nil }
        let matching = manager.openTabs.filter { $0.id == id }
        guard matching.count == 1, let tab = matching.first,
              manager.selectedBook === tab.book,
              tab.viewModel.currentBook === tab.book,
              tab.book.backendLocator?.backend == source.backend else { return nil }
        self.source = source; tabID = id; originalReader = tab.viewModel
        originalBook = tab.book; originalTOC = tab.viewModel.tocViewModel
        self.modeRevision = modeRevision; self.bookRevision = bookRevision
    }

    func reader(requireFocus: Bool = false) -> ReaderViewModel? {
        guard let manager = source.owner(requireFocus: requireFocus),
              manager.currentMode == .viewer, manager.activeTabId == tabID,
              manager.nativeModePresentationRevision == modeRevision,
              manager.selectedBookPresentationRevision == bookRevision,
              source.isAvailable(destination: "native.library"),
              let reader = originalReader, let book = originalBook,
              let toc = originalTOC, reader.currentBook === book,
              reader.tocViewModel === toc, manager.selectedBook === book else { return nil }
        let matches = manager.openTabs.filter { $0.id == tabID }
        guard matches.count == 1, matches[0].viewModel === reader, matches[0].book === book else { return nil }
        return reader
    }

    func node(at path: [Int], expected: TOCNode, structure: String) -> TOCNode? {
        guard let reader = reader(), !path.isEmpty,
              path.count <= MaktabahSystemMenuPage.maximumTreeDepth,
              reader.tocViewModel.selectedStructureID == structure,
              !reader.tocViewModel.isLoading, reader.tocViewModel.loadFailure == nil else { return nil }
        var siblings = reader.tocViewModel.tocNodes
        var value: TOCNode?
        for index in path {
            guard siblings.indices.contains(index) else { return nil }
            value = siblings[index]
            siblings = siblings[index].children
        }
        return value === expected ? value : nil
    }
}

/// A commentary belongs to the exact passage that supplied it, not merely to
/// the same tab. The original one-way observation also rejects A–B–A changes.
@MainActor
final class MaktabahSystemMenuPassage {
    let reader: MaktabahSystemMenuReader
    let locator: TextLocator
    private let observation: MaktabahNativeComponentSourceObservation
    private let request: ReaderContentRequestToken?
    private let originalResource: @MainActor () -> Bool

    init?(source: MaktabahSystemMenuSource) {
        guard let lease = MaktabahSystemMenuReader(source: source), let model = lease.reader(),
              let page = model.currentLocator, page.backend == source.backend else { return nil }
        if case .loading = model.state { return nil }
        let selected = model.studyLayoutPreferences.mode == .book
            ? (model.selectedSegmentLocator ?? model.searchHighlightFocusLocator)
            : (model.studyLayoutPreferences.activeSourceLocator ?? model.selectedSegmentLocator)
        if let selected, selected.backend != page.backend || selected.workKey != page.workKey { return nil }
        reader = lease; locator = selected ?? page
        request = model.contentLoadCoordinator.currentRequestToken()
        observation = MaktabahNativeComponentSourceObservation {
            _ = model.currentLocator; _ = model.currentContentId; _ = model.currentDestination
            _ = model.state; _ = model.contentText; _ = model.selectedSegmentLocator
            _ = model.searchHighlightFocusLocator; _ = model.studyLayoutPreferences
        }
        let bridge = OtzariaMaktabahBridge.shared
        let generation = bridge.generationSnapshot()
        let mode = bridge.currentReadingUnitMode.storageValue
        originalResource = {
            source.backend != .otzaria
                || (bridge.generationSnapshot() == generation && bridge.currentReadingUnitMode.storageValue == mode)
        }
    }

    func isCurrent() -> Bool {
        guard let model = reader.reader(), originalResource(),
              model.contentLoadCoordinator.currentRequestToken() == request else { return false }
        do { try observation.validate() } catch { return false }
        if case .loading = model.state { return false }
        return true
    }
}
#endif
