import Foundation
import SQLite3
import Testing
@testable import OtzariaSharedCorpus

private typealias Graph = CatalogGraphReviewProvider
private let catalog = "54289733f04044e121a74add5a7ef03bdf4b7dbd8d864e880cf85b60409799c1"
private let reviewRoot = ProcessInfo.processInfo.environment["CATALOG14_INTERNAL_REVIEW_DIRECTORY"]

@Suite struct CatalogGraphReviewTests {
    @Test func absentAndUntrustedAttachments() throws {
        #expect(try Graph(reviewFile: nil, overlay: .citations, catalogSHA256: catalog,
                          readableEditions: [], isCurrent: { true }) == nil)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("untrusted".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(throws: Graph.Failure.invalidOverlay) {
            _ = try Graph(reviewFile: file, overlay: .topics, catalogSHA256: catalog,
                          readableEditions: [], isCurrent: { true })
        }
        #expect(throws: Graph.Failure.staleGeneration) {
            _ = try Graph(reviewFile: file, overlay: .citations, catalogSHA256: "other",
                          readableEditions: [], isCurrent: { true })
        }
    }

    @Test(.enabled(if: reviewRoot != nil), arguments: ["links-final", "review-spans"])
    func pinnedOverlay(name: String) throws {
        let root = URL(fileURLWithPath: try #require(reviewRoot))
        try verify(root.appendingPathComponent(name + ".sqlite"), name == "links-final" ? .citations : .topics)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["CATALOG14_SIDECAR_DIRECTORY"] != nil))
    func sidecarReview() throws {
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["CATALOG14_SIDECAR_DIRECTORY"]))
        let sidecar = root.appendingPathComponent("review-sidecar.sqlite")
        #expect(throws: Graph.Failure.invalidOverlay) {
            _ = try Graph(reviewFile: sidecar, overlay: .topics, catalogSHA256: catalog,
                          readableEditions: [], isCurrent: { true })
        }
        try verify(root.appendingPathComponent("links-final.sqlite"), .citations)
        try verify(sidecar, .topicSidecar)
    }

    private func verify(_ file: URL, _ overlay: Graph.Overlay) throws {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        try #require(sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        let db = try #require(handle)
        func select(_ sql: String, _ count: Int) throws -> [[String]] {
            let query = try OtzariaSQLiteStatement(database: db, sql: sql)
            var result = [[String]]()
            while try query.step() {
                result.append(try (0..<count).map { i in try #require(query.columnString(Int32(i))) })
            }
            return result
        }

        let editions = Set(try select("SELECT edition FROM editions", 1).map { $0[0] })
        var live = true
        let graph = try #require(try Graph(reviewFile: file, overlay: overlay, catalogSHA256: catalog,
                                       readableEditions: editions, isCurrent: { live }))
        let pairs = try select("""
            SELECT s.edition,e.ra,t.edition,e.rb,p.textSHA,q.textSHA,e.provenance
            FROM edges e JOIN resolution s ON s.work=e.a AND s.ref=e.ra
            JOIN resolution t ON t.work=e.b AND t.ref=e.rb
            JOIN endpoint p ON p.id=s.point JOIN endpoint q ON q.id=t.point
            WHERE s.status='exact' AND t.status='exact'
            """, 7)
        try #require(pairs.count == 164)
        #expect(Set(pairs.map { $0[6] }).count == 20)
        for p in pairs {
            let forward = try graph.links(from: p[0], reference: p[1], to: p[2])
            let reverse = try graph.links(from: p[2], reference: p[3], to: p[0])
            #expect(forward.contains { $0.direction == "forward" && $0.reference == p[3]
                && $0.textSHA256 == p[5] && $0.provenance == p[6] })
            #expect(reverse.contains { $0.direction == "reverse" && $0.reference == p[1]
                && $0.textSHA256 == p[4] && $0.provenance == p[6] })
        }
        let p = pairs[0]
        let restricted = try #require(try Graph(reviewFile: file, overlay: overlay, catalogSHA256: catalog,
                                            readableEditions: [p[0]], isCurrent: { true }))
        #expect(try restricted.links(from: p[0], reference: p[1], to: p[2]).isEmpty)
        #expect(try restricted.links(from: p[2], reference: p[3], to: p[0]).isEmpty)
        if overlay != .citations {
            try checkTopics(graph, select, sidecar: overlay == .topicSidecar)
        } else {
            #expect(try graph.topics(edition: p[0], reference: p[1]).isEmpty)
        }
        live = false
        #expect(throws: Graph.Failure.staleGeneration) {
            _ = try graph.links(from: p[0], reference: p[1], to: p[2])
        }
    }

    private func checkTopics(_ graph: Graph, _ select: (String, Int) throws -> [[String]], sidecar: Bool) throws {
        let refs = try select("""
            SELECT DISTINCT topic,edition,ref FROM about JOIN resolution USING(work,ref)
            WHERE status='exact'
            """, 3)
        #expect(refs.count == (sidecar ? 5052 : 5302))
        for r in refs {
            try #require(graph.topics(edition: r[1], reference: r[2]).contains(r[0]))
            try #require(graph.references(topic: r[0], edition: r[1]).contains(r[2]))
        }
        let edges = try select("SELECT src,dst,kind FROM topic_edge ", 3)
        try #require(edges.count == 10294)
        for e in edges {
            let outgoing = try graph.related(to: e[0])
            let incoming = try graph.related(to: e[1])
            #expect(outgoing.contains { $0.direction == "out" && $0.topic == e[1] && $0.kind == e[2] })
            #expect(incoming.contains { $0.direction == "in" && $0.topic == e[0] && $0.kind == e[2] })
        }
        let spans = try select("""
            SELECT DISTINCT s.topic,p.edition,s.ref,p.ref FROM span_point s JOIN endpoint p ON p.id=s.point
            WHERE position=0
            """, 4)
        #expect(spans.count == (sidecar ? 2307 : 2519))
        for s in spans {
            let span = try graph.span(topic: s[0], edition: s[1], range: s[2])
            try #require(span.first == s[3])
            let matches = try graph.covering(edition: s[1], reference: s[3])
            try #require(matches.contains { $0.topic == s[0] && $0.range == s[2] })
        }
        let rejected = try select("""
            SELECT topic,edition,ref FROM rejected_span JOIN requested_span USING(evidence,ref)
            """, 3)
        #expect(rejected.count == (sidecar ? 313 : 410))
        for r in rejected {
            try #require(graph.span(topic: r[0], edition: r[1], range: r[2]).isEmpty)
        }
    }
}
