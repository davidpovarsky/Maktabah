#if os(iOS)
import SwiftUI
import UIKit
import OtzariaUIRouting
import ChavrusaUIRoutingHost

// MARK: - Retained original Library occurrence navigation

extension iOSLibraryViewController {
    struct NativeRoutingRow {
        let item: LibraryItem
        let identity: LibraryTreeItemIdentifier
        let ancestors: [LibraryItem]
        let kind: NativeLibrarySelectionIntentService.Kind
        let title: String
    }

    func nativeRoutingAttach(binding: MaktabahNativeLibrarySelectionBinding?,
                             queryBinding: MaktabahNativeLibraryQueryBinding? = nil, owner: UUID,
                             blocked: @escaping @MainActor () -> Bool) {
        guard let binding, let model = viewModel else { nativeRoutingDetach(); return }
        if nativeRoutingBinding !== binding || nativeRoutingQueryBinding !== queryBinding || nativeRoutingOwner != owner {
            nativeRoutingDetach()
            nativeRoutingBinding = binding; nativeRoutingQueryBinding = queryBinding; nativeRoutingOwner = owner
        }
        binding.attach(controller: self, model: model, owner: owner, blocked: blocked)
        guard nativeRoutingBinding === binding, nativeRoutingQueryBinding === queryBinding, nativeRoutingOwner == owner else { return }
        queryBinding?.attach(controller: self, model: model, owner: owner, blocked: blocked)
        nativeRoutingPublishLayout()
    }

    func nativeRoutingDetach() {
        let previous = nativeRoutingBinding, owner = nativeRoutingOwner
        let previousQuery = nativeRoutingQueryBinding
        let coverage = nativeRoutingBookInfoCoverage
        nativeRoutingBookInfoCoverage = nil
        coverage?.retire()
        libraryNativePublication.willPublish()
        nativeRoutingBinding = nil; nativeRoutingQueryBinding = nil; nativeRoutingOwner = nil
        nativeRoutingLastLayout = nil; nativeRoutingRevealID = nil
        if let owner {
            previous?.detach(controller: self, owner: owner)
            previousQuery?.detach(controller: self, owner: owner)
        }
    }

    func nativeRoutingArmOriginalBookInformationCoverage(
        _ coverage: MaktabahNativeOriginalBookInformationCoverage, owner: UUID
    ) -> Bool {
        guard nativeRoutingOwner == owner, nativeRoutingBinding != nil,
              nativeRoutingBookInfoCoverage == nil,
              coverage.bookWitness(controller: self, owner: owner) != nil else { return false }
        nativeRoutingBookInfoCoverage = coverage
        return true
    }

    func nativeRoutingDisarmOriginalBookInformationCoverage(
        _ coverage: MaktabahNativeOriginalBookInformationCoverage
    ) {
        if nativeRoutingBookInfoCoverage === coverage { nativeRoutingBookInfoCoverage = nil }
    }

    var nativeRoutingHasPublishedSource: Bool {
        guard let model = viewModel, isViewLoaded, dataSource != nil, collectionView != nil,
              model.state == .loaded, !model.isSelectionMode, !model.isBulkDownloading,
              !model.nativeRoutingPublication.searchPending, lastSnapshotError == nil,
              libraryNativePublication.hasApplied(model.nativeRoutingPublication,
                                                  categories: model.displayedCategories) else { return false }
        return dataSource.snapshot().sectionIdentifiers == [0]
    }

    /// The default suggestions are the ORIGINAL visible rows. A textual query
    /// searches actual section-snapshot occurrences, including collapsed rows.
    /// Too many matches are an explicit ambiguity, never an automatic choice.
    func nativeRoutingRows(matching query: String?) throws -> [NativeRoutingRow] {
        guard nativeRoutingHasPublishedSource else { throw nativeRoutingStale() }
        let snapshot = dataSource.snapshot(for: 0)
        guard snapshot.items.count <= 100_000 else {
            throw UIRouteError(.unavailable, "native_library_snapshot_limit")
        }
        let items: [LibraryItem]
        if let query, !query.isEmpty {
            var matches: [LibraryItem] = []
            for item in snapshot.items {
                guard Self.nativeRoutingIdentity(item) != nil else { continue }
                if Self.nativeRoutingTitle(item).localizedCaseInsensitiveContains(query) {
                    guard matches.count < 64 else {
                        throw UIRouteError(.needsDisambiguation, "native_library_query_ambiguous")
                    }
                    matches.append(item)
                }
            }
            items = matches
        } else {
            items = collectionView.indexPathsForVisibleItems.sorted {
                $0.section == $1.section ? $0.item < $1.item : $0.section < $1.section
            }.prefix(32).compactMap { dataSource.itemIdentifier(for: $0) }
        }
        return try items.compactMap { item in
            guard Self.nativeRoutingIdentity(item) != nil else { return nil }
            return try nativeRoutingRow(item, snapshot: snapshot)
        }
    }

    private func nativeRoutingRow(_ item: LibraryItem,
                                  snapshot: NSDiffableDataSourceSectionSnapshot<LibraryItem>) throws -> NativeRoutingRow {
        guard let identity = Self.nativeRoutingIdentity(item), !identity.path.isEmpty,
              identity.path.count <= 64, snapshot.items.filter({ $0 == item }).count == 1 else {
            throw nativeRoutingStale()
        }
        var ancestors: [LibraryItem] = [], child = item
        var seen: Set<LibraryTreeItemIdentifier> = [identity]
        while let parent = snapshot.parent(of: child) {
            guard case let .category(parentID, _) = parent, ancestors.count < 63,
                  seen.insert(parentID).inserted,
                  let childID = Self.nativeRoutingIdentity(child),
                  Array(childID.path.dropLast()) == parentID.path else { throw nativeRoutingStale() }
            ancestors.append(parent); child = parent
        }
        guard ancestors.count + 1 == identity.path.count,
              Self.nativeRoutingSameItem(item, item),
              ancestors.allSatisfy({ Self.nativeRoutingSameItem($0, $0) }) else { throw nativeRoutingStale() }
        let kind: NativeLibrarySelectionIntentService.Kind
        switch item {
        case .category: kind = .category
        case .book: kind = .book
        case .loadMore: throw nativeRoutingStale()
        }
        return NativeRoutingRow(item: item, identity: identity, ancestors: Array(ancestors.reversed()),
                                kind: kind, title: Self.nativeRoutingTitle(item))
    }

    func nativeRoutingMatches(_ row: NativeRoutingRow) -> Bool {
        guard nativeRoutingHasPublishedSource else { return false }
        let snapshot = dataSource.snapshot(for: 0)
        let matches = snapshot.items.filter { Self.nativeRoutingIdentity($0) == row.identity }
        guard matches.count == 1, let item = matches.first,
              let current = try? nativeRoutingRow(item, snapshot: snapshot),
              current.kind == row.kind, current.title.utf8.elementsEqual(row.title.utf8),
              Self.nativeRoutingSameItem(current.item, row.item),
              current.ancestors.count == row.ancestors.count else { return false }
        return zip(current.ancestors, row.ancestors).allSatisfy { Self.nativeRoutingSameItem($0.0, $0.1) }
    }

    /// All effects occur in the ONE original canonical apply. Layout observation
    /// after return is read-only; it cannot retry a setter or issue a new grant.
    func nativeRoutingReveal(_ row: NativeRoutingRow,
                             validate: @escaping @MainActor () throws -> Void) throws {
        libraryNativePublication.originalBookSourceWillChange()
        guard nativeRoutingRevealID == nil else { throw nativeRoutingStale() }
        let revealID = UUID(); nativeRoutingRevealID = revealID
        defer { if nativeRoutingRevealID == revealID { nativeRoutingRevealID = nil } }
        var expected = expandedCategories
        var expanding: LibraryTreeItemIdentifier?
        func requireCurrent() throws {
            try validate()
            let afterExpansion = expanding.map { expected.union([$0]) } ?? expected
            guard nativeRoutingRevealID == revealID, nativeRoutingMatches(row),
                  expandedCategories == expected || expandedCategories == afterExpansion else {
                throw nativeRoutingStale()
            }
            try validate()
            guard nativeRoutingRevealID == revealID else { throw nativeRoutingStale() }
        }
        try requireCurrent()
        var categories = row.ancestors
        if case .category = row.item { categories.append(row.item) }
        for item in categories {
            guard case let .category(identity, _) = item else { throw nativeRoutingStale() }
            if !expected.contains(identity) {
                expanding = identity
                let permit = MaktabahNativeLibraryExpansionPermit(controller: self, item: identity,
                    validate: requireCurrent)
                defer { permit.retire() }
                try nativeRoutingExpandCategory(item, permit: permit)
                expected.insert(identity); expanding = nil
                try requireCurrent()
                guard dataSource.snapshot(for: 0).isExpanded(item) else { throw nativeRoutingStale() }
                try requireCurrent()
            }
        }
        collectionView.layoutIfNeeded()
        try requireCurrent()
        guard let indexPath = dataSource.indexPath(for: row.item),
              let current = dataSource.itemIdentifier(for: indexPath),
              Self.nativeRoutingSameItem(current, row.item) else { throw nativeRoutingStale() }
        try requireCurrent()
        collectionView.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
        try requireCurrent()
        collectionView.selectItem(at: indexPath, animated: false, scrollPosition: [])
        try requireCurrent()
        collectionView.layoutIfNeeded()
        try requireCurrent()
    }

    func nativeRoutingSelectedCell(_ row: NativeRoutingRow) -> UICollectionViewCell? {
        guard nativeRoutingMatches(row), let indexPath = dataSource.indexPath(for: row.item),
              let current = dataSource.itemIdentifier(for: indexPath), Self.nativeRoutingSameItem(current, row.item),
              collectionView.indexPathsForSelectedItems == [indexPath],
              let cell = collectionView.cellForItem(at: indexPath), cell.isSelected,
              let config = cell.contentConfiguration as? ListContentConfiguration,
              config.text.utf8.elementsEqual(row.identity.path.last!.title.utf8) else { return nil }
        let snapshot = dataSource.snapshot(for: 0)
        guard row.ancestors.allSatisfy({ snapshot.isExpanded($0) }),
              row.ancestors.allSatisfy({ Self.nativeRoutingIdentity($0).map(expandedCategories.contains) == true }) else {
            return nil
        }
        if case .category = row.item {
            guard config.root, config.isExpanded, expandedCategories.contains(row.identity),
                  snapshot.isExpanded(row.item) else { return nil }
        } else if config.root { return nil }
        return cell
    }

    func nativeRoutingPublishLayout() {
        guard let binding = nativeRoutingBinding, let owner = nativeRoutingOwner else { return }
        let original = viewIfLoaded
        let visible = collectionView?.visibleCells.sorted { ObjectIdentifier($0).hashValue < ObjectIdentifier($1).hashValue }
            .map { "\(ObjectIdentifier($0)):\($0.frame):\($0.isSelected)" }.joined(separator: "|") ?? ""
        let signature = "\(String(describing: original?.window.map(ObjectIdentifier.init)))|\(String(describing: original?.frame))|\(visible)|\(isBeingDismissed)|\(isMovingFromParent)"
        guard signature != nativeRoutingLastLayout else { return }
        nativeRoutingLastLayout = signature
        binding.hostLayoutChanged(controller: self, owner: owner)
        nativeRoutingQueryBinding?.hostLayoutChanged(controller: self, owner: owner)
    }

    private static func nativeRoutingIdentity(_ item: LibraryItem) -> LibraryTreeItemIdentifier? {
        switch item {
        case .category(let identity, _), .book(let identity, _): identity
        case .loadMore: nil
        }
    }
    private static func nativeRoutingTitle(_ item: LibraryItem) -> String {
        guard let identity = nativeRoutingIdentity(item), let last = identity.path.last else { return "" }
        let ancestors = identity.path.dropLast().map(\.title).joined(separator: " / ")
        let original = ancestors.isEmpty ? last.title : last.title + " — " + ancestors
        return String(String.UnicodeScalarView(original.unicodeScalars.prefix(256)))
    }
    private static func nativeRoutingSameItem(_ lhs: LibraryItem, _ rhs: LibraryItem) -> Bool {
        switch (lhs, rhs) {
        case let (.category(a, first), .category(b, second)):
            return a == b && first === second && a.path.last?.kind == .category
                && a.path.last?.canonicalID == first.id && a.path.last?.title == first.name
        case let (.book(a, first), .book(b, second)):
            return a == b && first === second && a.path.last?.kind == .book
                && a.path.last?.canonicalID == first.id && a.path.last?.title == first.book
                && a.path.last?.canonicalLocator == first.backendLocator?.persistenceKey
        default: return false
        }
    }
    private func nativeRoutingStale() -> UIRouteError {
        UIRouteError(.staleState, "native_library_original_row_changed")
    }
}

#endif
