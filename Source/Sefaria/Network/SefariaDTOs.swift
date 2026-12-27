import Foundation

/// Additive strict metadata view. Ordinary reader DTOs retain their existing
/// tolerant/default semantics; shared sources opt in to this exact contract.
struct SefariaExactReferenceDTO: Decodable, Sendable {
    let isRef: Bool
    let normalized: String
    let hebrew: String?
    let urlRef: String?
    let indexTitle: String
    let nodeType: String
    let depth: Int
    let startIndexes: [Int]
    let endIndexes: [Int]
    let navigation: Navigation

    enum CodingKeys: String, CodingKey {
        case isRef = "is_ref", normalized, hebrew, urlRef = "url_ref"
        case indexTitle = "index_title", nodeType = "node_type", depth
        case startIndexes = "start_indexes", endIndexes = "end_indexes"
        case navigation = "navigation_refs"
    }

    struct Navigation: Decodable, Sendable {
        let shortestPathToRoot: [String]
        let firstSubref: String?
        let lastSubref: String?
        let nextSegmentRef: String?
        let previousSectionRef: String?
        let nextSectionRef: String?

        enum CodingKeys: String, CodingKey {
            case shortestPathToRoot = "shortest_path_to_root"
            case firstSubref = "first_subref", lastSubref = "last_subref"
            case nextSegmentRef = "next_segment_ref"
            case previousSectionRef = "prev_section_ref", nextSectionRef = "next_section_ref"
        }
    }

    var isSegment: Bool { startIndexes.count == depth }
    var isSection: Bool { startIndexes.count == depth - 1 }

    func validate(reference: String) throws {
        guard isRef, SefariaExactIdentity.equal(normalized, reference),
              ["JaggedArrayNode", "DictionaryEntryNode"].contains(nodeType),
              (1...32).contains(depth), isSegment || isSection,
              startIndexes == endIndexes, startIndexes.allSatisfy({ $0 > 0 }),
              SefariaExactIdentity.isValid(indexTitle),
              hebrew.map({ SefariaExactIdentity.isValid($0) }) ?? true,
              urlRef.map({ SefariaExactIdentity.isValid($0) }) ?? true,
              navigation.shortestPathToRoot.count <= 64,
              navigation.shortestPathToRoot.allSatisfy({ SefariaExactIdentity.isValid($0) }),
              [navigation.firstSubref, navigation.lastSubref, navigation.nextSegmentRef,
               navigation.previousSectionRef, navigation.nextSectionRef].allSatisfy({
                  $0.map { SefariaExactIdentity.isValid($0) } ?? true
              }) else { throw SefariaExactIdentity.invalidResponse }
        if isSegment {
            guard let section = navigation.shortestPathToRoot.last,
                  !SefariaExactIdentity.equal(section, normalized) else {
                throw SefariaExactIdentity.invalidResponse
            }
        }
    }

    func sectionReference() throws -> String {
        if isSection { return normalized }
        guard isSegment, let section = navigation.shortestPathToRoot.last else {
            throw SefariaExactIdentity.invalidResponse
        }
        return section
    }
}

/// The original version endpoint includes the canonical index title as well as
/// the existing SefariaVersion. Do not erase family through generic .metadata.
struct SefariaExactVersionDTO: Decodable, Sendable {
    let bookTitle: String
    let version: SefariaVersion

    enum CodingKeys: String, CodingKey { case title }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        bookTitle = try values.decode(String.self, forKey: .title)
        version = try SefariaVersion(from: decoder)
    }
}

struct SefariaExactSearchStatusDTO: Decodable, Sendable {
    let timedOut: Bool
    let shards: Shards
    enum CodingKeys: String, CodingKey { case timedOut = "timed_out", shards = "_shards" }
    struct Shards: Decodable, Sendable { let failed: Int }
}

/// The SAME HTTP client returns decoded JSON. These checks bound further
/// processing/publication after receipt and decoding; they are not a streaming
/// or transport-memory limit. No second JSON parser or HTTP client is created.
enum SefariaExactPayload {
    static func data(_ value: SefariaJSONValue, maximumBytes: Int) throws -> Data {
        var remaining = maximumBytes
        var nodes = 0
        func inspect(_ value: SefariaJSONValue, depth: Int) throws {
            try Task.checkCancellation()
            nodes += 1
            guard nodes <= 16_384, depth <= 32 else { throw SefariaExactIdentity.invalidResponse }
            switch value {
            case .string(let string):
                guard string.utf8.count <= remaining else { throw SefariaExactIdentity.invalidResponse }
                remaining -= string.utf8.count
            case .array(let values):
                guard values.count <= 16_384 else { throw SefariaExactIdentity.invalidResponse }
                for value in values { try inspect(value, depth: depth + 1) }
            case .object(let values):
                guard values.count <= 4_096 else { throw SefariaExactIdentity.invalidResponse }
                for (key, value) in values {
                    guard key.utf8.count <= remaining else { throw SefariaExactIdentity.invalidResponse }
                    remaining -= key.utf8.count
                    try inspect(value, depth: depth + 1)
                }
            case .number(let number):
                guard number.isFinite else { throw SefariaExactIdentity.invalidResponse }
            case .bool, .null: break
            }
        }
        try inspect(value, depth: 0)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(value)
        guard data.count <= maximumBytes else { throw SefariaExactIdentity.invalidResponse }
        try Task.checkCancellation()
        return data
    }

    static func requireNoWarnings(_ value: SefariaJSONValue) throws {
        guard case .object(let object) = value, object["error"] == nil else {
            throw SefariaExactIdentity.invalidResponse
        }
        switch object["warnings"] {
        case nil, .some(.null): break
        case .some(.array(let values)) where values.isEmpty: break
        default: throw SefariaExactIdentity.invalidResponse
        }
    }
}

struct SefariaTextsV3DTO: Codable, Sendable {
    var versions: [SefariaVersion]
    let ref: String
    let heRef: String?
    let sectionRef: String
    let next: String?
    let prev: String?
    let indexTitle: String
    var textDepth: Int?
    var sectionNames: [String]?
    var addressTypes: [String]?
    var isDependant: Bool?

    func section(origin: LibraryTextSection.Origin) -> SefariaSection {
        let schema = SefariaRef.commentarySchema(depth: textDepth, names: sectionNames, types: addressTypes)
        return SefariaSection(ref: ref, heRef: heRef, sectionRef: sectionRef, indexTitle: indexTitle,
            next: next, prev: prev, versions: versions, linksBySegment: [], origin: origin,
            commentarySchema: isDependant == false ? false : schema)
    }
}

struct SefariaNameDTO: Decodable, Sendable {
    let isRef: Bool?
    let ref: String?
    let completions: [String]?
    var index: String?

    enum CodingKeys: String, CodingKey { case isRef = "is_ref", ref, completions, index }
}

struct SefariaTOCEntryDTO: Codable, Sendable {
    let category: String?
    let heCategory: String?
    let title: String?
    let heTitle: String?
    let contents: [SefariaTOCEntryDTO]

    enum CodingKeys: String, CodingKey { case category, heCategory, title, heTitle, contents }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        category = try values.decodeIfPresent(String.self, forKey: .category)
        heCategory = try values.decodeIfPresent(String.self, forKey: .heCategory)
        title = try values.decodeIfPresent(String.self, forKey: .title)
        heTitle = try values.decodeIfPresent(String.self, forKey: .heTitle)
        contents = try values.decodeIfPresent([Self].self, forKey: .contents) ?? []
    }
}

struct SefariaSearchBody: Encodable, Sendable {
    let query: String
    let type = "text"
    let field: String
    let start: Int
    let size: Int
    let slop: Int
    let sortMethod: String
    let sortFields: [String]
    let sortReverse: Bool
    let sortScoreMissing = 0.04
    let sourceProjection = true
    let filters: [String]
    let filterFields: [String]
    let aggregations: [String] = []

    init(
        query: String,
        start: Int,
        size: Int,
        filters: [String] = [],
        options: LibrarySearchOptions = LibrarySearchOptions()
    ) {
        self.query = query
        self.start = start
        self.size = size
        let containsHebrew = query.unicodeScalars.contains { (0x0590...0x05FF).contains(Int($0.value)) }
        field = options.matchMode == .hebrewLemmatized && containsHebrew
            ? "naive_lemmatizer"
            : "exact"
        slop = max(0, options.wordDistance)
        switch options.sortOrder {
        case .relevance:
            sortMethod = "score"
            sortFields = ["pagesheetrank"]
        case .canonical:
            sortMethod = "sort"
            sortFields = ["order"]
        case .chronological:
            sortMethod = "sort"
            sortFields = ["comp_date"]
        }
        sortReverse = options.reverseSort
        self.filters = filters
        self.filterFields = Array(repeating: "path", count: filters.count)
    }

    enum CodingKeys: String, CodingKey {
        case query, type, field, start, size, slop, filters
        case sortMethod = "sort_method"
        case sortFields = "sort_fields"
        case sortReverse = "sort_reverse"
        case sortScoreMissing = "sort_score_missing"
        case sourceProjection = "source_proj"
        case filterFields = "filter_fields"
        case aggregations = "aggs"
    }
}

struct SefariaSearchResponseDTO: Decodable, Sendable {
    struct Hits: Decodable, Sendable {
        struct Total: Decodable, Sendable {
            let value: Int
            let relation: String?

            enum CodingKeys: String, CodingKey {
                case value, relation
            }

            init(from decoder: Decoder) throws {
                if let single = try? decoder.singleValueContainer(),
                   let integer = try? single.decode(Int.self), integer >= 0 {
                    self.value = integer
                    self.relation = nil
                    return
                }
                if let container = try? decoder.container(keyedBy: CodingKeys.self),
                   let integer = try? container.decodeIfPresent(Int.self, forKey: .value), integer >= 0 {
                    self.value = integer
                    // Only the plain number above is exact without a word about it.
                    self.relation = try container.decodeIfPresent(String.self, forKey: .relation) ?? "unknown"
                    return
                }
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                    debugDescription: "Search total must contain an explicit nonnegative integer; unknown is not zero"))
            }
        }
        let total: Total
        let hits: [Hit]
    }
    struct Hit: Decodable, Sendable {
        struct Source: Decodable, Sendable {
            let ref: String
            let heRef: String?
            let title: String?
            let indexTitle: String?
            let path: String?
            let version: String?
            let lang: String?
            let content: String?
            let exact: String?
            let naiveLemmatizer: String?
            /// False for a translation. `lang` cannot tell: it is only "he" or "en", and Yiddish is "he".
            let isPrimary: Bool?

            enum CodingKeys: String, CodingKey {
                case ref, heRef, title, path, version, lang, content, exact, isPrimary
                case indexTitle = "index_title"
                case naiveLemmatizer = "naive_lemmatizer"
            }
        }
        let score: Double?
        let source: Source
        let highlight: [String: [String]]?
        enum CodingKeys: String, CodingKey { case score = "_score", source = "_source", highlight }
    }
    let hits: Hits
    /// The service gave up before it had looked everywhere.
    let timedOut: Bool?
    let shards: SefariaExactSearchStatusDTO.Shards?
    /// Out of time, or a part of the index failed: what was not found may still exist.
    var isUnfinished: Bool { timedOut == true || (shards?.failed ?? 0) > 0 }
    enum CodingKeys: String, CodingKey { case hits, timedOut = "timed_out", shards = "_shards" }
}

struct SefariaRelatedDTO: Decodable, Sendable {
    let links: [SefariaLink]
}

struct SefariaRelatedResponseDTO: Codable, Sendable {
    let links: [SefariaRelationshipLinkDTO]
    let topics: [SefariaRelationshipTopicDTO]

    enum CodingKeys: String, CodingKey {
        case links, topics
    }

    init(links: [SefariaRelationshipLinkDTO] = [], topics: [SefariaRelationshipTopicDTO] = []) {
        self.links = links
        self.topics = topics
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        topics = (try? container.decode([SefariaRelationshipTopicDTO].self, forKey: .topics)) ?? []
        if var linksArray = try? container.nestedUnkeyedContainer(forKey: .links) {
            var items: [SefariaRelationshipLinkDTO] = []
            if let count = linksArray.count {
                items.reserveCapacity(count)
            }
            while !linksArray.isAtEnd {
                do {
                    let item = try linksArray.decode(SefariaRelationshipLinkDTO.self)
                    items.append(item)
                } catch {
                    _ = try? linksArray.decode(SefariaJSONValue.self)
                }
            }
            self.links = items
        } else {
            self.links = []
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(links, forKey: .links)
        try container.encode(topics, forKey: .topics)
    }
}

struct SefariaLocalizedTitleDTO: Codable, Hashable, Sendable {
    let en: String?
    let he: String?
}

/// Flexible string field that tolerates String, [], or [String] from the Sefaria /api/links/ API.
private enum SefariaFlexString: Decodable, Hashable, Sendable {
    case string(String)
    case none

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(String.self) {
            self = value.isEmpty ? .none : .string(value)
            return
        }
        if let array = try? container.decode([String].self) {
            let nonEmpty = array.filter { !$0.isEmpty }
            self = nonEmpty.isEmpty ? .none : .string(nonEmpty.joined(separator: "\n"))
            return
        }
        self = .none
    }

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }
}

struct SefariaRelationshipLinkDTO: Hashable, Sendable, Codable {
    let sourceRef: String?
    let sourceHeRef: String?
    let ref: String?
    let heRef: String?
    let category: String?
    let type: String?
    let collectiveTitle: SefariaLocalizedTitleDTO?
    let displayedText: SefariaLocalizedTitleDTO?
    let he: String?
    let text: String?
    let versionTitle: String?
    let heVersionTitle: String?
    let heLicense: String?
    let license: String?
    let indexTitle: String?
    let anchorRef: String?
    let anchorRefExpanded: [String]

    private enum CodingKeys: String, CodingKey {
        case sourceRef, sourceHeRef, ref, heRef, category, type, collectiveTitle, displayedText
        case he, text, versionTitle, heVersionTitle, heLicense, license
        case anchorRef, anchorRefExpanded
        case indexTitle = "index_title"
        case indexTitleCamel = "indexTitle"
    }
}

extension SefariaRelationshipLinkDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sourceRef = try values.decodeIfPresent(String.self, forKey: .sourceRef)
        sourceHeRef = try values.decodeIfPresent(String.self, forKey: .sourceHeRef)
        ref = try values.decodeIfPresent(String.self, forKey: .ref)
        heRef = try values.decodeIfPresent(String.self, forKey: .heRef)
        category = try values.decodeIfPresent(String.self, forKey: .category)
        type = try values.decodeIfPresent(String.self, forKey: .type)
        // The mobile engine's downloaded links may carry a plain string here.
        collectiveTitle = (try? values.decode(SefariaLocalizedTitleDTO.self, forKey: .collectiveTitle))
            ?? (try? values.decode(String.self, forKey: .collectiveTitle)).map { .init(en: $0, he: nil) }
        displayedText = try values.decodeIfPresent(SefariaLocalizedTitleDTO.self, forKey: .displayedText)
        he = (try values.decodeIfPresent(SefariaFlexString.self, forKey: .he))?.stringValue
        text = (try values.decodeIfPresent(SefariaFlexString.self, forKey: .text))?.stringValue
        versionTitle = try values.decodeIfPresent(String.self, forKey: .versionTitle)
        heVersionTitle = try values.decodeIfPresent(String.self, forKey: .heVersionTitle)
        heLicense = try values.decodeIfPresent(String.self, forKey: .heLicense)
        license = try values.decodeIfPresent(String.self, forKey: .license)
        indexTitle = try values.decodeIfPresent(String.self, forKey: .indexTitle)
            ?? values.decodeIfPresent(String.self, forKey: .indexTitleCamel)
        anchorRef = try values.decodeIfPresent(String.self, forKey: .anchorRef)
        anchorRefExpanded = (try? values.decode([String].self, forKey: .anchorRefExpanded))
            ?? (try? values.decode(String.self, forKey: .anchorRefExpanded)).map { [$0] }
            ?? []
    }
}

extension SefariaRelationshipLinkDTO {
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(sourceRef, forKey: .sourceRef)
        try values.encodeIfPresent(sourceHeRef, forKey: .sourceHeRef)
        try values.encodeIfPresent(ref, forKey: .ref)
        try values.encodeIfPresent(heRef, forKey: .heRef)
        try values.encodeIfPresent(category, forKey: .category)
        try values.encodeIfPresent(type, forKey: .type)
        try values.encodeIfPresent(collectiveTitle, forKey: .collectiveTitle)
        try values.encodeIfPresent(displayedText, forKey: .displayedText)
        try values.encodeIfPresent(he, forKey: .he)
        try values.encodeIfPresent(text, forKey: .text)
        try values.encodeIfPresent(versionTitle, forKey: .versionTitle)
        try values.encodeIfPresent(heVersionTitle, forKey: .heVersionTitle)
        try values.encodeIfPresent(heLicense, forKey: .heLicense)
        try values.encodeIfPresent(license, forKey: .license)
        try values.encodeIfPresent(indexTitle, forKey: .indexTitle)
        try values.encodeIfPresent(anchorRef, forKey: .anchorRef)
        if !anchorRefExpanded.isEmpty {
            try values.encode(anchorRefExpanded, forKey: .anchorRefExpanded)
        }
    }
}

struct SefariaTopicDescriptionDTO: Codable, Hashable, Sendable {
    let title: String?
}

struct SefariaRelationshipTopicDTO: Codable, Hashable, Sendable {
    let topic: String?
    let descriptions: [String: SefariaTopicDescriptionDTO]?
    let title: SefariaLocalizedTitleDTO?
    var anchorRef: String? = nil
    var anchorRefExpanded: [String]? = nil
}

enum SefariaRelationshipMapper {
    static func source(
        _ row: SefariaRelationshipLinkDTO,
        knownTitles: Set<String>
    ) -> LibraryRelatedSource? {
        guard let reference = (row.sourceRef ?? row.ref)?.nonEmpty else { return nil }
        let inferred = SefariaRef.inferredWorkKey(from: reference)
        let workKey = row.indexTitle?.nonEmpty
            ?? SefariaRef.workKey(from: reference, knownTitles: Array(knownTitles))
            ?? (DefaultEditionPolicy.contains(inferred) ? inferred : reference)
        return LibraryRelatedSource(
            locator: TextLocator(backend: .sefaria, workKey: workKey, position: .canonicalRef(reference)),
            displayRef: reference,
            heRef: (row.sourceHeRef ?? row.heRef)?.nonEmpty,
            category: SefariaRef.linkCategory(row.category?.nonEmpty, type: row.type, book: workKey) ?? "Other",
            type: row.type?.nonEmpty ?? "link",
            collectiveTitle: row.collectiveTitle?.en?.nonEmpty,
            heCollectiveTitle: row.collectiveTitle?.he?.nonEmpty,
            primaryText: row.he?.nonEmpty ?? row.displayedText?.he?.nonEmpty,
            translation: row.text?.nonEmpty ?? row.displayedText?.en?.nonEmpty,
            versionTitle: row.versionTitle?.nonEmpty,
            heVersionTitle: row.heVersionTitle?.nonEmpty,
            license: (row.heLicense ?? row.license)?.nonEmpty,
            anchorRefs: row.anchorRefExpanded.isEmpty
                ? [row.anchorRef].compactMap { $0?.nonEmpty }
                : row.anchorRefExpanded
        )
    }

    static func topics(_ rows: [SefariaRelationshipTopicDTO]) -> [LibraryRelatedTopic] {
        var seen = Set<String>()
        return rows.compactMap { row in
            guard let slug = row.topic?.nonEmpty, seen.insert(slug).inserted else { return nil }
            let titleHe = row.title?.he?.nonEmpty ?? row.descriptions?["he"]?.title?.nonEmpty
            let titleEn = row.title?.en?.nonEmpty ?? row.descriptions?["en"]?.title?.nonEmpty
            return LibraryRelatedTopic(
                slug: slug,
                titleHe: titleHe,
                titleEn: titleEn
            )
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

struct SefariaIndexDTO: Decodable, Sendable {
    let title: String
    let heTitle: String?
    let categories: [String]
    let heCategories: [String]?
    let schema: SefariaJSONValue
    let alternateStructures: [String: SefariaJSONValue]?
    let authors: SefariaJSONValue?
    let enDesc: String?
    let heDesc: String?
    let compDate: SefariaJSONValue?
    let compPlace: SefariaJSONValue?
    let pubDate: SefariaJSONValue?
    let pubPlace: SefariaJSONValue?
    let era: String?
    var enShortDesc: String?
    var heShortDesc: String?
    var compDateString: SefariaJSONValue?
    var compPlaceString: SefariaJSONValue?
    var pubDateString: SefariaJSONValue?
    var pubPlaceString: SefariaJSONValue?

    enum CodingKeys: String, CodingKey {
        case enShortDesc, heShortDesc, compDateString, compPlaceString, pubDateString, pubPlaceString
        case title, heTitle, categories, heCategories, schema
        case alternateStructures = "alt_structs"
        case authors, enDesc, heDesc, compDate, compPlace, pubDate, pubPlace, era
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        title = try values.decode(String.self, forKey: .title)
        heTitle = try values.decodeIfPresent(String.self, forKey: .heTitle)
        categories = try values.decodeIfPresent([String].self, forKey: .categories) ?? []
        heCategories = try values.decodeIfPresent([String].self, forKey: .heCategories)
        schema = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .schema) ?? .null
        alternateStructures = try values.decodeIfPresent([String: SefariaJSONValue].self, forKey: .alternateStructures)
        authors = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .authors)
        enDesc = try values.decodeIfPresent(String.self, forKey: .enDesc)
        heDesc = try values.decodeIfPresent(String.self, forKey: .heDesc)
        compDate = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .compDate)
        compPlace = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .compPlace)
        pubDate = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .pubDate)
        pubPlace = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .pubPlace)
        era = try values.decodeIfPresent(String.self, forKey: .era)
        enShortDesc = try? values.decodeIfPresent(String.self, forKey: .enShortDesc)
        heShortDesc = try? values.decodeIfPresent(String.self, forKey: .heShortDesc)
        compDateString = try? values.decodeIfPresent(SefariaJSONValue.self, forKey: .compDateString)
        compPlaceString = try? values.decodeIfPresent(SefariaJSONValue.self, forKey: .compPlaceString)
        pubDateString = try? values.decodeIfPresent(SefariaJSONValue.self, forKey: .pubDateString)
        pubPlaceString = try? values.decodeIfPresent(SefariaJSONValue.self, forKey: .pubPlaceString)
    }

    init(
        title: String,
        heTitle: String? = nil,
        categories: [String] = [],
        heCategories: [String]? = nil,
        schema: SefariaJSONValue = .null,
        alternateStructures: [String: SefariaJSONValue]? = nil,
        authors: SefariaJSONValue? = nil,
        enDesc: String? = nil,
        heDesc: String? = nil,
        compDate: SefariaJSONValue? = nil,
        compPlace: SefariaJSONValue? = nil,
        pubDate: SefariaJSONValue? = nil,
        pubPlace: SefariaJSONValue? = nil,
        era: String? = nil
    ) {
        self.title = title
        self.heTitle = heTitle
        self.categories = categories
        self.heCategories = heCategories
        self.schema = schema
        self.alternateStructures = alternateStructures
        self.authors = authors
        self.enDesc = enDesc
        self.heDesc = heDesc
        self.compDate = compDate
        self.compPlace = compPlace
        self.pubDate = pubDate
        self.pubPlace = pubPlace
        self.era = era
    }

    func asWorkMetadata(workKey: String) -> LibraryWorkMetadata {
        let authorList = parseAuthors(authors)
        let compDateStr = parseString(compDateString) ?? parseString(compDate)
        let compPlaceStr = parseString(compPlaceString) ?? parseString(compPlace)
        let pubDateStr = parseString(pubDateString) ?? parseString(pubDate)
        let pubPlaceStr = parseString(pubPlaceString) ?? parseString(pubPlace)
        let eraStr = era?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? era : nil

        var fields: [LibraryMetadataField] = []
        if !authorList.isEmpty {
            fields.append(LibraryMetadataField(key: "authors", label: NSLocalizedString("Author", comment: ""), value: authorList.joined(separator: ", ")))
        }
        let displayCategories = LibraryPresentationPolicy.prefersHebrew() ? (heCategories ?? categories) : categories
        if !displayCategories.isEmpty {
            fields.append(LibraryMetadataField(key: "categories", label: NSLocalizedString("Category", comment: ""), value: displayCategories.joined(separator: " > ")))
        }
        if let compDateStr {
            fields.append(LibraryMetadataField(key: "compDate", label: NSLocalizedString("Composition Date", comment: ""), value: compDateStr))
        }
        if let compPlaceStr {
            fields.append(LibraryMetadataField(key: "compPlace", label: NSLocalizedString("Composition Place", comment: ""), value: compPlaceStr))
        }
        if let pubDateStr {
            fields.append(LibraryMetadataField(key: "pubDate", label: NSLocalizedString("Publication Date", comment: ""), value: pubDateStr))
        }
        if let pubPlaceStr {
            fields.append(LibraryMetadataField(key: "pubPlace", label: NSLocalizedString("Publication Place", comment: ""), value: pubPlaceStr))
        }
        if let eraStr {
            fields.append(LibraryMetadataField(key: "era", label: NSLocalizedString("Era", comment: ""), value: eraStr))
        }

        return LibraryWorkMetadata(
            workKey: workKey,
            title: title,
            heTitle: heTitle,
            authors: authorList,
            description: Self.localized(he: [heDesc, heShortDesc], en: [enDesc, enShortDesc]),
            categories: displayCategories,
            factualFields: fields
        )
    }

    /// The app's language first; the other language only when that is all there is.
    static func localized(he: [String?], en: [String?]) -> String? {
        (LibraryPresentationPolicy.prefersHebrew() ? he + en : en + he).lazy
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
    }

    private static func localized(_ dict: [String: SefariaJSONValue]) -> String? {
        func value(_ key: String) -> String? { if case .string(let text)? = dict[key] { text } else { nil } }
        return localized(he: [value("he")], en: [value("en"), value("name")])
    }

    private func parseAuthors(_ value: SefariaJSONValue?) -> [String] {
        guard let value = value else { return [] }
        switch value {
        case .string(let s):
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? [] : [trimmed]
        case .array(let items):
            return items.compactMap { item in
                switch item {
                case .string(let s):
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                case .object(let dict):
                    return Self.localized(dict)
                default:
                    return nil
                }
            }
        default:
            return []
        }
    }

    private func parseString(_ value: SefariaJSONValue?) -> String? {
        guard let value = value else { return nil }
        switch value {
        case .string(let s):
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .number(let n):
            if n.rounded() == n {
                return String(Int(n))
            } else {
                return String(n)
            }
        case .object(let dict):
            return Self.localized(dict)
        default:
            return nil
        }
    }
}


/// What the contents list of one book is built from, as kept on the device.
struct SefariaWorkContents: Codable, Sendable {
    let title: String
    let schema: SefariaJSONValue
    let alternateStructures: [String: SefariaJSONValue]?
    var shapes: [SefariaShapeDTO]?
}

struct SefariaShapeDTO: Codable, Sendable {
    let isComplex: Bool?
    let heTitle: String?
    let title: String
    let length: Int?
    let chapters: SefariaJSONValue

    private enum CodingKeys: String, CodingKey {
        case isComplex, heTitle, title, book, section, length, chapters
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isComplex = try values.decodeIfPresent(Bool.self, forKey: .isComplex)
        heTitle = try values.decodeIfPresent(String.self, forKey: .heTitle)
        title = try values.decodeIfPresent(String.self, forKey: .title)
            ?? values.decodeIfPresent(String.self, forKey: .book)
            ?? values.decodeIfPresent(String.self, forKey: .section)
            ?? ""
        length = try values.decodeIfPresent(Int.self, forKey: .length)
        chapters = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .chapters) ?? .array([])
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(isComplex, forKey: .isComplex)
        try values.encodeIfPresent(heTitle, forKey: .heTitle)
        try values.encode(title, forKey: .title)
        try values.encodeIfPresent(length, forKey: .length)
        try values.encode(chapters, forKey: .chapters)
    }

    init(isComplex: Bool?, heTitle: String?, title: String, length: Int?, chapters: SefariaJSONValue) {
        self.isComplex = isComplex
        self.heTitle = heTitle
        self.title = title
        self.length = length
        self.chapters = chapters
    }
}
