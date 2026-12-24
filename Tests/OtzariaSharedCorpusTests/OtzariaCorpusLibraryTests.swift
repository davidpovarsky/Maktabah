import Foundation
import Testing
import TorahInspectorCore
@testable import OtzariaSharedCorpus

@Suite("Library services of the shared Otzaria reader")
struct OtzariaCorpusLibraryTests {
    @Test("A book is found on its shelf, described and opened through the registry")
    func catalogToText() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: true)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let registry = TorahProviderRegistry()
        try await registry.register(reader.providerRegistration(attribution: .init(title: "Fixture")))

        let found = try await registry.works(matching: "ספר מקור", providerID: "otzaria")
        let match = try #require(found.matches.first)
        #expect(match.work.workID.utf8.elementsEqual(ReaderFixture.stableBook.utf8))
        #expect(match.shelves == ["תורה"])
        let metadata = try #require(try await registry.workMetadata(for: match.work))
        #expect(metadata.title == "ספר מקור")
        #expect(metadata.categories == ["תורה"])

        let structure = try #require(try await registry.navigation(for: match.work).first)
        // Line 1 does not exist: the heading covers lines 0 and 2.
        #expect(structure.units.map(\.reference) == ["otzaria:range:v1:1:0:2"])
        let text = try await registry.read(.init(reference: structure.units[0].reference), providerID: "otzaria")
        #expect(text.document.segments.count == 2)
        await reader.retire()
    }

    @Test("An agent reads the whole commentary through the Kit, offline")
    func wholeCommentary() async throws {
        let fixture = try await ReaderFixture.make(splitCompressed: true)
        defer { fixture.remove() }
        let reader = OtzariaCorpusReader(access: fixture.access())
        let registry = TorahProviderRegistry()
        try await registry.register(reader.providerRegistration(attribution: .init(title: "Fixture")))
        let source = try await registry.read(.init(reference: "otzaria:v1:1:0"), providerID: "otzaria").source
        #expect(try await registry.relatedGroups(for: source).map(\.title) == ["פירוש"])
        let page = try await registry.relatedText(.init(source: source))
        #expect(page.entries.map(\.text) == ["פירוש ממשי"])
        #expect(page.entries.map(\.isWhole) == [true])
        await reader.retire()
    }

    private func entry(_ id: Int, parent: Int? = nil, _ title: String, line: Int?) -> OtzariaTOCEntry {
        .init(id: id, bookId: 7, parentId: parent, title: title, level: parent == nil ? 0 : 1,
              lineId: nil, lineIndex: line, hasChildren: false)
    }

    private func contents(_ entries: [OtzariaTOCEntry], lines: [Int]) throws -> [TorahTableNode] {
        try OtzariaCorpusContents(
            book: .init(id: 7, title: "ספר", categoryId: 1, orderIndex: 0, totalLines: lines.count,
                        shortDescription: nil, filePath: nil, fileType: "txt", isBaseBook: true,
                        hasTeamim: false, hasNekudot: false, hasLinks: false),
            entries: entries, lines: lines).nodes()
    }

    @Test("Headings cover every line once, with nothing missing and nothing repeated")
    func headingsCoverTheBook() throws {
        let lines = Array(0..<3_500).filter { $0 % 7 != 3 }
        let nodes = try contents([
            entry(1, "פרק א", line: 5), entry(2, parent: 1, "משנה א", line: 8), entry(3, parent: 1, "משנה ב", line: 20),
            entry(4, "פרק ב", line: 40), entry(5, "בלי שורה", line: nil)
        ], lines: lines)
        #expect(nodes.map(\.title) == ["ספר", "פרק א", "פרק ב"])
        let units = TorahNavigationStructure(id: "toc", title: "ספר", nodes: nodes).units
        var covered: [Int] = []
        for unit in units {
            let address = try OtzariaCorpusAddress(reference: unit.reference)
            #expect(lines.contains(address.startLine) && lines.contains(address.endLine))
            covered += lines.filter { (address.startLine...address.endLine).contains($0) }
        }
        #expect(covered == lines)
        // A chapter longer than one read opens in parts.
        #expect(nodes.last?.children.count == 4)
        #expect(nodes[1].reference == "otzaria:range:v1:7:5:39")
    }

    @Test("A book without headings is still readable, and an empty one gives nothing")
    func withoutHeadings() throws {
        #expect(try contents([], lines: [0, 1, 2]).map(\.reference) == ["otzaria:range:v1:7:0:2"])
        #expect(try contents([entry(1, "פרק", line: 0)], lines: []).isEmpty)
    }
}
