import Foundation

/// Outbound links have no TextLocator or edition identity.
struct TorahExternalLink: Equatable, Sendable {
    enum Provider: String, Sendable { case yuTorah = "YUTorah", sefaria = "Sefaria" }
    let provider: Provider
    let url: URL
    let title: String
    let speaker: String?
    let summary: String?
    let published: Date?

    fileprivate init(_ provider: Provider, _ url: URL, _ title: String,
                     speaker: String? = nil, summary: String? = nil, published: Date? = nil) {
        self.provider = provider
        self.url = url
        self.title = title
        self.speaker = speaker
        self.summary = summary
        self.published = published
    }

    func lesson(title: String, speaker: String, summary: String?, published: Date?) -> Self {
        Self(provider, url, title, speaker: speaker, summary: summary, published: published)
    }
}

enum TorahExternalLinks {
    enum Side: String, Sendable { case a, b }
    enum YUTorah: Equatable, Sendable {
        case lecture(Int), teacher(Int), series(Int), category(Int), search(String)
        case daf(tractate: String, page: Int, side: Side)
    }

    // Only explicit provider mappings. The first spelling is used for reverse lookup.
    static let tractates: [Int: [String]] = [
        6004: ["Berachot", "Berakhot", "ברכות"], 6005: ["Shabbat", "שבת"],
        6006: ["Eruvin", "עירובין"], 6007: ["Pesachim", "פסחים"],
        6008: ["Shekalim", "שקלים"], 6009: ["Yoma", "יומא"],
        6010: ["Succah", "Sukkah", "סוכה"], 6011: ["Beitza", "Beitzah", "ביצה"],
        6012: ["Rosh Hashana", "Rosh Hashanah", "ראש השנה"], 6040: ["Taanit", "תענית"],
        6013: ["Megilla", "Megillah", "מגילה"], 6014: ["Moed Katan", "מועד קטן"],
        6015: ["Chagiga", "Chagigah", "חגיגה"], 6016: ["Yevamot", "יבמות"],
        6017: ["Ketuvot", "כתובות"], 6018: ["Nedarim", "נדרים"],
        6019: ["Nazir", "נזיר"], 6020: ["Sotah", "סוטה"],
        6021: ["Gittin", "גיטין"], 6022: ["Kiddushin", "קידושין"],
        6023: ["Bava Kamma", "בבא קמא"], 6024: ["Bava Metzia", "בבא מציעא"],
        6025: ["Bava Batra", "בבא בתרא"], 6026: ["Sanhedrin", "סנהדרין"],
        6027: ["Makot", "Makkot", "מכות"], 6028: ["Shevuot", "שבועות"],
        6029: ["Avoda Zara", "Avodah Zarah", "עבודה זרה"], 6030: ["Horayot", "הוריות"],
        6031: ["Zevachim", "זבחים"], 6032: ["Menachot", "מנחות"],
        6033: ["Chullin", "Chulin", "חולין"], 6034: ["Bechorot", "Bekhorot", "בכורות"],
        6039: ["Arachin", "Arakhin", "ערכין"], 6035: ["Temura", "Temurah", "תמורה"],
        6036: ["Keritut", "כריתות"], 6037: ["Me'ila", "Meilah", "מעילה"],
        6038: ["Nidah", "Niddah", "נדה"]
    ]

    /// Use a provider reference from the resolved source, never a row number or a display title.
    static func links(forSefariaReference input: String) -> [TorahExternalLink] {
        guard input.utf8.count <= 512 else { return [] }
        let ref = SefariaRef.canonicalInput(input)
        let work = SefariaRef.inferredWorkKey(from: ref)
        let address = String(ref.dropFirst(work.count + 1))
        guard work.range(of: #"^[\p{L}\p{M}0-9][\p{L}\p{M}0-9 ',״׳-]*$"#, options: .regularExpression) != nil,
              address.range(of: #"^[1-9][0-9]*[ab]?(?::[1-9][0-9]*)*$"#, options: .regularExpression) != nil,
              let url = URL(string: "https://www.sefaria.org")?.appendingPathComponent(
                work.replacingOccurrences(of: " ", with: "_") + "." + address.replacingOccurrences(of: ":", with: ".")
              ) else { return [] }
        var result = [TorahExternalLink(.sefaria, url, ref)]
        if let daf = address.split(separator: ":").first, let last = daf.last,
           let side = Side(rawValue: String(last)), let page = Int(daf.dropLast()),
           let link = link(.daf(tractate: work, page: page, side: side)) {
            result.append(link)
        }
        return result
    }

    static func link(_ target: YUTorah) -> TorahExternalLink? {
        let path: String
        let id: Int
        switch target {
        case .lecture(let value): (path, id) = ("lectures", value)
        case .teacher(let value): (path, id) = ("teachers", value)
        case .category(let value): (path, id) = ("categories", value)
        case .series(let value): (path, id) = ("series", value)
        case let .daf(name, page, side):
            let matches = tractates.filter { $0.value.contains(name) }
            guard matches.count == 1, let code = matches.first?.key, (2...176).contains(page),
                  let url = URL(string: "https://www.yutorah.org/daf/\(code)/\(page)/\(side.rawValue)") else { return nil }
            return .init(.yuTorah, url, "\(name) \(page)\(side.rawValue)")
        case .search(let text):
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf8.count <= 512,
                  text.rangeOfCharacter(from: .controlCharacters) == nil,
                  let encoded = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
                  let url = URL(string: "https://www.yutorah.org/search?s=" + encoded) else { return nil }
            return .init(.yuTorah, url, text)
        }
        guard (1...Int(Int32.max)).contains(id),
              let url = URL(string: "https://www.yutorah.org/\(path)/\(id)") else { return nil }
        return .init(.yuTorah, url, "YUTorah \(id)")
    }

    /// An RSS slug is discarded. Never follow a supplied URL.
    static func target(_ url: URL) -> YUTorah? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.host == "www.yutorah.org", parts.port == nil,
              parts.user == nil, parts.password == nil, parts.fragment == nil else { return nil }
        if parts.path == "/search", let items = parts.queryItems, items.count == 1,
           items.first?.name == "s", let text = items.first?.value, link(.search(text)) != nil { return .search(text) }
        let segments = parts.percentEncodedPath.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        guard parts.query == nil, segments.count >= 2, let id = Int(segments[1]),
              String(id) == segments[1], (1...Int(Int32.max)).contains(id) else { return nil }
        switch (segments[0], segments.count) {
        case ("lectures", 2), ("lectures", 3): return .lecture(id)
        case ("teachers", 2): return .teacher(id)
        case ("series", 2): return .series(id)
        case ("categories", 2): return .category(id)
        case ("daf", 4):
            guard let name = tractates[id]?.first, let page = Int(segments[2]),
                  String(page) == segments[2], (2...176).contains(page),
                  let side = Side(rawValue: String(segments[3])) else { return nil }
            return .daf(tractate: name, page: page, side: side)
        default: return nil
        }
    }
}

/// Outbound navigation is separate from the backend's internal related texts.
extension BackendCoordinator {
    /// Pure local lookup. Only a provider-owned canonical reference can identify a source.
    func externalResources(for locator: TextLocator) throws -> [TorahExternalLink] {
        guard locator.backend == activeBackendID, !isTransitioning,
              locator.backend == .sefaria || locator.backend == .sefariaEmbedded else {
            throw LibraryBackendError.capabilityUnavailable
        }
        guard case let .canonicalRef(input) = locator.position,
              input.utf8.count <= 512, locator.workKey.utf8.count <= 512,
              !locator.workKey.isEmpty, !input.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              SefariaRef.inferredWorkKey(from: input) == SefariaRef.canonicalInput(locator.workKey) else {
            throw LibraryBackendError.invalidLocator
        }
        return TorahExternalLinks.links(forSefariaReference: input)
    }

    /// An explicit provider feed is never represented as a match for a reader location.
    func recentYUTorahLessons(matching filter: YUTorahMetadata.Filter) async throws -> [TorahExternalLink] {
        try Task.checkCancellation()
        return try await YUTorahMetadata.recent(filter)
    }
}
