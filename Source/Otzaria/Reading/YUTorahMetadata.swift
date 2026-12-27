import Foundation
#if os(Linux)
import FoundationXML
#endif

enum YUTorahMetadata {
    enum Filter: Sendable {
        case teacher(Int), series(Int), category(Int)

        var feed: URL? {
            let (key, id): (String, Int)
            switch self {
            case .teacher(let value): (key, id) = ("teacherID", value)
            case .series(let value): (key, id) = ("seriesID", value)
            case .category(let value): (key, id) = ("subcategoryID", value)
            }
            guard (1...Int(Int32.max)).contains(id) else { return nil }
            return URL(string: "https://www.yutorah.org/rss/RecentAudioShiurim?\(key)=\(id)")
        }
    }

    enum Failure: Error { case invalidFilter, invalidResponse, invalidFeed }
    private static let byteLimit = 2_097_152

    #if !os(Linux)
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    /// Public metadata only. No cookies, credentials, redirects, media requests or disk cache.
    static func recent(_ filter: Filter) async throws -> [TorahExternalLink] {
        guard let url = filter.feed else { throw Failure.invalidFilter }
        let config = URLSessionConfiguration.ephemeral
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 25
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url == url,
              response.expectedContentLength <= byteLimit else { throw Failure.invalidResponse }
        var data = Data()
        for try await byte in bytes {
            guard data.count < byteLimit else { throw Failure.invalidResponse }
            data.append(byte)
        }
        return try parse(data)
    }

    #else
    // FoundationNetworking lacks URLSession.AsyncBytes. Keep the byte limit mandatory.
    static func recent(_ filter: Filter) async throws -> [TorahExternalLink] {
        throw LibraryBackendError.capabilityUnavailable
    }
    #endif

    static func parse(_ data: Data) throws -> [TorahExternalLink] {
        guard data.count <= byteLimit, let text = String(data: data, encoding: .utf8),
              !text.contains("\0"), !text.contains("<!DOCTYPE"), !text.contains("<!ENTITY") else {
            throw Failure.invalidFeed
        }
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = reader
        guard parser.parse(), parser.parserError == nil, reader.sawChannel, reader.stack.isEmpty else {
            throw Failure.invalidFeed
        }
        return reader.results
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var stack: [String] = []
        var sawChannel = false
        var results: [TorahExternalLink] = []
        private var fields: [String: String] = [:]
        private var seen: Set<Int> = []
        private let dateFormat: DateFormatter = {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            return format
        }()

        func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String] = [:]) {
            guard stack.count < 16 else { parser.abortParsing(); return }
            stack.append(element)
            if stack == ["rss", "channel"] { sawChannel = true }
            if stack == ["rss", "channel", "item"] { fields.removeAll(keepingCapacity: true) }
        }

        func parser(_ parser: XMLParser, foundCDATA block: Data) {
            self.parser(parser, foundCharacters: String(decoding: block, as: UTF8.self))
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard stack.count == 4, stack[2] == "item", let key = stack.last,
                  ["title", "link", "itunes:author", "itunes:summary", "description", "pubDate"].contains(key) else { return }
            guard fields[key, default: ""].utf8.count + string.utf8.count <= 16_384 else {
                parser.abortParsing()
                return
            }
            fields[key, default: ""] += string
        }

        func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
            defer { _ = stack.popLast() }
            guard stack == ["rss", "channel", "item"], results.count < 100,
                  let raw = field("link"), let url = URL(string: raw),
                  case let .lecture(id) = TorahExternalLinks.target(url),
                  let link = TorahExternalLinks.link(.lecture(id)),
                  let title = field("title"), let speaker = field("itunes:author"),
                  seen.insert(id).inserted else { return }
            let summary = field("itunes:summary") ?? field("description")
            results.append(link.lesson(title: String(title.prefix(256)), speaker: String(speaker.prefix(160)),
                                       summary: summary.map { String($0.prefix(280)) },
                                       published: field("pubDate").flatMap(dateFormat.date(from:))))
        }

        private func field(_ key: String) -> String? {
            guard let text = fields[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.contains("<"), !text.contains(">") else { return nil }
            return text
        }
    }
}
