//
//  ReaderBackendPagingCoordinator.swift
//  Maktabah
//
//  Downstream-owned paging coordinator that ensures backend-aware navigation
//  for Sefaria and Otzaria works reliably on both pull-to-navigate and bottom toolbar buttons.
//

import Foundation

enum ReaderPagingDirection: Sendable {
    case next
    case previous
}

enum ReaderPagingAction: Equatable, Sendable {
    case loadBackendLocator(TextLocator, scrollTarget: ReaderScrollTarget)
    case performLegacyFallback
    case noOpBoundaryReached
}

enum ReaderScrollTarget: Equatable, Sendable {
    case top
    case bottom
}

enum ReaderBackendPagingCoordinator: Sendable {
    /// Finds the index of the active reading unit within the ordered navigation items.
    /// Handles exact equality, Sefaria hierarchical refs, and Otzaria line anchors.
    static func findCurrentIndex(
        currentLocator: TextLocator,
        in navigationItems: [LibraryNavigationItem],
        verifiedPage: TextLocator? = nil
    ) -> Int? {
        guard !navigationItems.isEmpty else { return nil }

        // 1. Exact locator match
        if let exact = navigationItems.firstIndex(where: { $0.locator == currentLocator }) {
            return exact
        }

        // A tree can include both the chapter and its groups. Prefer the
        // closest parent of the selected comment over the first chapter row.
        if let verifiedPage, currentLocator.commentaryPageCandidate == verifiedPage,
           let group = currentLocator.commentaryGroup,
           let index = navigationItems.firstIndex(where: { $0.locator == group }) { return index }

        switch currentLocator.backend {
        case .sefaria, .sefariaEmbedded:
            // 2. Sefaria canonical ref match
            guard case .canonicalRef(let currentRef) = currentLocator.position else { return nil }
            return navigationItems.firstIndex(where: { item in
                guard item.locator.backend == currentLocator.backend,
                      item.locator.workKey == currentLocator.workKey,
                      case .canonicalRef(let itemRef) = item.locator.position else {
                    return false
                }
                return SefariaRef.sectionMatches(currentRef, itemRef) ||
                       SefariaRef.sectionAncestors(of: currentRef).contains(SefariaRef.canonicalInput(itemRef))
            })

        case .otzaria:
            // 3. Otzaria line anchor match (closest heading at or before current line)
            guard case .legacyLine(let currentLine) = currentLocator.position else { return nil }
            var bestIdx: Int?
            var bestLine = -1
            for (idx, item) in navigationItems.enumerated() {
                guard item.locator.backend == .otzaria,
                      item.locator.workKey == currentLocator.workKey,
                      case .legacyLine(let itemLine) = item.locator.position else {
                    continue
                }
                if itemLine <= currentLine && itemLine > bestLine {
                    bestLine = itemLine
                    bestIdx = idx
                }
            }
            return bestIdx
        }
    }

    /// Determines the appropriate paging action for next/previous navigation.
    static func resolvePagingAction(
        direction: ReaderPagingDirection,
        isBackendBook: Bool,
        currentLocator: TextLocator?,
        backendSectionNext: TextLocator?,
        backendSectionPrevious: TextLocator?,
        navigationItems: [LibraryNavigationItem],
        isCommentaryPage: Bool = false
    ) -> ReaderPagingAction {
        guard isBackendBook else {
            return .performLegacyFallback
        }

        let forward = direction == .next
        let scrollTarget: ReaderScrollTarget = forward ? .top : .bottom
        if let neighbor = forward ? backendSectionNext : backendSectionPrevious,
           neighbor != currentLocator || !isCommentaryPage {
            return .loadBackendLocator(neighbor, scrollTarget: scrollTarget)
        }
        guard let currentLocator, let index = findCurrentIndex(currentLocator: currentLocator, in: navigationItems)
        else { return .noOpBoundaryReached }

        // The contents can list each group even when the last page has no next link.
        // Skip entries on this page without changing their exact destinations for taps.
        let current = currentLocator.position.description
        let step = forward ? 1 : -1
        var candidate = index + step
        while navigationItems.indices.contains(candidate) {
            var target = navigationItems[candidate].locator
            if isCommentaryPage, target.backend == currentLocator.backend, target.workKey == currentLocator.workKey,
               case .canonicalRef(let ref) = target.position {
                let neighbor = SefariaRef.neighbor(ref, atLevelOf: current)
                if neighbor == current {
                    candidate += step
                    continue
                }
                target = TextLocator(backend: target.backend, workKey: target.workKey, position: .canonicalRef(neighbor))
            }
            return .loadBackendLocator(target, scrollTarget: scrollTarget)
        }
        return .noOpBoundaryReached
    }
}
