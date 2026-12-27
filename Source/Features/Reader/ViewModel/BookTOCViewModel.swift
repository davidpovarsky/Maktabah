//
//  BookTOCViewModel.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 18/06/26.
//

import Foundation
import Observation
import OSLog
import SwiftUI

struct TOCRange {
    let start: Int
    let end: Int
    let node: TOCNode
}

@Observable @MainActor
class BookTOCViewModel {
    enum LoadFailure: Equatable {
        case unavailableOffline
        case corruptData
        case backend

        var message: String {
            switch self {
            case .unavailableOffline: String(localized: "The table of contents is unavailable offline.")
            case .corruptData: String(localized: "The downloaded table of contents is damaged.")
            case .backend: String(localized: "The table of contents could not be loaded.")
            }
        }
    }

    private let tocLoader: TOCLoaderRefCount

    enum TOCLoadingStatus: Equatable {
        case idle
        case loading
        case loaded
        case failed(LoadFailure)
    }

    // State
    var tocNodes: [TOCNode] = []
    var navigationStructures: [LibraryNavigationStructure] = []
    var selectedStructureID: String = ""
    var loadFailure: LoadFailure?
    var isLoading: Bool = false
    var loadingStatus: TOCLoadingStatus = .idle
    private(set) var tocRanges: [TOCRange] = []
    private var nodeIdCache: [Int: TOCNode] = [:]

    // Callbacks
    var onTOCLoadingStateChanged: ((Bool) -> Void)?
    var onTOCLoaded: (([TOCNode]) -> Void)?
    var onStructureChanged: (([LibraryNavigationItem]) -> Void)?

    private var loadingTask: Task<Void, Never>?
    private var loadGeneration: UInt64 = 0

    private struct BackendSource: Equatable {
        let locator: TextLocator
        let activeBackend: BackendID
        let generation: UInt64
    }
    @ObservationIgnored private weak var sourceBook: BooksData?
    private var backendSource: BackendSource?

    private struct RestoredStructureSelection {
        let id = UUID()
        let locator: TextLocator
        let selection: ReaderTOCStructureSelection
    }
    @ObservationIgnored private weak var restorationBook: BooksData?
    private var pendingRestoration: RestoredStructureSelection?

    /// Seed only an explicit durable restore, before its first automatic load.
    /// Group hydration may precede the target backend's commit; the existing
    /// load generation and provider response still authorize publication.
    func prepareRestoredStructureSelection(_ selection: ReaderTOCStructureSelection?, for book: BooksData) {
        guard let locator = book.backendLocator, let selection = selection?.normalized(for: locator) else {
            restorationBook = nil
            pendingRestoration = nil
            return
        }
        restorationBook = book
        pendingRestoration = .init(locator: locator, selection: selection)
    }

    /// Ordinary section navigation keeps this owner's selected structure and
    /// original node identities. Retry/reload still uses loadTOC directly.
    func ensureTOC(book: BooksData) {
        if isCurrentBackendTOC(for: book) {
            if loadingStatus == .loaded || (loadingStatus == .loading && isLoading) { return }
        }
        loadTOC(book: book)
    }

    private func isCurrentBackendSource(for book: BooksData) -> Bool {
        guard sourceBook === book, let locator = book.backendLocator else { return false }
        return backendSource == BackendSource(locator: locator,
            activeBackend: BackendCoordinator.shared.activeBackendID,
            generation: BackendCoordinator.shared.generation)
    }

    func isCurrentBackendTOC(for book: BooksData) -> Bool {
        book.backendLocator?.backend == BackendCoordinator.shared.activeBackendID
            && isCurrentBackendSource(for: book)
    }

    func hasCurrentNavigationStructure(for book: BooksData) -> Bool {
        isCurrentBackendTOC(for: book) && loadingStatus == .loaded
            && navigationStructures.contains { $0.id == selectedStructureID }
    }

    init(connFactory: @escaping @Sendable () -> BookConnection) {
        tocLoader = TOCLoaderRefCount(connFactory: connFactory)
    }

    func loadTOC(book: BooksData) {
        let restoredStructure: RestoredStructureSelection?
        if restorationBook === book, pendingRestoration?.locator == book.backendLocator {
            restoredStructure = pendingRestoration
        } else {
            restoredStructure = nil
            restorationBook = nil
            pendingRestoration = nil
        }
        loadingTask?.cancel()
        loadGeneration &+= 1
        let generation = loadGeneration
        sourceBook = book
        backendSource = book.backendLocator.map {
            BackendSource(locator: $0, activeBackend: BackendCoordinator.shared.activeBackendID,
                generation: BackendCoordinator.shared.generation)
        }
        loadFailure = nil
        isLoading = true
        loadingStatus = .loading
        tocNodes = []
        tocRanges = []
        nodeIdCache = [:]
        navigationStructures = []
        selectedStructureID = ""

        if let locator = book.backendLocator {
            loadingTask = Task { @MainActor [weak self] in
                guard let self, !Task.isCancelled, self.loadGeneration == generation else { return }
                self.onTOCLoadingStateChanged?(true)
                defer { self.finishLoading(generation: generation) }
                guard self.isCurrentBackendSource(for: book) else { return }
                do {
                    let work = LibraryWork(
                        locator: locator,
                        title: locator.workKey,
                        heTitle: book.book,
                        categories: [],
                        description: nil
                    )
                    let structures = try await BackendCoordinator.shared.navigationStructures(for: work)
                    try Task.checkCancellation()
                    guard self.loadGeneration == generation,
                          self.isCurrentBackendSource(for: book) else { return }
                    self.navigationStructures = structures
                    let activeStructure = structures.first { $0.id == restoredStructure?.selection.structureID } ?? structures.first
                    self.selectedStructureID = activeStructure?.id ?? ""
                    let nodes: [LibraryTOCNode]
                    if let activeNodes = activeStructure?.nodes {
                        nodes = activeNodes
                    } else {
                        nodes = try await BackendCoordinator.shared.tableOfContents(for: work)
                    }
                    try Task.checkCancellation()
                    guard self.loadGeneration == generation,
                          self.isCurrentBackendSource(for: book) else { return }
                    func convert(_ item: LibraryTOCNode, level: Int) throws -> TOCNode {
                        let id = try LegacyIdentityRegistry.shared.id(for: item.locator)
                        let node = TOCNode(backendTitle: item.title, level: level, sub: 0, id: id)
                        node.backendLocator = item.locator
                        node.children = try item.children.map { try convert($0, level: level + 1) }
                        return node
                    }
                    let tree = try nodes.map { try convert($0, level: 1) }
                    if let restoredStructure, self.pendingRestoration?.id == restoredStructure.id {
                        self.restorationBook = nil
                        self.pendingRestoration = nil
                    }
                    self.tocNodes = tree
                    self.loadingStatus = .loaded
                    let allNodes = Self.flattenNodes(tree)
                    self.tocRanges = allNodes.map { TOCRange(start: $0.id, end: $0.id, node: $0) }
                    self.nodeIdCache = Self.buildNodeIdCache(allNodes)
                    let items = self.flatNavigationItems(for: self.selectedStructureID)
                    if activeStructure != nil {
                        self.onStructureChanged?(items)
                    }
                    self.onTOCLoaded?(tree)
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, self.loadGeneration == generation,
                          self.isCurrentBackendSource(for: book) else { return }
                    let failure: LoadFailure
                    if case LibraryBackendError.unavailableOffline = error {
                        failure = .unavailableOffline
                    } else if case LibraryBackendError.corruptData(_) = error {
                        failure = .corruptData
                    } else {
                        failure = .backend
                    }
                    self.loadFailure = failure
                    self.loadingStatus = .failed(failure)
                    Logger.reader.error("Failed to load backend TOC: \(error.localizedDescription, privacy: .public)")
                }
            }
            return
        }

        loadingTask = Task { [weak self] in
            guard let self, !Task.isCancelled, self.loadGeneration == generation else { return }
            self.onTOCLoadingStateChanged?(true)

            let loader = self.tocLoader
            let taskHandle = await loader.acquire(book: book)
            defer {
                self.finishLoading(generation: generation)
                Task { await loader.release(bookId: book.id) }
            }

            do {
                let tree = try await taskHandle.value
                guard !Task.isCancelled, self.loadGeneration == generation else { return }

                // Heavy calculation in background detached task
                let (ranges, cache) = await Task.detached {
                    let allNodes = Self.flattenNodes(tree)
                    let ranges = Self.buildRanges(from: allNodes)
                    let cache = Self.buildNodeIdCache(allNodes)
                    return (ranges, cache)
                }.value

                guard !Task.isCancelled, self.loadGeneration == generation else { return }

                // Update UI back on MainActor
                self.tocNodes = tree
                self.tocRanges = ranges
                self.nodeIdCache = cache
                self.loadingStatus = .loaded
                self.onTOCLoaded?(tree)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.loadGeneration == generation else { return }
                self.loadFailure = .backend
                self.loadingStatus = .failed(.backend)
                Logger.reader.error("Failed to load TOC: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// A cancelled earlier request must not finish a newer book or retry.
    private func finishLoading(generation: UInt64) {
        guard loadGeneration == generation else { return }
        loadingTask = nil
        isLoading = false
        onTOCLoadingStateChanged?(false)
    }

    func selectStructure(id: String) {
        guard selectedStructureID != id,
              let structure = navigationStructures.first(where: { $0.id == id }) else { return }
        func convert(_ item: LibraryTOCNode, level: Int) throws -> TOCNode {
            let id = try LegacyIdentityRegistry.shared.id(for: item.locator)
            let node = TOCNode(backendTitle: item.title, level: level, sub: 0, id: id)
            node.backendLocator = item.locator
            node.children = try item.children.map { try convert($0, level: level + 1) }
            return node
        }
        let tree: [TOCNode]
        do { tree = try structure.nodes.map { try convert($0, level: 1) } }
        catch {
            loadFailure = .backend; loadingStatus = .failed(.backend)
            Logger.reader.error("Failed to select TOC: \(error.localizedDescription, privacy: .public)")
            return
        }
        selectedStructureID = id
        tocNodes = tree
        let allNodes = Self.flattenNodes(tree)
        tocRanges = allNodes.map { TOCRange(start: $0.id, end: $0.id, node: $0) }
        nodeIdCache = Self.buildNodeIdCache(allNodes)
        let items = flatNavigationItems(for: id)
        loadFailure = nil
        loadingStatus = .loaded
        onStructureChanged?(items)
    }

    /// The whole place of an item, such as "פרק י״ב, סעיף ט׳". Its own title counts inside its chapter only, so the
    /// slider's ends read "חלק א׳" and "חלק ג׳", of two different chapters.
    func placeTitle(for item: LibraryNavigationItem) -> String {
        func path(in nodes: [LibraryTOCNode]) -> [String]? {
            for node in nodes {
                if node.children.isEmpty {
                    if node.locator == item.locator, node.title == item.title { return [node.title] }
                } else if let rest = path(in: node.children) {
                    return [node.title] + rest
                }
            }
            return nil
        }
        guard let titles = navigationStructures.lazy.compactMap({ path(in: $0.nodes) }).first else { return item.title }
        return titles.joined(separator: titles.allSatisfy { Int($0) != nil } ? ":" : ", ")
    }

    func flatNavigationItems(for structureID: String) -> [LibraryNavigationItem] {
        guard let structure = navigationStructures.first(where: { $0.id == structureID }) else { return [] }
        var items: [LibraryNavigationItem] = []
        func collectLeaves(_ nodes: [LibraryTOCNode]) {
            for node in nodes {
                if node.children.isEmpty {
                    items.append(LibraryNavigationItem(
                        locator: node.locator,
                        title: node.title,
                        index: items.count
                    ))
                } else {
                    collectLeaves(node.children)
                }
            }
        }
        collectLeaves(structure.nodes)
        return items
    }

    private nonisolated static func flattenNodes(_ roots: [TOCNode]) -> [TOCNode] {
        var result: [TOCNode] = []
        func traverse(_ node: TOCNode) {
            result.append(node)
            for child in node.children {
                traverse(child)
            }
        }
        for r in roots {
            traverse(r)
        }
        return result
    }

    private nonisolated static func buildRanges(from nodes: [TOCNode]) -> [TOCRange] {
        nodes.enumerated().map { i, node in
            let end = nodes[(i + 1)...].first(where: { $0.id > node.id }).map { $0.id - 1 } ?? .max
            return TOCRange(start: node.id, end: end, node: node)
        }
    }

    // MARK: - Search / Find Path

    func findNode(forContentId contentId: Int) -> TOCNode? {
        let matches = tocRanges.filter { contentId >= $0.start && contentId <= $0.end }
        return matches.min(by: {
            let r0 = $0.end - $0.start
            let r1 = $1.end - $1.start
            if r0 != r1 {
                return r0 < r1
            }
            return $0.node.level > $1.node.level
        })?.node
    }

    func findNodeById(_ id: Int) -> TOCNode? {
        nodeIdCache[id]
    }

    func findNode(for locator: TextLocator) -> TOCNode? {
        let allNodes = Self.flattenNodes(tocNodes)
        return allNodes.first { $0.backendLocator == locator }
    }

    func findMatchingNode(for locator: TextLocator) -> TOCNode? {
        let allNodes = Self.flattenNodes(tocNodes)
        let flattened = allNodes.map { FlattenedTOCItem(id: $0.id, title: $0.bab, level: $0.level, locator: $0.backendLocator) }
        guard let matchingID = TOCReadingLocationTracker.findMatchingNodeID(for: locator, in: flattened) else {
            return nil
        }
        return findNodeById(matchingID)
    }

    /// Mencari path lengkap dari root ke node terdalam yang mencakup contentId.
    /// Menggunakan tocRanges lalu pathToNode untuk full path.
    func deepestPath(forContentId contentId: Int) -> [TOCNode]? {
        guard let deepest = findNode(forContentId: contentId) else {
            return nil
        }
        return pathToNode(deepest)
    }

    func pathToNode(_ target: TOCNode) -> [TOCNode]? {
        for root in tocNodes {
            if let p = findPath(root, target) { return p }
        }
        return nil
    }

    private func findPath(_ current: TOCNode, _ target: TOCNode) -> [TOCNode]? {
        if current === target { return [current] }
        for child in current.children {
            if let p = findPath(child, target) {
                return [current] + p
            }
        }
        return nil
    }

    /// Build the id→node lookup safely. Two TOC nodes may legitimately share
    /// the same navigation-target locator (hence the same surrogate ID from
    /// LegacyIdentityRegistry). When duplicates exist, keep the deepest-level
    /// node so `findNodeById` returns the most specific entry.
    nonisolated private static func buildNodeIdCache(_ nodes: [TOCNode]) -> [Int: TOCNode] {
        var cache: [Int: TOCNode] = [:]
        cache.reserveCapacity(nodes.count)
        for node in nodes {
            if let existing = cache[node.id] {
                // Keep the deeper (more specific) node.
                if node.level > existing.level {
                    cache[node.id] = node
                }
            } else {
                cache[node.id] = node
            }
        }
        return cache
    }

    func setTOCData(nodes: [TOCNode], ranges: [TOCRange]? = nil) {
        tocNodes = nodes
        if let ranges {
            tocRanges = ranges
        } else {
            let allNodes = Self.flattenNodes(nodes)
            tocRanges = Self.buildRanges(from: allNodes)
        }
        self.nodeIdCache = Self.buildNodeIdCache(self.tocRanges.map { $0.node })
    }

    func cleanUp() {
        sourceBook = nil
        backendSource = nil
        restorationBook = nil
        pendingRestoration = nil
        loadGeneration &+= 1
        loadingTask?.cancel()
        loadingTask = nil
        tocNodes.removeAll()
        tocRanges.removeAll()
        nodeIdCache.removeAll()
        navigationStructures.removeAll()
        selectedStructureID = ""
        loadFailure = nil
        loadingStatus = .idle
        if isLoading {
            isLoading = false
            onTOCLoadingStateChanged?(false)
        }
    }

    // No deinit that needs the main thread: the last reference can go away on any thread. A running load keeps this
    // object alive, and one that has not begun holds it weakly and ends by itself, so nothing is left to stop.
}
