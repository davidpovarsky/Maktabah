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
    /// - "Rashi on Berakhot 15b:3:1" -> section: "Rashi on Berakhot 15b:3", focus: "Rashi on Berakhot 15b:3:1"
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

            // A signed archive row is already a bounded reading unit. Its
            // ordinal authenticates this exact ref, not the parent chapter.
            if locator.backend == .sefariaEmbedded, locator.archiveSelection != nil {
                return ResolvedReaderDestination(
                    destination: LibraryReaderDestination(sectionLocator: locator, focusLocator: locator),
                    isSegmentLevelFocus: true
                )
            }

            // Only the last level is a line. Cutting more ("15b") would name a
            // whole page, and an engine then opens that page's first comment.
            let start = SefariaRef.rangeStart(rawRef)
            if SefariaRef.addressDepth(of: start) > 1, let colon = start.lastIndex(of: ":") {
                let boundedSectionRef = String(start[..<colon])
                let sectionLocator = TextLocator(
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
        let section = destination.sectionLocator
        // A commentary fallback constructs an unqualified locator. Never drop a signed edition.
        if section.archiveSelection != nil { return try await load(section) }
        guard section.backend != .otzaria, let focus = destination.focusLocator,
              case .canonicalRef(let ref) = focus.position else { return try await load(section) }
        let start = SefariaRef.rangeStart(ref)
        let passage = TextLocator(backend: focus.backend, workKey: focus.workKey, position: .canonicalRef(start))
        func holdsPassage(_ loaded: LibraryTextSection) -> Bool {
            loaded.locator == passage
                || LibraryCanonicalAddress.index(of: start, in: loaded.segments.map(\.locator.position.description)) != nil
        }
        // Most commentaries divide a page or chapter into comments.
        let isUncertain = SefariaRef.addressDepth(of: start) == 2 && section.workKey.contains(" on ")
        if isUncertain, let loaded = try? await load(passage) { return loaded }
        try Task.checkCancellation()
        let loaded = try await load(section)
        guard !isUncertain, !holdsPassage(loaded) else { return loaded }
        try Task.checkCancellation()
        guard let exact = try? await load(passage), holdsPassage(exact) else { return loaded }
        return exact
    }

    /// Resolves destination from an optional backend locator (e.g. from a search hit item).
    static func resolve(backendLocator: TextLocator?) -> ResolvedReaderDestination? {
        guard let backendLocator else { return nil }
        return resolve(locator: backendLocator)
    }
}
