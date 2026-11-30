import Foundation

enum StudyTestError: Error { case failed(String) }

@main struct StudyDataAcceptance {
    @MainActor final class State { var generation: UInt64 = 1; var graphCalls = 0; var textCalls = 0 }

    static func expect(_ value: @autoclosure () -> Bool, _ name: String) throws {
        guard value() else { throw StudyTestError.failed(name) }
    }

    static func locator(_ backend: BackendID = .sefaria, _ ref: String = "Genesis 1:1", work: String = "Genesis") -> TextLocator {
        .init(backend: backend, workKey: work, position: .canonicalRef(ref))
    }

    static func source(_ backend: BackendID = .sefaria, anchors: [String], target: String = "Rashi on Genesis 1:1:1") -> LibraryRelatedSource {
        .init(locator: locator(backend, target, work: "Rashi on Genesis"), displayRef: target, heRef: nil,
              category: "Commentary", type: "commentary", collectiveTitle: "Rashi", heCollectiveTitle: nil,
              primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil, anchorRefs: anchors)
    }

    static func section(_ backend: BackendID = .sefaria, refs: [String] = ["Genesis 1:1", "Genesis 1:2", "Genesis 1:3"]) -> LibraryTextSection {
        .init(locator: locator(backend, "Genesis 1"), displayRef: "Genesis 1", heRef: nil,
              segments: refs.map { .init(locator: locator(backend, $0), heRef: nil, primaryText: "מקור", translation: nil) },
              previous: nil, next: nil, versions: [], links: [], origin: .offline)
    }

    static func originalProviderOrder() throws {
        let anchor = TextLocator(backend: .otzaria, workKey: "book:28", position: .legacyLine(2188))
        func link(_ id: Int, book: Int, index: Int, lineID: Int, anchors: [TextLocator]) -> LibraryStudyLink {
            let target = TextLocator(backend: .otzaria, workKey: "book:\(book)", position: .legacyLine(index))
            let source = LibraryRelatedSource(locator: target, displayRef: "original target", heRef: nil,
                category: "Other", type: "OTHER", collectiveTitle: nil, heCollectiveTitle: nil,
                primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
            return .init(id: "otzaria|\(id)|1|\(book)|\(lineID)", sourceLocators: anchors,
                         targetLocators: [target], source: source)
        }
        // Independently observed official miniTest10 DB rows for Psalms119:46.
        // Evidence: otzaria-extended-selected-source-proof.json SHA256
        // 2180474935606bbb68f27c8d445c0db136ca5682eb48593a39427aad2812c824.
        // The original SQL order is target lineIndex, not opaque relationship ID.
        let rows = [(9150740, 220, 2634880), (9151167, 230, 2634890),
                    (9150895, 235, 2634895), (9147908, 781, 2635441),
                    (9148445, 797, 2635457), (9148494, 799, 2635459)]
        let mesilat = rows.map { link($0.0, book: 3764, index: $0.1, lineID: $0.2, anchors: [anchor]) }
        let berakhot = link(6154953, book: 103, index: 95, lineID: 6200365, anchors: [anchor])
        let neighbour = TextLocator(backend: .otzaria, workKey: "book:28", position: .legacyLine(2189))
        let excluded = link(-1, book: 3764, index: 221, lineID: -1, anchors: [neighbour])
        let graph = LibraryStudyGraph(sectionLocator: anchor, links: [berakhot, excluded] + mesilat,
                                      unanchoredSources: [])
        let primary = "otzaria|book:3764", second = "otzaria|book:103"
        let observed = graph.orderedLinks(for: anchor, groups: [primary])
        try expect(observed.flatMap(\.targetLocators).map(\.position) ==
                   [220, 230, 235, 781, 797, 799].map(TextPosition.legacyLine),
                   "the six real Mesilat targets retain original textual order despite nonmonotonic link IDs")
        try expect(observed == mesilat, "original relationship identities and exact target/source spans are unchanged")
        try expect(graph.orderedLinks(for: anchor, groups: [primary, second]) == mesilat + [berakhot]
                   && graph.orderedLinks(for: anchor, groups: [second, primary]) == [berakhot] + mesilat,
                   "user work order changes only work placement, preserving original order within each work")
        try expect(graph.orderedLinks(for: anchor, groups: [primary, second, primary, second]) == mesilat + [berakhot],
                   "duplicate selected work IDs cannot duplicate real relationships")
        try expect(graph.orderedLinks(for: neighbour, groups: [primary]) == [excluded]
                   && graph.orderedLinks(for: anchor, groups: ["sefaria|book:3764"]).isEmpty,
                   "selection uses exact canonical anchor and provider-qualified work identities")
        for other in [locator(.sefaria, "Psalms 119:46", work: "Psalms"),
                      locator(.sefariaEmbedded, "Psalms 119:46", work: "Psalms"),
                      TextLocator(backend: .otzaria, workKey: "book:29", position: .legacyLine(2188))] {
            try expect(graph.orderedLinks(for: other, groups: [primary, second]).isEmpty,
                       "equal-looking references or line numbers from another backend/work never match")
        }
        try expect(graph.orderedLinks(for: anchor, groups: []).isEmpty, "clearing selected works yields no linked text")
    }

    @MainActor static func failuresAndEmptyResults(section: LibraryTextSection,
        link: LibraryStudyLink, segment: LibraryTextSegment) async throws {
        let state = State()
        let empty = LibraryStudyGraph(sectionLocator: section.locator, links: [], unanchoredSources: [])
        let recovering = LibraryStudyRepository(generation: { state.generation }, graphLoader: { _ in
            state.graphCalls += 1
            if state.graphCalls == 1 { throw StudyTestError.failed("temporary graph failure") }
            return empty
        }, textLoader: { _, _ in
            state.textCalls += 1
            if state.textCalls == 1 { throw StudyTestError.failed("temporary text failure") }
            return [segment]
        })
        do {
            _ = try await recovering.graph(for: section)
            throw StudyTestError.failed("graph failure was presented as an empty success")
        } catch StudyTestError.failed("temporary graph failure") {}
        let recoveredGraph = try await recovering.graph(for: section)
        try expect(recoveredGraph == empty && state.graphCalls == 2,
                   "failed graph is retried and a genuine empty graph remains valid")
        _ = try await recovering.graph(for: section)
        try expect(state.graphCalls == 2, "genuine empty metadata is cached after successful retry")
        do {
            _ = try await recovering.text(for: link)
            throw StudyTestError.failed("text failure was swallowed")
        } catch StudyTestError.failed("temporary text failure") {}
        let recoveredText = try await recovering.text(for: link)
        try expect(recoveredText == [segment] && state.textCalls == 2,
                   "failed text is retried without caching an error or empty success")
        _ = try await recovering.text(for: link)
        try expect(state.textCalls == 2, "successful text retry enters the ordinary bounded cache")

        let missing = State()
        let absentTarget = LibraryStudyRepository(generation: { missing.generation }, graphLoader: { _ in empty },
            textLoader: { _, _ in
                missing.textCalls += 1
                return missing.textCalls == 1 ? [] : [segment]
            })
        do {
            _ = try await absentTarget.text(for: link)
            throw StudyTestError.failed("a dangling link was presented as a successful empty target")
        } catch LibraryBackendError.invalidResponse(let message) {
            try expect(!message.isEmpty, "missing target preserves an actionable typed failure")
        }
        let restoredTarget = try await absentTarget.text(for: link)
        try expect(restoredTarget == [segment] && missing.textCalls == 2,
                   "an empty target failure remains retryable and cannot poison the target cache")
    }

    @MainActor static func main() async throws {
        try originalProviderOrder()
        let cases: [(String, String, Bool)] = [
            ("Genesis 1:1", "Genesis 1:1", true), ("Genesis 1:1", "Genesis 1:10", false),
            ("Genesis 1:1-3", "Genesis 1:2", true), ("Genesis 1:1-3", "Genesis 1:4", false),
            ("Genesis 1:31-2:3", "Genesis 2:2", true), ("Genesis 1:31-2:3", "Genesis 1:30", false),
            ("Genesis 1:31-2:3", "Exodus 2:2", false), ("Genesis 1:3-1", "Genesis 1:2", false),
            ("Berakhot 2a:1-2b:4", "Berakhot 2b:2", true),
            ("Berakhot 2a:1-2b:4", "Berakhot 3a:2", false),
            ("Complex Work, Node 2:1-4", "Complex Work, Node 2:3", true),
            ("Complex Work, Node 2:1-4", "Complex Work, Another Node 2:3", false),
            ("Genesis 1", "Genesis 1:2", true), ("Genesis 1", "Genesis 10:2", false),
            ("Genesis 1:1", "Genesis 1", false), ("Genesis 1:-2", "Genesis 1:1", false)
        ]
        for (anchor, ref, expected) in cases {
            try expect(LibraryStudyReferenceCoverage.contains(anchor, segment: ref) == expected, "range \(anchor) -> \(ref)")
        }

        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            let s = section(backend)
            let known = source(backend, anchors: ["Genesis 1:1", "Genesis 1:3"])
            let unknown = source(backend, anchors: [], target: "Rashi on Genesis 1:2:1")
            let graph = LibraryStudyGraphMapper.graph(for: s, sources: [known, known, unknown,
                source(backend == .sefaria ? .sefariaEmbedded : .sefaria, anchors: ["Genesis 1:1"])])
            try expect(graph.links.count == 1 && graph.unanchoredSources.count == 1, "dedup+unknown anchors+foreign provider")
            try expect(graph.links[0].sourceLocators == [s.segments[0].locator, s.segments[2].locator], "exact noncontiguous anchors")
            try expect(graph.links[0].groupID == backend.rawValue + "|Rashi on Genesis", "provider qualified group")
            try expect(graph.links[0].isCommentary, "commentary classification")
            let targets = ["Rashi on Genesis 1:1:1", "Rashi on Genesis 1:1:2"].map {
                LibraryTextSegment(locator: locator(backend, $0, work: "Rashi on Genesis"), heRef: nil, primaryText: "פירוש", translation: nil)
            }
            let targetSection = LibraryTextSection(locator: known.locator, displayRef: "Rashi", heRef: nil,
                segments: targets, previous: nil, next: nil, versions: [], links: [], origin: .offline)
            try expect(LibraryStudyGraphMapper.targetSegments(in: targetSection, for: graph.links[0]) == [targets[0]], "do not show neighbouring commentary")
        }

        let s = section()
        let graph = LibraryStudyGraphMapper.graph(for: s, sources: [source(anchors: ["Genesis 1:1"])])
        let link = graph.links[0]
        let segment = LibraryTextSegment(locator: link.source.locator, heRef: nil, primaryText: "פירוש", translation: nil)
        try await failuresAndEmptyResults(section: s, link: link, segment: segment)
        let state = State()
        let repository = LibraryStudyRepository(generation: { state.generation }, graphLoader: { _ in
            state.graphCalls += 1; return graph
        }, textLoader: { _, _ in state.textCalls += 1; return [segment] })
        _ = try await repository.graph(for: s); _ = try await repository.graph(for: s)
        try expect(state.graphCalls == 1, "metadata cache")
        _ = try await repository.text(for: link); _ = try await repository.text(for: link)
        try expect(state.textCalls == 1, "text cache")
        _ = try await repository.text(for: link, version: .init(title: "Exact edition", language: "he"))
        try expect(state.textCalls == 2, "edition isolation")
        state.generation += 1
        _ = try await repository.graph(for: s); _ = try await repository.text(for: link)
        try expect(state.graphCalls == 2 && state.textCalls == 3, "resource generation invalidates both caches")

        let started = AsyncStream<Void>.makeStream()
        let resume = AsyncStream<Void>.makeStream()
        let delayed = LibraryStudyRepository(generation: { state.generation }, graphLoader: { _ in
            started.continuation.yield(())
            for await _ in resume.stream { break }
            return graph
        }, textLoader: { _, _ in [segment] })
        let stale = Task { try await delayed.graph(for: s) }
        for await _ in started.stream { break }
        state.generation += 1
        resume.continuation.yield(())
        do { _ = try await stale.value; throw StudyTestError.failed("stale graph published") }
        catch LibraryBackendError.staleRequest {}

        let cancelStarted = AsyncStream<Void>.makeStream()
        let cancelResume = AsyncStream<Void>.makeStream()
        let cancellable = LibraryStudyRepository(generation: { state.generation }, graphLoader: { _ in
            cancelStarted.continuation.yield(())
            for await _ in cancelResume.stream { break }
            return graph
        }, textLoader: { _, _ in [segment] })
        let cancelled = Task { try await cancellable.graph(for: s) }
        for await _ in cancelStarted.stream { break }
        cancelled.cancel()
        do { _ = try await cancelled.value; throw StudyTestError.failed("cancelled graph published") }
        catch is CancellationError {}
        print("PASS original six-target SQL witness order; selected-work reorder/deduplication; canonical anchor/backend isolation; 16 reference ranges; both Sefaria providers; exact anchors and targets; provider/edition/cache isolation; failure versus valid empty metadata; graph/text retry; missing-target recovery; stale completion; cancellation")
    }
}
