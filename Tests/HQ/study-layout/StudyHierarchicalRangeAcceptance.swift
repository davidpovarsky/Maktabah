import Foundation

@main
struct StudyHierarchicalRangeAcceptance {
    static func main() throws {
        var checks: [[String: Any]] = []
        func check(_ name: String, _ value: Bool) {
            checks.append(["name": name, "passed": value])
        }
        let cases: [(String, String, Bool)] = [
            ("Genesis 1-2", "Genesis 1:1", true),
            ("Genesis 1-2", "Genesis 2:25", true),
            ("Genesis 1-2", "Genesis 3:1", false),
            ("Genesis 2-3", "Genesis 1:31", false),
            ("Genesis 1-Genesis 2", "Genesis 2:3", true),
            ("Genesis 1-2", "Exodus 1:1", false),
            ("Genesis 2-1", "Genesis 1:1", false),
            ("Genesis 1-2", "Genesis", false),
            ("Genesis 1:1-2", "Genesis 1", false),
            ("Rashi on Genesis 1:1-2", "Rashi on Genesis 1:1:1", true),
            ("Rashi on Genesis 1:1-2", "Rashi on Genesis 1:2:9", true),
            ("Rashi on Genesis 1:1-2", "Rashi on Genesis 1:3:1", false),
            ("Rashi on Genesis 1:1-2", "Rashi on Genesis 2:1:1", false),
            ("Rashi on Genesis 1:31-2:3", "Rashi on Genesis 1:31:2", true),
            ("Rashi on Genesis 1:31-2:3", "Rashi on Genesis 2:3:7", true),
            ("Rashi on Genesis 1:31-2:3", "Rashi on Genesis 1:30:99", false),
            ("Rashi on Genesis 1:31-2:3", "Rashi on Genesis 2:4:1", false),
            ("Rashi on Genesis 1:31-2:3", "Ramban on Genesis 2:3:1", false),
            ("Berakhot 2a-2b", "Berakhot 2a:1", true),
            ("Berakhot 2a-2b", "Berakhot 2b:42", true),
            ("Berakhot 2a-2b", "Berakhot 3a:1", false),
            ("Berakhot 2b-3a", "Berakhot 2a:40", false),
            ("Complex Work, Node 2:1-4", "Complex Work, Node 2:3:1", true),
            ("Complex Work, Node 2:1-4", "Complex Work, Other Node 2:3:1", false),
            ("Genesis_1-2", "Genesis.2.3", true),
            ("Genesis 0-2", "Genesis 1:1", false),
            ("Genesis 1-999999999999999999999999", "Genesis 1:1", false),
            ("Genesis 1:31-2:3", "Genesis 2:2", true),
            ("Genesis 1:31-2:3", "Genesis 2:4", false),
            ("Genesis 1:1", "Genesis 1:10", false),
            ("Genesis 1", "Genesis 1:2", true),
            ("Genesis 1", "Genesis 10:2", false)
        ]
        for (range, segment, expected) in cases {
            check("\(range) contains \(segment) == \(expected)",
                  LibraryStudyReferenceCoverage.contains(range, segment: segment) == expected)
        }

        func locator(_ backend: BackendID, _ work: String, _ ref: String) -> TextLocator {
            .init(backend: backend, workKey: work, position: .canonicalRef(ref))
        }
        func segment(_ backend: BackendID, _ work: String, _ ref: String) -> LibraryTextSegment {
            .init(locator: locator(backend, work, ref), heRef: nil,
                  primaryText: "טקסט \(ref) אֱלֹהִים", translation: "Text \(ref)")
        }
        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            let other: BackendID = backend == .sefaria ? .sefariaEmbedded : .sefaria
            let sourceSegments = ["Genesis 1:1", "Genesis 1:31", "Genesis 2:1", "Genesis 3:1"]
                .map { segment(backend, "Genesis", $0) }
            let originalSection = LibraryTextSection(
                locator: locator(backend, "Genesis", "Genesis 1"), displayRef: "Genesis 1",
                heRef: nil, segments: sourceSegments, previous: nil, next: nil,
                versions: [], links: [], origin: .offline)
            let related = LibraryRelatedSource(
                locator: locator(backend, "Rashi on Genesis", "Rashi on Genesis 1:1-2"),
                displayRef: "Rashi on Genesis 1:1-2", heRef: nil, category: "Commentary",
                type: "commentary", collectiveTitle: "Rashi", heCollectiveTitle: nil,
                primaryText: nil, translation: nil, versionTitle: "Original target edition",
                heVersionTitle: nil, license: nil, anchorRefs: ["Genesis 1-2"])
            let graph = LibraryStudyGraphMapper.graph(for: originalSection, sources: [related])
            check("\(backend) maps source chapter-range to all three exact descendants",
                  graph.links.count == 1 && graph.links.first?.sourceLocators == Array(sourceSegments.prefix(3)).map(\.locator))
            check("\(backend) keeps original relationship identity and target edition",
                  graph.links.first?.id == related.id && graph.links.first?.source == related)
            check("\(backend) leaves no valid chapter-range relationship unanchored", graph.unanchoredSources.isEmpty)

            let target = LibraryStudyLink(id: related.id,
                sourceLocators: Array(sourceSegments.prefix(3)).map(\.locator),
                targetLocators: [related.locator], source: related)
            let targets = [
                segment(backend, "Rashi on Genesis", "Rashi on Genesis 1:1:1"),
                segment(backend, "Rashi on Genesis", "Rashi on Genesis 1:1:2"),
                segment(backend, "Rashi on Genesis", "Rashi on Genesis 1:2:1"),
                segment(backend, "Rashi on Genesis", "Rashi on Genesis 1:3:1"),
                segment(backend, "Other Work", "Rashi on Genesis 1:2:2"),
                segment(other, "Rashi on Genesis", "Rashi on Genesis 1:2:3")
            ]
            let targetSection = LibraryTextSection(locator: related.locator, displayRef: related.displayRef,
                heRef: nil, segments: targets, previous: nil, next: nil,
                versions: [], links: [], origin: .offline)
            let selected = LibraryStudyGraphMapper.targetSegments(in: targetSection, for: target)
            check("\(backend) hydrates only the three original in-range target descendants",
                  selected == Array(targets.prefix(3)))
            check("\(backend) retains complete original Hebrew/translation bytes and canonical locators",
                  selected.map(\.primaryText) == Array(targets.prefix(3)).map(\.primaryText)
                  && selected.map(\.translation) == Array(targets.prefix(3)).map(\.translation)
                  && selected.map(\.locator) == Array(targets.prefix(3)).map(\.locator))
            check("\(backend) rejects neighbour, foreign work and the other Sefaria provider",
                  !selected.contains(targets[3]) && !selected.contains(targets[4]) && !selected.contains(targets[5]))
        }
        let failed = checks.filter { !($0["passed"] as! Bool) }
        let result: [String: Any] = ["checks": checks, "total": checks.count,
            "passed": checks.count - failed.count, "failed": failed.count,
            "native_ui_executed": false, "live_engine_executed": false]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        exit(failed.isEmpty ? 0 : 1)
    }
}
