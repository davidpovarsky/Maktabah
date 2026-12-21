import Foundation

@main
struct CheckExternalLinks {
    @MainActor static func main() async throws {
        let reader = BackendCoordinator(initialBackend: .sefariaEmbedded)
        let source = TextLocator(backend: .sefariaEmbedded, workKey: "Bava Kamma", position: .canonicalRef("Bava_Kamma.2b.3"))
        let outbound = try reader.externalResources(for: source)
        precondition(outbound.map(\.provider) == [.sefaria, .yuTorah])
        precondition(outbound.map(\.url.path) == ["/Bava_Kamma.2b.3", "/daf/6023/2/b"])
        let legacy = BackendCoordinator(initialBackend: .sefaria)
        let bible = try legacy.externalResources(for: .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1")))
        precondition(bible.map(\.provider) == [.sefaria])
        precondition((try? legacy.externalResources(for: source)) == nil)
        for position: TextPosition in [.legacyLine(2), .canonicalRef("Bava Batra 2b"), .canonicalRef("Bava Kamma 2b\n")] {
            precondition((try? reader.externalResources(for: .init(backend: source.backend, workKey: source.workKey, position: position))) == nil)
        }
        let local = BackendCoordinator(initialBackend: .otzaria)
        precondition((try? local.externalResources(for: .init(backend: .otzaria, workKey: source.workKey, position: source.position))) == nil)
        print("PASS coordinator canonical provider attribution and backend isolation")
        typealias Engine = TorahExternalLinks
        let links = Engine.links(forSefariaReference: "Arakhin.33a.2")
        precondition(links.map(\.url.absoluteString) == [
            "https://www.sefaria.org/Arakhin.33a.2", "https://www.yutorah.org/daf/6039/33/a"
        ])
        precondition(Engine.links(forSefariaReference: "Genesis 1:1").count == 1)
        precondition(Engine.links(forSefariaReference: "https://example.org/a.2").isEmpty)
        precondition(Engine.tractates.count == 37)
        for (id, names) in Engine.tractates {
            for name in names {
                let url = Engine.link(.daf(tractate: name, page: 2, side: .b))!.url
                precondition(url.path == "/daf/\(id)/2/b")
                precondition(Engine.target(url) == .daf(tractate: names[0], page: 2, side: .b))
            }
        }
        for item: Engine.YUTorah in [.lecture(1201138), .teacher(80714), .series(4031),
                                      .category(234065), .search("תורה & +#?")] {
            precondition(Engine.target(Engine.link(item)!.url) == item)
        }
        for item: Engine.YUTorah in [.lecture(-1), .teacher(0), .series(Int.max), .search(" "),
                                      .daf(tractate: "Bava", page: 3, side: .a),
                                      .daf(tractate: "Shabbat", page: 0, side: .a)] {
            precondition(Engine.link(item) == nil)
        }
        for value in ["http://www.yutorah.org/lectures/1", "https://www.yutorah.org.evil.org/lectures/1",
                      "https://test@www.yutorah.org/lectures/2", "https://www.yutorah.org/daf/6039/33/c",
                      "https://www.yutorah.org/lectures/01", "https://www.yutorah.org/lectures/1?url=x"] {
            precondition(Engine.target(URL(string: value)!) == nil)
        }
        typealias RSS = YUTorahMetadata
        precondition(RSS.Filter.teacher(80714).feed?.query == "teacherID=80714")
        precondition(RSS.Filter.category(234065).feed?.query == "subcategoryID=234065")
        precondition(RSS.Filter.series(0).feed == nil)
        func item(_ id: Int) -> String {
            """
            <item><title>One &amp; Two</title><link>https://www.yutorah.org/lectures/\(id)/slug</link>
            <itunes:author>Speaker</itunes:author><itunes:summary><![CDATA[Summary]]></itunes:summary>
            <pubDate>Mon, 21 Dec 2026 09:02:03 GMT</pubDate><enclosure url="https://example.org/audio" /></item>
            """
        }
        func feed(_ content: String) -> Data {
            Data("<rss xmlns:itunes=\"urn:itunes\"><channel>\(content)</channel></rss>".utf8)
        }
        let rows = try RSS.parse(feed(item(1) + item(1) + item(2).replacingOccurrences(of: "www.yutorah.org", with: "bad.org")))
        precondition(rows.count == 1 && rows[0].provider == .yuTorah && rows[0].title == "One & Two")
        precondition(rows[0].speaker == "Speaker" && rows[0].summary == "Summary" && rows[0].url.path == "/lectures/1")
        precondition(rows[0].published == ISO8601DateFormatter().date(from: "2026-12-21T09:02:03Z"))
        let many = try RSS.parse(feed((1...102).map(item).joined()))
        precondition(many.count == 100)
        for bad in [Data("<rss>".utf8), Data(repeating: 65, count: 2_097_153),
                    Data("<!DOCTYPE rss [<!ENTITY x SYSTEM 'file:///invalid'>]><rss><channel/></rss>".utf8)] {
            precondition((try? RSS.parse(bad)) == nil)
        }
        print("PASS provider routes, aliases, reverse lookup, reference, date, metadata, bounds")
        if CommandLine.arguments.contains("--live") {
            let live = try await reader.recentYUTorahLessons(matching: .series(4031))
            precondition(!live.isEmpty && live.count <= 100 && live.first?.published != nil)
            print("PASS live series 4031", live.count)
        }
    }
}
