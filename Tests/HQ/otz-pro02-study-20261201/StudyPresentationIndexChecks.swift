import Foundation

struct PresentationCheckFailure: Error, CustomStringConvertible {
    let description: String
}

func studyTestLocator(_ value: Int, backend: BackendID = .otzaria,
                      work: String = "book:source") -> TextLocator {
    TextLocator(backend: backend, workKey: work,
                position: backend == .otzaria ? .legacyLine(value) : .canonicalRef("Test \(value)"))
}

func studyTestSource(_ target: TextLocator, title: String = "Synthetic control",
                     type: String = "commentary", version: String? = nil) -> LibraryRelatedSource {
    LibraryRelatedSource(locator: target, displayRef: title, heRef: nil, category: type, type: type,
        collectiveTitle: nil, heCollectiveTitle: nil, primaryText: nil, translation: nil,
        versionTitle: version, heVersionTitle: nil, license: nil)
}

func studyTestLink(_ id: String, anchors: [TextLocator], group: Int,
                   target: Int = 0, backend: BackendID = .otzaria) -> LibraryStudyLink {
    let locator = studyTestLocator(target, backend: backend, work: "work:\(group)")
    return LibraryStudyLink(id: id, sourceLocators: anchors, targetLocators: [locator],
                           source: studyTestSource(locator))
}

func studyOriginal(_ graph: LibraryStudyGraph, sources: [TextLocator]) -> OriginalStudyPresentation {
    OriginalStudyPresentation(blocks: sources.map {
        LibraryStudySourceBlock(locator: $0, title: $0.persistenceKey, text: "", readerRange: nil)
    }, graph: graph)
}

struct PresentationChecks {
    private(set) var assertions = 0
    private(set) var equivalenceCases = 0

    mutating func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        assertions += 1
        if !condition() { throw PresentationCheckFailure(description: message) }
    }

    mutating func compare(_ graph: LibraryStudyGraph, sources: [TextLocator],
                          selections: [[String]], label: String) throws {
        let old = studyOriginal(graph, sources: sources)
        let index = LibraryStudyPresentationIndex(graph: graph, sourceLocators: sources)
        equivalenceCases += 1
        for (selection, groups) in selections.enumerated() {
            let expectedRows = sources.filter { !old.displayedLinks(for: $0, groups: groups).isEmpty }
            let actualRows = sources.filter { index.hasDisplayedLinks(for: $0, groups: groups) }
            try expect(actualRows == expectedRows, "\(label): selected rows \(selection)")
            for (position, locator) in sources.enumerated() {
                let prefix = "\(label): selection \(selection), source \(position)"
                try expect(index.displayedLinks(for: locator, groups: groups) ==
                           old.displayedLinks(for: locator, groups: groups), "\(prefix), complete ordered links")
                try expect(index.hasDisplayedLinks(for: locator, groups: groups) ==
                           !old.displayedLinks(for: locator, groups: groups).isEmpty, "\(prefix), presence")
                try expect(index.paneTarget(for: locator, groups: groups) ==
                           old.paneTarget(for: locator, groups: groups), "\(prefix), semantic target")
            }
            try expect(index.paneTarget(for: nil, groups: groups) == nil, "\(label): nil source")
            let missing = TextLocator(backend: graph.sectionLocator.backend,
                                      workKey: "missing-work", position: .legacyLine(-1))
            try expect(index.paneTarget(for: missing, groups: groups) ==
                       old.paneTarget(for: missing, groups: groups), "\(label): unknown work")
            try expect(index.displayedLinks(for: missing, groups: groups).isEmpty,
                       "\(label): unknown displayed source")
        }
    }

    mutating func literalControls() throws {
        let sources = [90, 3, 40, 1, 200].map { studyTestLocator($0) }
        let a = studyTestLink("opaque-z", anchors: [sources[3], sources[1], sources[1]], group: 1, target: 9)
        let b = studyTestLink("opaque-a", anchors: [sources[1]], group: 1, target: 2)
        let c = studyTestLink("other-work", anchors: [sources[0], sources[3]], group: 2)
        let duplicate = studyTestLink("opaque-z", anchors: [sources[1]], group: 1, target: 17)
        let hidden = studyTestLink("no-visible-anchor", anchors: [studyTestLocator(999)], group: 1)
        let graph = LibraryStudyGraph(sectionLocator: sources[0], links: [a, b, c, duplicate, hidden],
                                      unanchoredSources: [])
        let index = LibraryStudyPresentationIndex(graph: graph, sourceLocators: sources)
        let first = a.groupID
        let second = c.groupID
        try expect(index.displayedLinks(for: sources[1], groups: [first]) == [a, b, duplicate],
                   "Opaque IDs and duplicate IDs must retain provider order and full objects")
        try expect(index.displayedLinks(for: sources[1], groups: [first, first]) == [a, b, duplicate],
                   "Duplicate selected works must not duplicate content")
        try expect(index.displayedLinks(for: sources[3], groups: [first]).isEmpty,
                   "Range link is displayed only at first actual visible anchor")
        try expect(index.paneTarget(for: sources[3], groups: [first]) == sources[1].persistenceKey,
                   "Covered source follows the range's first displayed anchor")
        try expect(index.paneTarget(for: sources[2], groups: [first]) == sources[1].persistenceKey,
                   "Sparse gap follows preceding displayed source")
        try expect(index.paneTarget(for: sources[0], groups: [first]) == sources[1].persistenceKey,
                   "Before first commentary follows first displayed source")
        try expect(index.paneTarget(for: sources[4], groups: [first]) == sources[1].persistenceKey,
                   "After last commentary follows preceding displayed source")
        try expect(index.paneTarget(for: sources[3], groups: [first, second]) == sources[0].persistenceKey,
                   "First covering row takes precedence over selected group order")
        try expect(index.paneTarget(for: sources[2], groups: []) == nil, "Empty selection has no target")
        try expect(index.paneTarget(for: sources[2], groups: ["unavailable"]) == nil,
                   "Unknown selected work has no target")
        try compare(graph, sources: sources,
                    selections: [[], [first], [second], [first, second], [second, first, second]], label: "literal")

        let repeatedSources = [sources[0], sources[2], sources[0], sources[4]]
        let repeatedGraph = LibraryStudyGraph(sectionLocator: sources[0],
            links: [studyTestLink("a", anchors: [sources[0]], group: 1),
                    studyTestLink("b", anchors: [sources[2]], group: 1)], unanchoredSources: [])
        let repeated = LibraryStudyPresentationIndex(graph: repeatedGraph, sourceLocators: repeatedSources)
        try expect(repeated.paneTarget(for: sources[4], groups: [first]) == sources[0].persistenceKey,
                   "Repeated visible locator keeps the last preceding row, not dictionary order")
        try compare(repeatedGraph, sources: repeatedSources, selections: [[first], [first, first]],
                    label: "duplicate-source-locators")

        for backend in [BackendID.otzaria, .sefaria, .sefariaEmbedded] {
            let samePosition = studyTestLocator(3, backend: backend)
            let otherBackend = backend == .sefaria ? BackendID.sefariaEmbedded : BackendID.sefaria
            let foreign = TextLocator(backend: otherBackend, workKey: samePosition.workKey,
                                      position: samePosition.position)
            let link = studyTestLink("same-opaque-id", anchors: [samePosition], group: 1, backend: backend)
            let isolated = LibraryStudyGraph(sectionLocator: samePosition, links: [link], unanchoredSources: [])
            let isolatedIndex = LibraryStudyPresentationIndex(graph: isolated, sourceLocators: [samePosition])
            try expect(isolatedIndex.paneTarget(for: foreign, groups: [link.groupID]) == nil,
                       "Same ref/position cannot cross provider identity")
            try expect(isolatedIndex.displayedLinks(for: foreign, groups: [link.groupID]).isEmpty,
                       "Same ref/position cannot return another provider's links")
            try compare(isolated, sources: [samePosition], selections: [[], [link.groupID]],
                        label: "provider-\(backend.rawValue)")
        }
        try compare(graph, sources: [], selections: [[], [first]], label: "empty-visible-source")
        try compare(LibraryStudyGraph(sectionLocator: sources[0], links: [], unanchoredSources: []),
                    sources: sources, selections: [[], [first]], label: "empty-graph")
    }

    mutating func variedControls() throws {
        var rng = StudyDeterministicRandom()
        for caseIndex in 0..<96 {
            let backend = [BackendID.otzaria, .sefaria, .sefariaEmbedded][caseIndex % 3]
            let count = 1 + rng.next(8)
            var sources = (0..<count).map { studyTestLocator($0 * 7 + 1, backend: backend) }
            if caseIndex % 4 == 0 { sources.insert(sources[0], at: rng.next(sources.count + 1)) }
            let unavailable = studyTestLocator(999, backend: backend)
            var links: [LibraryStudyLink] = []
            for ordinal in 0..<rng.next(35) {
                let anchors = (0..<rng.next(5)).map { _ in
                    rng.next(6) == 0 ? unavailable : sources[rng.next(sources.count)]
                }
                links.append(studyTestLink("duplicate-\(ordinal % 7)", anchors: anchors,
                    group: rng.next(5), target: ordinal, backend: backend))
            }
            let graph = LibraryStudyGraph(sectionLocator: sources[0], links: links, unanchoredSources: [])
            let groups = (0..<5).map { "\(backend.rawValue)|work:\($0)" }
            let subset = (0..<7).map { _ in groups[rng.next(groups.count)] }
            try compare(graph, sources: sources,
                selections: [[], groups, Array(groups.reversed()), subset, ["missing"] + subset],
                label: "varied-\(caseIndex)")
        }
    }
}


struct StudyDeterministicRandom {
    private var state: UInt64 = 0x9137ba605e22d8c1
    mutating func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 32) % UInt64(bound))
    }
}
