//
//  AnnotationViewModel.swift
//  Maktabah
//
//  Created by Ghoys Mawahib on 19/06/26.
//

import Combine
import Foundation
import OSLog
import SwiftUI

enum AnnotationSearchScope: Int, CaseIterable, Identifiable {
    case all = 0
    case book = 1
    case context = 2
    case note = 3
    case tag = 4

    var id: Int {
        rawValue
    }

    var title: String {
        switch self {
        case .all: String(localized: .Annotation.searchScopeAll)
        case .book: String(localized: .Annotation.searchScopeBook)
        case .context: String(localized: .Annotation.searchScopeContext)
        case .note: String(localized: .Annotation.searchScopeNote)
        case .tag: String(localized: .Annotation.searchScopeTag)
        }
    }
}

struct SwiftUIAnnotationNode: Identifiable {
    let id: String
    let title: String
    let kind: AnnotationNodeKind
    let annotation: Annotation?
    let bookTitle: String?
    var children: [SwiftUIAnnotationNode]?

    init(
        id: String,
        title: String,
        kind: AnnotationNodeKind,
        annotation: Annotation?,
        bookTitle: String? = nil,
        children: [SwiftUIAnnotationNode]? = nil
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.annotation = annotation
        self.bookTitle = bookTitle
        self.children = children
    }

    static func id(from node: AnnotationNode) -> String {
        if node.kind == .annotation, let ann = node.annotation, let annId = ann.id {
            return "ann-\(annId)"
        }
        if node.kind == .book, let bkId = node.bookId ?? node.children.first?.annotation?.bkId {
            return "group-book-\(bkId)"
        }
        return "group-\(node.kind)-\(node.title)"
    }

    /// Convert the core AppKit/Foundation AnnotationNode to SwiftUI identifiable node
    init(from node: AnnotationNode, parentId: String? = nil) {
        let baseId = SwiftUIAnnotationNode.id(from: node)
        id = (parentId != nil && node.kind == .annotation) ? "\(parentId!)-\(baseId)" : baseId
        title = node.title
        kind = node.kind
        annotation = node.annotation
        bookTitle = node.bookTitle
        let currentId = id
        children = node.children.isEmpty ? nil : node.children.map { SwiftUIAnnotationNode(from: $0, parentId: currentId) }
    }
}

@Observable
class AnnotationViewModel: ViewModelBase {
    #if os(iOS)
    @ObservationIgnored let nativeRoutingPublication = MaayanotNativeAnnotationListPublication()
    #endif
    var state: ViewModelState = .loading {
        willSet { nativeRoutingInputWillChange() }
    }

    private func nativeRoutingInputWillChange() {
        #if os(iOS)
        nativeRoutingPublication.willPublish()
        #endif
    }
    private func nativeRoutingBeginSearch() -> UUID? {
        #if os(iOS)
        return nativeRoutingPublication.beginOriginalSearch()
        #else
        return nil
        #endif
    }
    private func nativeRoutingFinishSearch(_ token: UUID?) {
        #if os(iOS)
        if let token { nativeRoutingPublication.finishOriginalSearch(token) }
        #endif
    }

    /// Cache untuk pencarian dan filter buku
    private var cachedFilteredNodes: [AnnotationNode]?

    /// Core AppKit/Foundation tree (Computed property)
    var filteredNodes: [AnnotationNode] {
        if let cached = cachedFilteredNodes {
            return cached
        }
        return AnnotationTreeBuilder.shared.withRootNode { $0?.children ?? [] }
    }

    /// SwiftUI tree
    var swiftUINodes: [SwiftUIAnnotationNode] {
        if let cached = cachedFilteredNodes {
            return cached.map { SwiftUIAnnotationNode(from: $0) }
        }
        let children = AnnotationTreeBuilder.shared.withRootNode { $0?.children ?? [] }
        return children.map { SwiftUIAnnotationNode(from: $0) }
    }

    private var searchTask: Task<Void, Never>?
    var searchText: String = "" {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != searchText else { return }
            searchTask?.cancel()
            let nativeSearch = nativeRoutingBeginSearch()
            searchTask = Task { [weak self] in
                defer { self?.nativeRoutingFinishSearch(nativeSearch) }
                try? await Task.sleep(for: .seconds(0.3))
                guard !Task.isCancelled else { return }
                self?.applyFilter()
            }
        }
    }

    var searchScope: AnnotationSearchScope = .all {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != searchScope else { return }
            if !searchText.isEmpty {
                applyFilter()
            }
        }
    }

    var groupingMode: AnnotationGroupingMode = UserDefaults.standard.selectedAnnGroupingMode {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != groupingMode else { return }
            state = .loading
            UserDefaults.standard.selectedAnnGroupingMode = groupingMode
            AnnotationTreeBuilder.shared.updateGroupingMode(groupingMode)
        }
    }

    var sortField: AnnotationSortField = UserDefaults.standard.selectedAnnSortField {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != sortField else { return }
            state = .loading
            UserDefaults.standard.selectedAnnSortField = sortField
            AnnotationTreeBuilder.shared.updateSorting(field: sortField, isAscending: sortAscending)
        }
    }

    var sortAscending: Bool = UserDefaults.standard.selectedAnnAscending {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != sortAscending else { return }
            state = .loading
            UserDefaults.standard.selectedAnnAscending = sortAscending
            AnnotationTreeBuilder.shared.updateSorting(field: sortField, isAscending: sortAscending)
        }
    }

    // MARK: - Tag Filtering

    var selectedTags: Set<String> = [] {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != selectedTags else { return }
            applyFilter()
        }
    }

    var tagFilterMode: TagFilterMode = .or {
        willSet { nativeRoutingInputWillChange() }
        didSet {
            guard oldValue != tagFilterMode else { return }
            if !selectedTags.isEmpty {
                applyFilter()
            }
        }
    }

    // MARK: - Book, Colour and Kind Filtering

    struct FilterOptions: Equatable {
        struct Book: Equatable { let id: Int; let title: String }
        var books: [Book] = []
        /// One entry per colour as the filter lists it (see `colorEntry(for:)`).
        var colors: [String] = []
        /// The stored colours behind each entry.
        var colorMembers: [String: Set<String>] = [:]
        var count = 0
    }

    /// The entry a stored colour is listed and filtered under. On iOS, colours that
    /// read as one plain name share an entry; elsewhere each stored colour is its own.
    nonisolated static func colorEntry(for hex: String) -> String {
        #if os(iOS)
        AnnotationColorName.listedHex(for: hex.uppercased())
        #else
        hex.uppercased()
        #endif
    }

    var selectedBookId: Int? {
        willSet { nativeRoutingInputWillChange() }
        didSet { if oldValue != selectedBookId { applyFilter() } }
    }

    var selectedColorHex: String? {
        willSet { nativeRoutingInputWillChange() }
        didSet { if oldValue != selectedColorHex { applyFilter() } }
    }

    var kindFilter: AnnotationKindFilter = .all {
        willSet { nativeRoutingInputWillChange() }
        didSet { if oldValue != kindFilter { applyFilter() } }
    }

    private var hasPropertyFilter: Bool {
        selectedBookId != nil || selectedColorHex != nil || kindFilter != .all
    }

    /// Chips and menus only; the search text has its own field.
    var hasActiveFilters: Bool { hasPropertyFilter || !selectedTags.isEmpty }

    var isFiltered: Bool { hasActiveFilters || !searchText.isEmpty }

    func clearFilters() {
        selectedBookId = nil
        selectedColorHex = nil
        kindFilter = .all
        selectedTags = []
    }

    /// What the saved annotations can be filtered by, before any filter.
    var filterOptions: FilterOptions {
        AnnotationTreeBuilder.shared.withRootNode { root in
            var options = FilterOptions()
            var ids = Set<Int64>(), books = Set<Int>(), colors = Set<String>()
            for group in root?.children ?? [] {
                for node in group.children {
                    // One annotation appears once under each of its tags.
                    guard let ann = node.annotation, let id = ann.id, ids.insert(id).inserted else { continue }
                    if books.insert(ann.bkId).inserted {
                        let title = group.kind == .book ? group.title : node.bookTitle ?? ann.resolvedBookTitle
                        options.books.append(.init(id: ann.bkId, title: title))
                    }
                    let stored = ann.colorHex.uppercased()
                    if colors.insert(stored).inserted {
                        let entry = Self.colorEntry(for: stored)
                        if options.colorMembers[entry] == nil { options.colors.append(entry) }
                        options.colorMembers[entry, default: []].insert(stored)
                    }
                }
            }
            options.count = ids.count
            options.books.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            options.colors.sort()
            return options
        }
    }

    /// All unique tag names from annotation store
    var allTags: [String] {
        AnnotationStore.shared.allTagNames()
    }

    /// Tags that are relevant based on current filter mode and selections.
    /// In AND mode with active selections, only tags that co-occur in the matching annotations are returned.
    var availableTags: [String] {
        availableTags(for: selectedTags)
    }

    func availableTags(for tags: Set<String>) -> [String] {
        AnnotationTreeBuilder.shared.withRootNode { root in
            guard let root else {
                return allTags
            }
            return AnnotationTreeFilter.availableTags(
                for: tags,
                in: root.children,
                allTags: allTags,
                mode: tagFilterMode
            )
        }
    }

    var onTagsChanged: (@MainActor ([String]) -> Void)?

    // MARK: - Update Callbacks

    /// Controller implements these to apply changes
    var onIncrementalUpdate: (@MainActor (AnnotationTreeDiff) -> Void)? {
        didSet {
            flushBufferedDiffs()
        }
    }

    var onTreeUpdate: (@MainActor ([AnnotationNode], AnnotationGroupingMode) -> Void)?

    private var bufferedDiffs: [AnnotationTreeDiff] = []
    private var diffObserver: AnyCancellable?

    override init() {
        super.init()

        // Not `for await ... in diffPublisher.values`: that drops what is sent while the loop is busy, and a
        // sync sends "updated" and "added" back to back, so the added notes were missing until a relaunch.
        diffObserver = AnnotationTreeBuilder.shared.diffPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] diff in
                MainActor.assumeIsolated { self?.handleTreeDiff(diff) }
            }

        if AnnotationTreeBuilder.shared.currentRootNode() != nil {
            reloadFromTree()
            state = .loaded
        }
    }

    func handleTreeDiff(_ diff: AnnotationTreeDiff?) {
        nativeRoutingInputWillChange()
        guard let diff else {
            reloadFromTree()
            onTreeUpdate?(filteredNodes, groupingMode)
            state = .loaded
            return
        }

        onTagsChanged?(availableTags)

        if isFiltered {
            applyFilter()
            return
        }

        // Check if annotation belongs to a missing book (for single-item diffs)
        if UserDefaults.standard.hideMissingBookAnnotations, diff.bookAdditionDiff == nil, diff.bookDeletionDiff == nil, diff.updatedAnnotations.isEmpty {
            let targetAnn = diff.annotation ?? diff.annotationId.flatMap { AnnotationStore.shared.loadAnnotationById($0) }
            if let bkId = targetAnn?.bkId, LibraryCatalogStore.shared.getBook([bkId]).isEmpty {
                return
            }
        }

        if let callback = onIncrementalUpdate {
            callback(diff)
        } else {
            bufferedDiffs.append(diff)
        }
    }

    private func flushBufferedDiffs() {
        guard let callback = onIncrementalUpdate else { return }
        if !bufferedDiffs.isEmpty { nativeRoutingInputWillChange() }
        for diff in bufferedDiffs {
            callback(diff)
        }
        bufferedDiffs.removeAll()
    }

    func loadAnnotations() async {
        nativeRoutingInputWillChange()
        AnnotationTreeBuilder.shared.updateGroupingMode(groupingMode)
        AnnotationTreeBuilder.shared.updateSorting(field: sortField, isAscending: sortAscending)
        reloadFromTree()
    }

    func applyFilter() {
        nativeRoutingInputWillChange()
        reloadFromTree()
        onTreeUpdate?(filteredNodes, groupingMode)
    }

    func renameTag(from oldName: String, to newName: String) throws {
        try AnnotationStore.shared.renameTag(from: oldName, to: newName)
        if let match = selectedTags.first(where: { $0.caseInsensitiveCompare(oldName) == .orderedSame }) {
            var updated = selectedTags
            updated.remove(match)
            updated.insert(newName)
            selectedTags = updated
        }
    }

    func deleteTag(named tagName: String) throws {
        try AnnotationStore.shared.deleteTag(named: tagName)
        if let match = selectedTags.first(where: { $0.caseInsensitiveCompare(tagName) == .orderedSame }) {
            selectedTags.remove(match)
        }
    }

    private func reloadFromTree() {
        let hasRoot = AnnotationTreeBuilder.shared.withRootNode { $0 != nil }
        guard hasRoot else { return }

        let currentAllTags = Set(allTags)
        let validSelected = selectedTags.filter { currentAllTags.contains($0) }
        if validSelected != selectedTags {
            selectedTags = validSelected
            return
        }

        // A filter whose last annotation is gone would hide everything.
        if selectedBookId != nil || selectedColorHex != nil {
            let options = filterOptions
            if let id = selectedBookId, !options.books.contains(where: { $0.id == id }) {
                selectedBookId = nil
                return
            }
            if let color = selectedColorHex, !options.colors.contains(color) {
                selectedColorHex = nil
                return
            }
        }
        let selectedColors = selectedColorHex.flatMap { filterOptions.colorMembers[$0] } ?? []

        if isFiltered {
            let coreNodes = AnnotationTreeBuilder.shared.withRootNode { $0?.children }
            if var coreNodes {
                if hasPropertyFilter {
                    let (book, color, kind) = (selectedBookId, selectedColorHex, kindFilter)
                    coreNodes = AnnotationTreeFilter.filter(coreNodes) { ann in
                        (book == nil || ann.bkId == book)
                            && (color == nil || selectedColors.contains(ann.colorHex.uppercased()))
                            && kind.includes(ann)
                    }
                }
                cachedFilteredNodes = AnnotationTreeFilter.filter(
                    nodes: coreNodes,
                    selectedTags: selectedTags,
                    tagFilterMode: tagFilterMode,
                    searchText: searchText,
                    searchScope: searchScope
                )
            } else {
                cachedFilteredNodes = nil
            }
        } else {
            cachedFilteredNodes = nil
        }

        let currentTags = availableTags
        onTagsChanged?(currentTags)
    }

    func deleteAnnotation(id: Int64) {
        deleteAnnotations(ids: [id])
    }

    func deleteAnnotations(ids: [Int64]) {
        guard !ids.isEmpty else { return }
        do {
            try AnnotationStore.shared.deleteAnnotations(ids: ids)
        } catch {
            Logger.annotations.error("Failed to delete annotations: \(error.localizedDescription, privacy: .public)")
        }
    }

    func toggleTagSelection(_ tag: String) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    func toggleTagFilterMode() {
        tagFilterMode = tagFilterMode == .or ? .and : .or
    }
}

extension UserDefaults {
    @objc dynamic var hideMissingBookAnnotations: Bool {
        get { bool(forKey: "hideMissingBookAnnotations") }
        set { set(newValue, forKey: "hideMissingBookAnnotations") }
    }
}
