//
//  ReaderDestinationResolver.swift
//  Maktabah
//
//  Downstream-owned destination resolver that resolves exact passage hits or citations
//  into a bounded canonical reading unit (sectionLocator) and an exact segment (focusLocator).
//

import Foundation

struct ResolvedReaderDestination: Equatable, Sendable {
    let destination: LibraryReaderDestination
    let isSegmentLevelFocus: Bool

    var sectionLocator: TextLocator { destination.sectionLocator }
    var focusLocator: TextLocator? { destination.focusLocator }

    init(destination: LibraryReaderDestination, isSegmentLevelFocus: Bool) {
        self.destination = destination
        self.isSegmentLevelFocus = isSegmentLevelFocus
    }
}

enum ReaderDestinationResolver: Sendable {
    /// Resolve a legacy API content ID within its existing canonical Reader.
    /// Never allow another work/backend's registered ID to replace that owner.
    /// Raw nonnegative Otzaria line indices remain supported for older callers.
    static func resolve(contentID: Int, in bookLocator: TextLocator,
                        registeredLocator: TextLocator?) -> ResolvedReaderDestination? {
        let target: TextLocator
        if let registeredLocator {
            guard registeredLocator.backend == bookLocator.backend,
                  registeredLocator.workKey == bookLocator.workKey else { return nil }
            target = registeredLocator
        } else {
            guard bookLocator.backend == .otzaria, contentID >= 0 else { return nil }
            target = TextLocator(backend: bookLocator.backend, workKey: bookLocator.workKey,
                                 position: .legacyLine(contentID))
        }
        return resolve(locator: target)
    }

    /// Resolves an exact locator into a bounded reading unit and an optional focused segment.
    ///
    /// For Sefaria:
    /// - "Rashi on Berakhot 15b:3:1" -> section: "Rashi on Berakhot 15b" (embedded: "15b:3"), focus unchanged
    /// - "Genesis 1:3" -> section: "Genesis 1", focus: "Genesis 1:3"
    /// - "Berakhot 15b" -> section: "Berakhot 15b", focus: nil
    ///
    /// For Otzaria:
    /// - Line-anchored locator retains its bounded unit and segment focus.
    static func resolve(locator: TextLocator) -> ResolvedReaderDestination {
        switch locator.backend {
        case .sefaria, .sefariaEmbedded:
            guard case .canonicalRef(let rawRef) = locator.position else {
                return ResolvedReaderDestination(
                    destination: LibraryReaderDestination(sectionLocator: locator, focusLocator: nil),
                    isSegmentLevelFocus: false
                )
            }

            let start = SefariaRef.rangeStart(rawRef)
            let depth = SefariaRef.addressDepth(of: start)
            if depth > 1, let colon = start.lastIndex(of: ":") {
                // V3 serves the entire commentary page. Mobile narrows that
                // request to its first group, so it still needs the hit's parent.
                let boundedSectionRef = String(start[..<colon])
                let sectionLocator = locator.commentaryPageCandidate ?? TextLocator(
                    backend: locator.backend,
                    workKey: locator.workKey,
                    position: .canonicalRef(boundedSectionRef)
                )
                let destination = LibraryReaderDestination(
                    sectionLocator: sectionLocator,
                    focusLocator: locator
                )
                return ResolvedReaderDestination(destination: destination, isSegmentLevelFocus: true)
            } else {
                // Already a section or root
                return ResolvedReaderDestination(
                    destination: LibraryReaderDestination(sectionLocator: locator, focusLocator: nil),
                    isSegmentLevelFocus: false
                )
            }

        case .otzaria:
            switch locator.position {
            case .legacyLine:
                // Otzaria line-level citation
                let destination = LibraryReaderDestination(
                    sectionLocator: locator,
                    focusLocator: locator
                )
                return ResolvedReaderDestination(destination: destination, isSegmentLevelFocus: true)
            case .canonicalRef:
                return ResolvedReaderDestination(
                    destination: LibraryReaderDestination(sectionLocator: locator, focusLocator: nil),
                    isSegmentLevelFocus: false
                )
            }
        }
    }

    /// Only the exact historical parent of a comment is interchangeable with its page.
    static func normalized(_ destination: LibraryReaderDestination) -> LibraryReaderDestination {
        guard let focus = destination.focusLocator, focus.commentaryGroup == destination.sectionLocator,
              focus != destination.sectionLocator else { return destination }
        return resolve(locator: focus).destination
    }

    // Retain the authorized section on the request token. The actual section
    // may be its verified page, its original group or the exact retry.
    static func verifiedFallback(_ section: LibraryTextSection, requested: TextLocator,
                                 destination: LibraryReaderDestination?) -> Bool {
        guard destination?.sectionLocator == requested, let focus = destination?.focusLocator,
              let page = focus.commentaryPageCandidate, let group = focus.commentaryGroup,
              requested == page || requested == group else { return false }
        let start = LibraryCanonicalAddress.rangeStart(focus.position.description)
        let passage = TextLocator(backend: focus.backend, workKey: focus.workKey, position: .canonicalRef(start))
        if section.locator == passage, passage != group { return true }
        guard section.locator == group || (section.locator == page && section.isCommentaryPage) else { return false }
        return section.fallbackPassage == passage || section.segments.contains {
            let ref = $0.locator.position.description
            return $0.locator.backend == requested.backend && $0.locator.workKey == requested.workKey
                && (ref == start || ref.hasPrefix(start + ":"))
        }
    }

    /// Only a rendered hit can witness an alias. A readable parent alone is
    /// enough to display text, never to acknowledge a focused route.
    static func witnessedSection(_ section: LibraryTextSection, model: LibraryReaderRenderModel,
                                 destination: LibraryReaderDestination) -> TextLocator {
        guard verifiedFallback(section, requested: destination.sectionLocator, destination: destination),
              model.renderedSegment(for: destination.focusLocator) != nil else { return section.locator }
        return destination.sectionLocator
    }

    static func inheritedFocus(for locator: TextLocator, current: LibraryReaderDestination?,
                               model: LibraryReaderRenderModel?) -> TextLocator? {
        guard current?.sectionLocator == locator, model?.commentaryPage != locator,
              model?.cachedGroup?.commentaryPageCandidate != locator else { return nil }
        return current?.focusLocator
    }

    /// Whether a destination keeps to what `resolve` gives for its own passage.
    static func isResolved(_ destination: LibraryReaderDestination) -> Bool {
        if let focus = destination.focusLocator { return resolve(locator: focus).destination == destination }
        let resolved = resolve(locator: destination.sectionLocator)
        return resolved.sectionLocator == destination.sectionLocator && resolved.focusLocator == nil
    }

    /// Loads the section that really holds the passage. A reference alone does
    /// not say whether "2a:7" is a line of a page (Meiri) or a whole comment
    /// (Tosafot); the engine knows, so in doubt it is asked for the passage.
    @MainActor
    static func loadSection(
        for destination: LibraryReaderDestination,
        load: @MainActor (TextLocator) async throws -> LibraryTextSection
    ) async throws -> LibraryTextSection {
        let destination = normalized(destination)
        if let focus = destination.focusLocator, focus.commentaryPageCandidate == destination.sectionLocator {
            return try await SefariaRef.$commentaryRead.withValue(.init(focus: focus)) {
                try await read(destination, load: load)
            }
        }
        return try await read(destination, load: load)
    }

    @MainActor
    private static func read(_ destination: LibraryReaderDestination,
                             load: @MainActor (TextLocator) async throws -> LibraryTextSection) async throws -> LibraryTextSection {
        let section = destination.sectionLocator
        guard section.backend != .otzaria, let focus = destination.focusLocator,
              case .canonicalRef(let ref) = focus.position else { return try await load(section) }
        let start = SefariaRef.rangeStart(ref)
        let passage = TextLocator(backend: focus.backend, workKey: focus.workKey, position: .canonicalRef(start))
        func holdsPassage(_ loaded: LibraryTextSection) -> Bool {
            loaded.locator == passage
                || LibraryCanonicalAddress.index(of: start, in: loaded.segments.map(\.locator.position.description)) != nil
        }
        let depth = SefariaRef.addressDepth(of: start)
        let candidate = focus.commentaryPageCandidate == section
        // Only content failures permit publishing a fallback for this request.
        func attempt(_ target: TextLocator, probe: Bool = false) async throws -> LibraryTextSection? {
            do {
                if probe { return try await SefariaRef.$probingPage.withValue(target) { try await load(target) } }
                return try await load(target)
            } catch LibraryBackendError.staleRequest { throw LibraryBackendError.staleRequest }
            catch is CancellationError { throw CancellationError() }
            catch {
                try Task.checkCancellation()
                return nil
            }
        }
        // At depth two a passage can be a Meiri line. Keep the original
        // passage-first order unless that answer proves it is a comment group.
        // Audited child refs establish the group level without an extra passage request.
        let auditedPage = candidate && depth == 2 && !DefaultEditionPolicy.pageChoices(for: section).isEmpty
        if depth == 2, section.workKey.contains(" on "), !auditedPage {
            if let group = try await attempt(passage) {
                guard candidate, group.locator == passage, group.commentaryStructure == true else { return group }
                try Task.checkCancellation()
                if let page = try await attempt(section, probe: true), page.locator == section, page.isCommentaryPage,
                   holdsPassage(page) { return page }
                try Task.checkCancellation()
                return group
            }
            try Task.checkCancellation()
            return try await load(section)
        }
        try Task.checkCancellation()
        let loaded: LibraryTextSection
        if candidate, depth == 3 || auditedPage, let group = focus.commentaryGroup {
            // Fall through to the original exact-passage retry for an incomplete group.
            let page = try await attempt(section, probe: true)
            try Task.checkCancellation()
            if let page, page.locator == group, holdsPassage(page) { return page }
            if let page, page.locator == section, page.isCommentaryPage {
                if holdsPassage(page) { return page }
                guard let parent = try await attempt(group), parent.locator == group else {
                    try Task.checkCancellation()
                    return page
                }
                loaded = parent
            } else {
                loaded = try await load(group)
            }
        } else {
            loaded = try await load(section)
        }
        guard !holdsPassage(loaded) else { return loaded }
        try Task.checkCancellation()
        if let exact = try await attempt(passage), holdsPassage(exact) { return exact }
        try Task.checkCancellation()
        // The original reader still published the parent after an unsuccessful
        // exact retry. Bind that exception only to this missing passage.
        var parent = loaded
        if candidate, parent.locator == focus.commentaryGroup { parent.fallbackPassage = passage }
        return parent
    }

    /// Resolves destination from an optional backend locator (e.g. from a search hit item).
    static func resolve(backendLocator: TextLocator?) -> ResolvedReaderDestination? {
        guard let backendLocator else { return nil }
        return resolve(locator: backendLocator)
    }
}
