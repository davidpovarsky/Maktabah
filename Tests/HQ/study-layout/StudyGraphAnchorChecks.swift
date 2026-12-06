import Foundation

private struct WireLink: Codable {
    let id: String
    let sourceLocators: [TextLocator]
    let targetLocators: [TextLocator]
    let source: LibraryRelatedSource
}
private struct WireGraph: Codable {
    let sectionLocator: TextLocator
    let links: [WireLink]
    let unanchoredSources: [LibraryRelatedSource]
    init(_ graph: LibraryStudyGraph) {
        sectionLocator = graph.sectionLocator
        links = graph.links.map { WireLink(id: $0.id, sourceLocators: $0.sourceLocators,
            targetLocators: $0.targetLocators, source: $0.source) }
        unanchoredSources = graph.unanchoredSources
    }
}
@main struct StudyGraphAnchorChecks {
    static func encoded(_ graph: LibraryStudyGraph) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(WireGraph(graph))
    }
    static func section(_ refs: [String], backend: BackendID = .sefaria, work: String = "Genesis") -> LibraryTextSection {
        .init(locator: .init(backend: backend, workKey: work, position: .canonicalRef(work + " 1")),
            displayRef: work + " 1", heRef: nil, segments: refs.map {
                .init(locator: .init(backend: backend, workKey: work, position: .canonicalRef($0)),
                    heRef: nil, primaryText: $0, translation: nil)
            }, previous: nil, next: nil, versions: [], links: [], origin: .diskCache)
    }
    static func source(_ anchors: [String], target: String = "Rashi on Genesis 1:1:1",
                       backend: BackendID = .sefaria, body: String? = nil) -> LibraryRelatedSource {
        .init(locator: .init(backend: backend, workKey: "Rashi on Genesis", position: .canonicalRef(target)),
            displayRef: target, heRef: nil, category: "Commentary", type: "commentary",
            collectiveTitle: "Rashi", heCollectiveTitle: nil, primaryText: body, translation: nil,
            versionTitle: nil, heVersionTitle: nil, license: nil, anchorRefs: anchors)
    }
    static func semanticCases() -> [[String: Any]] {
        var rows: [[String: Any]] = []
        func check(_ name: String, _ value: Bool) { rows.append(["name": name, "pass": value]) }
        let original = section(["Genesis 1:1", "Genesis 1:2", "Genesis 1:3"])
        let reordered = source(["Genesis 1:3", "Genesis 1:1"])
        let a = LibraryStudyGraphMapper.graph(for: original, sources: [reordered])
        check("source segment order wins over expanded anchor order",
            a.links.first?.sourceLocators == [original.segments[0].locator, original.segments[2].locator])
        let overlap = LibraryStudyGraphMapper.graph(for: original,
            sources: [source(["Genesis 1:1", "Genesis 1:1-3", "Genesis 1:3", "Genesis 1:1"])])
        check("overlapping and repeated anchors emit each source position once",
            overlap.links.first?.sourceLocators == original.segments.map(\.locator))
        let duplicates = section(["Genesis 1:2", "Genesis 1:1", "Genesis 1:2"])
        let d = LibraryStudyGraphMapper.graph(for: duplicates, sources: [source(["Genesis 1:2"])])
        check("duplicate visible source positions are retained in original order",
            d.links.first?.sourceLocators == [duplicates.segments[0].locator, duplicates.segments[2].locator])
        let first = source(["Genesis 1:1"], body: "first original metadata")
        let second = source(["Genesis 1:1"], body: "later same identity")
        let e = LibraryStudyGraphMapper.graph(for: original, sources: [first, second])
        check("original relationship deduplication retains first complete metadata",
            e.links.count == 1 && e.links.first?.source == first)
        let missing = source(["Genesis 2:1"])
        let f = LibraryStudyGraphMapper.graph(for: original,
            sources: [missing, source(["Genesis 1:2"], backend: .sefariaEmbedded), source(["Genesis 1:3"])])
        check("unanchored sources remain section context and foreign provider is excluded",
            f.links.count == 1 && f.unanchoredSources == [missing])
        let deeper = section(["Genesis 1:3:1", "Genesis 2:1:4", "Genesis 2:2:1", "Genesis 2:3:1"])
        let g = LibraryStudyGraphMapper.graph(for: deeper, sources: [source(["Genesis 1:3-2:2"])])
        check("accepted hierarchical range coverage is retained", g.links.first?.sourceLocators == Array(deeper.segments.prefix(3)).map(\.locator))
        let other = section(["Genesis 1:1", "Exodus 1:1"], work: "Exodus")
        let h = LibraryStudyGraphMapper.graph(for: other, sources: [source(["Genesis 1:1"])])
        check("matching follows exact original section locator identity",
            h.links.first?.sourceLocators == [other.segments[0].locator])
        let empty = LibraryStudyGraphMapper.graph(for: original, sources: [source([])])
        check("missing anchors never acquire an invented verse", empty.links.isEmpty && empty.unanchoredSources.count == 1)
        let reversed = LibraryStudyGraphMapper.graph(for: original, sources: [source(["Genesis 1:3-1"])])
        check("invalid reversed ranges remain unanchored", reversed.links.isEmpty && reversed.unanchoredSources.count == 1)
        let orderSources = [source(["Genesis 1:2"], target: "Rashi on Genesis 1:2:8"),
                            source(["Genesis 1:1"], target: "Rashi on Genesis 1:1:2")]
        let ordered = LibraryStudyGraphMapper.graph(for: original, sources: orderSources)
        check("provider relationship order and target identity are unchanged",
            ordered.links.map(\.source) == orderSources && ordered.links.map(\.targetLocators) == orderSources.map { [$0.locator] })
        let foreignSegment = LibraryTextSegment(locator: .init(backend: .sefariaEmbedded, workKey: "Genesis",
            position: .canonicalRef("Genesis 1:1")), heRef: nil, primaryText: "foreign", translation: nil)
        let mixed = LibraryTextSection(locator: original.locator, displayRef: original.displayRef, heRef: nil,
            segments: [foreignSegment] + original.segments, previous: nil, next: nil, versions: [], links: [], origin: .diskCache)
        let mix = LibraryStudyGraphMapper.graph(for: mixed, sources: [source(["Genesis 1:1"])])
        check("foreign segment provider is excluded before matching", mix.links.first?.sourceLocators == [original.segments[0].locator])
        return rows
    }
    static func main() throws {
        guard CommandLine.arguments.count == 4 else { fatalError("related JSON, text JSON and output graph required") }
        let response = try JSONDecoder().decode(SefariaRelatedResponseDTO.self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let dto = try JSONDecoder().decode(SefariaTextsV3DTO.self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        let section = SefariaSection(ref: dto.ref, heRef: dto.heRef, sectionRef: dto.sectionRef,
            indexTitle: dto.indexTitle, next: dto.next, prev: dto.prev, versions: dto.versions,
            linksBySegment: [], origin: .diskCache).asLibrarySection()
        let titles = Set(response.links.compactMap(\.indexTitle))
        let sources = response.links.compactMap { SefariaRelationshipMapper.source($0, knownTitles: titles) }
        var seconds: [Double] = []
        var graph: LibraryStudyGraph?
        for _ in 0..<3 {
            let start = DispatchTime.now().uptimeNanoseconds
            let next = LibraryStudyGraphMapper.graph(for: section, sources: sources)
            seconds.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000)
            if let graph, graph != next { fatalError("Graph changed across timing samples") }
            graph = next
        }
        let value = graph!
        let bytes = try encoded(value)
        try bytes.write(to: URL(fileURLWithPath: CommandLine.arguments[3]), options: .withoutOverwriting)
        var checks = semanticCases()
        checks += [
            ["name": "complete original response decodes without dropped provider records", "pass": response.links.count == 11_022 && sources.count == 11_022],
            ["name": "original text produces all31 real segments", "pass": section.segments.count == 31],
            ["name": "full original anchored and unanchored counts match retained independent audit", "pass": value.links.count == 10_990 && value.unanchoredSources.count == 32],
            ["name": "original selectable work count matches retained independent audit", "pass": Set(value.links.map(\.groupID)).count == 757]
        ]
        let result: [String: Any] = [
            "status": checks.allSatisfy { $0["pass"] as? Bool == true } ? "PASS" : "FAIL",
            "checks": checks, "timing_seconds": seconds, "median_seconds": seconds.sorted()[1],
            "source_records": sources.count, "source_segments": section.segments.count,
            "graph_links": value.links.count, "unanchored_sources": value.unanchoredSources.count,
            "selectable_works": Set(value.links.map(\.groupID)).count,
            "graph_bytes": bytes.count, "app_runtime_executed": false, "live_provider_executed": false,
            "corpus": "complete retained Sefaria Genesis1 related/text response, original DTO and graph mapper"
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
        exit(result["status"] as? String == "PASS" ? 0 : 1)
    }
}
