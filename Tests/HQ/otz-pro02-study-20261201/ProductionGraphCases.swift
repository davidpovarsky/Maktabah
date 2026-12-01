import Foundation
import Dispatch

struct StudyPinnedCorpus: Decodable {
    let targets: [StudyPinnedUnit]
}

struct StudyPinnedUnit: Decodable {
    let bookID: Int
    let workKey: String
    let sourceLineIndices: [Int]
    let requestedCount: Int
    let completeRelationshipCount: Int
    let anchoredOccurrenceCount: Int
    let rawMembershipSHA256: String
    let groups: [StudyPinnedGroup]
    let anchoredOccurrences: [StudyPinnedOccurrence]

    func originalMetadataProjection() -> LibraryStudyGraph {
        let sourceLocators = sourceLineIndices.map {
            TextLocator(backend: .otzaria, workKey: workKey, position: .legacyLine($0))
        }
        var order: [String] = []
        var grouped: [String: [StudyPinnedOccurrence]] = [:]
        for row in anchoredOccurrences {
            let id = "otzaria|\(row.linkID)|\(row.matchedSide)|\(row.linkedBookID)|\(row.linkedLineID)"
            if grouped[id] == nil { order.append(id) }
            grouped[id, default: []].append(row)
        }
        let links = order.compactMap { id -> LibraryStudyLink? in
            guard let rows = grouped[id], let first = rows.first else { return nil }
            let anchors = Set(rows.map(\.anchorLineIndex))
            let source = sourceLocators.filter {
                guard case .legacyLine(let line) = $0.position else { return false }
                return anchors.contains(line)
            }
            guard !source.isEmpty else { return nil }
            let targetWork = "book:\(first.linkedBookID)"
            let target = TextLocator(backend: .otzaria, workKey: targetWork,
                                     position: .legacyLine(first.linkedLineIndex))
            let targets = Set(rows.flatMap(\.completeTargetLineIndices)).sorted().map {
                TextLocator(backend: .otzaria, workKey: targetWork, position: .legacyLine($0))
            }
            // Captured raw metadata only. Classification, text hydration and the
            // SQLite/provider service are deliberately not rerun by this test.
            let related = LibraryRelatedSource(locator: target, displayRef: first.linkedBookTitle,
                heRef: first.heRef, category: first.rawConnectionType ?? "",
                type: first.rawConnectionType ?? "", collectiveTitle: nil, heCollectiveTitle: nil,
                primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
            return LibraryStudyLink(id: id, sourceLocators: source, targetLocators: targets, source: related)
        }
        return LibraryStudyGraph(sectionLocator: sourceLocators[0], links: links, unanchoredSources: [])
    }

    var sourceLocators: [TextLocator] {
        sourceLineIndices.map { TextLocator(backend: .otzaria, workKey: workKey, position: .legacyLine($0)) }
    }
}

struct StudyPinnedGroup: Decodable { let groupID: String }

struct StudyPinnedOccurrence: Decodable {
    let linkID: Int
    let matchedSide: Int
    let linkedBookID: Int
    let linkedLineID: Int
    let linkedLineIndex: Int
    let linkedBookTitle: String
    let heRef: String?
    let rawConnectionType: String?
    let anchorLineIndex: Int
    let completeTargetLineIndices: [Int]
}

@inline(never)
func studySweep(sources: [TextLocator], lookup: (TextLocator) -> String?) -> UInt64 {
    var checksum: UInt64 = 0
    for locator in sources {
        let text = lookup(locator) ?? "<none>"
        for byte in text.utf8 { checksum = (checksum &* 31) &+ UInt64(byte) }
    }
    return checksum
}

@inline(never)
func studyTimed(_ operation: () -> UInt64) -> (seconds: Double, checksum: UInt64) {
    let start = DispatchTime.now().uptimeNanoseconds
    let value = operation()
    let elapsed = DispatchTime.now().uptimeNanoseconds - start
    return (Double(elapsed) / 1_000_000_000, value)
}

func studyMedian(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }

func studyBenchmark(_ unit: StudyPinnedUnit, graph: LibraryStudyGraph,
                    checks: inout PresentationChecks) throws -> [String: Any] {
    let sources = unit.sourceLocators
    let groups = unit.groups.map(\.groupID)
    let original = studyOriginal(graph, sources: sources)
    let buildStart = DispatchTime.now().uptimeNanoseconds
    let index = LibraryStudyPresentationIndex(graph: graph, sourceLocators: sources)
    let buildSeconds = Double(DispatchTime.now().uptimeNanoseconds - buildStart) / 1_000_000_000
    func before() -> UInt64 {
        studySweep(sources: sources) { original.paneTarget(for: $0, groups: groups) }
    }
    func after() -> UInt64 {
        studySweep(sources: sources) { index.paneTarget(for: $0, groups: groups) }
    }
    let warmBefore = before()
    try checks.expect(warmBefore == after(), "Production benchmark checksum before timing")
    var samples: [[String: Any]] = []
    var previousTimes: [Double] = []
    var indexedTimes: [Double] = []
    for round in 0..<5 {
        let old: (seconds: Double, checksum: UInt64)
        let new: (seconds: Double, checksum: UInt64)
        if round % 2 == 0 { old = studyTimed(before); new = studyTimed(after) }
        else { new = studyTimed(after); old = studyTimed(before) }
        try checks.expect(old.checksum == new.checksum && new.checksum == warmBefore,
                          "Production benchmark complete-source sweep \(round)")
        previousTimes.append(old.seconds)
        indexedTimes.append(new.seconds)
        samples.append(["round": round, "baseline_seconds": old.seconds,
                        "indexed_seconds": new.seconds, "checksum": String(new.checksum)])
    }
    let oldMedian = studyMedian(previousTimes)
    let newMedian = studyMedian(indexedTimes)
    return [
        "book_id": unit.bookID,
        "requested_relationship_count": unit.requestedCount,
        "complete_relationship_count": unit.completeRelationshipCount,
        "projected_graph_links": graph.links.count,
        "original_anchored_occurrences": unit.anchoredOccurrenceCount,
        "visible_source_positions_for_component_probe": sources.count,
        "selected_works_for_component_probe": groups.count,
        "raw_membership_sha256": unit.rawMembershipSHA256,
        "index_build_seconds": buildSeconds,
        "baseline_query_sweep_median_seconds": oldMedian,
        "indexed_query_sweep_median_seconds": newMedian,
        "query_speedup_ratio": newMedian > 0 ? oldMedian / newMedian : 0,
        "baseline_minimum_full_graph_membership_checks_per_sweep":
            sources.count * sources.count * graph.links.count,
        "samples": samples,
        "scope": "In-process metadata lookup; all original memberships, no native rendering or hydration"
    ]
}

@main
enum StudyPresentationIndexAcceptance {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw PresentationCheckFailure(description: "Expected exact original full-v40 metadata JSON path")
        }
        var checks = PresentationChecks()
        try checks.literalControls()
        try checks.variedControls()
        let input = URL(fileURLWithPath: CommandLine.arguments[1])
        let corpus = try JSONDecoder().decode(StudyPinnedCorpus.self, from: Data(contentsOf: input))
        try checks.expect(corpus.targets.map(\.completeRelationshipCount) == [100, 500, 2006],
                          "Retain complete original natural workloads; never truncate 2006 to 2000")
        var benchmarks: [[String: Any]] = []
        for unit in corpus.targets {
            let graph = unit.originalMetadataProjection()
            let sources = unit.sourceLocators
            let groups = unit.groups.map(\.groupID)
            try checks.expect(graph.links.count == unit.completeRelationshipCount,
                              "Complete original projected graph for book \(unit.bookID)")
            try checks.expect(unit.anchoredOccurrences.count == unit.anchoredOccurrenceCount,
                              "Complete original anchored occurrences for book \(unit.bookID)")
            try checks.expect(Set(graph.links.map(\.groupID)) == Set(groups),
                              "Complete original selected-work identities for book \(unit.bookID)")
            try checks.compare(graph, sources: sources,
                selections: [[], groups, Array(groups.reversed()), Array(groups.prefix(3)),
                             Array(groups.prefix(128)), [groups[0], groups[0], "unavailable"]],
                label: "full-v40-book-\(unit.bookID)")
            benchmarks.append(try studyBenchmark(unit, graph: graph, checks: &checks))
        }
        let result: [String: Any] = [
            "status": "PASS", "assertions": checks.assertions,
            "equivalence_graph_cases": checks.equivalenceCases,
            "production_metadata_cases": corpus.targets.count,
            "benchmarks": benchmarks, "native_ui_executed": false,
            "sqlite_service_reexecuted": false, "production_text_hydrated": false,
            "scope": "Original-controller equivalence and actual captured full-v40 metadata component timing"
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
