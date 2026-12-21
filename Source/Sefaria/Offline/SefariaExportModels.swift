import Foundation

enum SefariaExportContract {
    static let supportedSchemas: Set<String> = ["7"]
    static let currentSchema = "7"
    static func rootPath(schema: String) -> String { "/static/ios-export/\(schema)" }
    static func validate(schema: String) throws {
        guard supportedSchemas.contains(schema) else {
            throw LibraryBackendError.unsupportedSchema(found: schema, supported: supportedSchemas.sorted())
        }
    }
}

struct SefariaPackageManifestEntry: Codable, Hashable, Sendable {
    let en: String
    let he: String?
    let parent: String?
    let size: Int64
    let indexes: [String]?
    let color: String?

    var package: OfflinePackage {
        OfflinePackage(
            id: en,
            title: en,
            heTitle: he,
            parentID: parent,
            compressedSize: size,
            indexTitles: indexes,
            isCompleteLibrary: en.localizedCaseInsensitiveContains("complete library")
        )
    }
}

struct SefariaLastUpdatedManifest: Codable, Sendable {
    let schemaVersion: String
    let titles: [String: String]
    enum CodingKeys: String, CodingKey { case schemaVersion = "schema_version", titles }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let string = try? values.decode(String.self, forKey: .schemaVersion) {
            schemaVersion = string
        } else {
            schemaVersion = String(try values.decode(Int.self, forKey: .schemaVersion))
        }
        titles = try values.decode([String: String].self, forKey: .titles)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(schemaVersion, forKey: .schemaVersion)
        try values.encode(titles, forKey: .titles)
    }
}

struct SefariaInstalledState: Codable, Sendable {
    struct PackageState: Codable, Sendable {
        let id: String
        let installedAt: Date
        let schemaVersion: String
        let bundlePaths: [String]
        var titleUpdates: [String: String]? = nil
        var excludedTitles: Set<String>? = nil
    }
    struct StandaloneWorkState: Codable, Sendable {
        let title: String
        let installedAt: Date
        let lastUpdated: String?
        let archiveFilename: String
    }

    var schemaVersion = 2
    var packages: [String: PackageState] = [:]
    var standaloneWorks: [String: StandaloneWorkState] = [:]

    private enum CodingKeys: String, CodingKey { case schemaVersion, packages, standaloneWorks }

    init(
        schemaVersion: Int = 2,
        packages: [String: PackageState] = [:],
        standaloneWorks: [String: StandaloneWorkState] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.packages = packages
        self.standaloneWorks = standaloneWorks
    }

    func installedWorkKeys(
        validStandaloneWorkKeys: Set<String>? = nil,
        validPackageWorkKeys: [String: Set<String>]? = nil
    ) -> Set<String> {
        let standalone = validStandaloneWorkKeys.map { Set(standaloneWorks.keys).intersection($0) }
            ?? Set(standaloneWorks.keys)
        return packages.reduce(into: standalone) { result, entry in
            let (id, package) = entry
            let declared = package.titleUpdates.map { Set($0.keys) } ?? []
            let valid = validPackageWorkKeys?[id]
            let available = valid.map { declared.isEmpty ? $0 : declared.intersection($0) } ?? declared
            result.formUnion(available.subtracting(package.excludedTitles ?? []))
        }
    }

    func desiredWorkKeys(
        forPackageID id: String,
        packageIndexTitles: [String]?,
        manifestWorkKeys: Set<String>
    ) -> Set<String> {
        let desired = packageIndexTitles.map(Set.init) ?? manifestWorkKeys
        return desired.subtracting(packages[id]?.excludedTitles ?? [])
    }

    mutating func recordStandaloneInstall(
        workKeys: Set<String>,
        committedArchiveFilenames: [String: String],
        timestamps: [String: String],
        installedAt: Date = Date()
    ) throws {
        guard workKeys.isSubset(of: committedArchiveFilenames.keys) else {
            throw LibraryBackendError.corruptData("standalone install files were not committed")
        }
        var next = standaloneWorks
        for title in workKeys {
            guard let filename = committedArchiveFilenames[title] else { continue }
            next[title] = .init(title: title, installedAt: installedAt,
                lastUpdated: timestamps[title], archiveFilename: filename)
        }
        standaloneWorks = next
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try values.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        packages = try values.decodeIfPresent([String: PackageState].self, forKey: .packages) ?? [:]
        standaloneWorks = try values.decodeIfPresent([String: StandaloneWorkState].self, forKey: .standaloneWorks) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(2, forKey: .schemaVersion)
        try values.encode(packages, forKey: .packages)
        try values.encode(standaloneWorks, forKey: .standaloneWorks)
    }
}

struct SefariaOfflineMetadataDTO: Codable, Sendable {
    struct VersionPointer: Codable, Sendable { let versionTitle: String; let language: String }
    let ref: String
    let heRef: String?
    let indexTitle: String
    let sectionRef: String
    let next: String?
    let prev: String?
    let versions: [VersionPointer]
    let links: [[SefariaLink]]?
    let sections: [String: SefariaOfflineMetadataDTO]?
    let containerRef: String?

    private enum CodingKeys: String, CodingKey {
        case ref, heRef, indexTitle, sectionRef, next, prev, versions, links, sections
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ref = try values.decode(String.self, forKey: .ref)
        heRef = try values.decodeIfPresent(String.self, forKey: .heRef)
        indexTitle = try values.decodeIfPresent(String.self, forKey: .indexTitle) ?? ""
        sectionRef = try values.decodeIfPresent(String.self, forKey: .sectionRef) ?? ref
        next = try values.decodeIfPresent(String.self, forKey: .next)
        prev = try values.decodeIfPresent(String.self, forKey: .prev)
        versions = try values.decodeIfPresent([VersionPointer].self, forKey: .versions) ?? []
        links = try values.decodeIfPresent([[SefariaLink]].self, forKey: .links)
        sections = try values.decodeIfPresent([String: Self].self, forKey: .sections)
        containerRef = nil
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(ref, forKey: .ref)
        try values.encodeIfPresent(heRef, forKey: .heRef)
        if !indexTitle.isEmpty { try values.encode(indexTitle, forKey: .indexTitle) }
        if sectionRef != ref { try values.encode(sectionRef, forKey: .sectionRef) }
        try values.encodeIfPresent(next, forKey: .next)
        try values.encodeIfPresent(prev, forKey: .prev)
        if !versions.isEmpty { try values.encode(versions, forKey: .versions) }
        try values.encodeIfPresent(links, forKey: .links)
        try values.encodeIfPresent(sections, forKey: .sections)
    }

    var flattenedSections: [SefariaOfflineMetadataDTO] {
        guard let sections, !sections.isEmpty else { return [self] }
        return sections.keys.sorted().flatMap { key -> [Self] in
            guard let child = sections[key] else { return [] }
            return child.withContainerRef(containerRef ?? ref).flattenedSections
        }
    }

    private func withContainerRef(_ value: String) -> Self {
        Self(
            ref: ref,
            heRef: heRef,
            indexTitle: indexTitle,
            sectionRef: sectionRef,
            next: next,
            prev: prev,
            versions: versions,
            links: links,
            sections: sections,
            containerRef: value
        )
    }

    private init(
        ref: String,
        heRef: String?,
        indexTitle: String,
        sectionRef: String,
        next: String?,
        prev: String?,
        versions: [VersionPointer],
        links: [[SefariaLink]]?,
        sections: [String: Self]?,
        containerRef: String?
    ) {
        self.ref = ref
        self.heRef = heRef
        self.indexTitle = indexTitle
        self.sectionRef = sectionRef
        self.next = next
        self.prev = prev
        self.versions = versions
        self.links = links
        self.sections = sections
        self.containerRef = containerRef
    }
}

/// Approved publisher compDate intervals, keyed by the stable work ID across
/// editions. Never infer these from a title, publication date or edition date.
struct SefariaCompositionDate: Sendable {
    let publisherTitle: String
    let years: ClosedRange<Int>
    let schemaSHA256: String

    // batch10-schema-pilot/evidence.jsonl and its publisher_schema snapshots.
    static let evidenceSHA256 = "2dd49fa35d64ba71386c5a858aa70a89c5acedd73d96de5614a3cf4b2c3a65d5"
    private static let approved: [String: Self] = [
        "sefaria:midrash-aggadah": .init(publisherTitle: "Midrash Aggadah", years: 1020...1220,
            schemaSHA256: "e1ed03d1dc228c96c510be2d430378eb6ab1d7134724620dc07649d6303115f9"),
        "sefaria:maadaney-yom-tov-on-menachot": .init(publisherTitle: "Maadaney Yom Tov on Menachot", years: 1590...1650,
            schemaSHA256: "d9cccf1968d08673f1fbd15ce9f8cf62c7d926c25c9995a80b1fd54adb451085"),
        "sefaria:otzar-midrashim": .init(publisherTitle: "Otzar Midrashim", years: 1915...1915,
            schemaSHA256: "b62d572e990ffb99358e389f28f345b5b71e83d7dccad985f9fc3f0eaaf50b77")
    ]

    // A legacy ZIP has no signed edition manifest. Require both identities.
    static func lookup(index: SefariaOfflineIndexDTO) -> Self? {
        guard let value = lookup(workID: index.workID),
              value.publisherTitle.utf8.elementsEqual(index.title.utf8) else { return nil }
        return value
    }

    static func lookup(workID: String?) -> Self? {
        workID.flatMap { approved[$0] }
    }
}

struct SefariaOfflineIndexDTO: Codable, Sendable {
    let workID: String?
    let title: String
    let heTitle: String?
    let categories: [String]?
    let heCategories: [String]?
    let enDesc: String?
    let heDesc: String?
    let schema: SefariaJSONValue
    let alternateStructures: [String: SefariaJSONValue]?
    let versions: [SefariaVersion]
    let sectionLinks: [SefariaLink]

    private enum CodingKeys: String, CodingKey {
        case workID = "work_id"
        case title, heTitle, categories, heCategories, enDesc, heDesc, schema, versions, sectionLinks
        case alternateStructures = "alt_structs"
        case exportAlternateStructures = "alts"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        workID = try? values.decode(String.self, forKey: .workID)
        title = try values.decode(String.self, forKey: .title)
        heTitle = try values.decodeIfPresent(String.self, forKey: .heTitle)
        categories = try values.decodeIfPresent([String].self, forKey: .categories)
        heCategories = try values.decodeIfPresent([String].self, forKey: .heCategories)
        enDesc = try values.decodeIfPresent(String.self, forKey: .enDesc)
        heDesc = try values.decodeIfPresent(String.self, forKey: .heDesc)
        schema = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .schema) ?? .null
        alternateStructures = try values.decodeIfPresent(
            [String: SefariaJSONValue].self,
            forKey: .alternateStructures
        ) ?? values.decodeIfPresent(
            [String: SefariaJSONValue].self,
            forKey: .exportAlternateStructures
        )
        versions = try values.decodeIfPresent([SefariaVersion].self, forKey: .versions) ?? []
        sectionLinks = try values.decodeIfPresent([SefariaLink].self, forKey: .sectionLinks) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(workID, forKey: .workID)
        try values.encode(title, forKey: .title)
        try values.encodeIfPresent(heTitle, forKey: .heTitle)
        try values.encodeIfPresent(categories, forKey: .categories)
        try values.encodeIfPresent(heCategories, forKey: .heCategories)
        try values.encodeIfPresent(enDesc, forKey: .enDesc)
        try values.encodeIfPresent(heDesc, forKey: .heDesc)
        try values.encode(schema, forKey: .schema)
        try values.encodeIfPresent(alternateStructures, forKey: .alternateStructures)
        try values.encode(versions, forKey: .versions)
        if !sectionLinks.isEmpty { try values.encode(sectionLinks, forKey: .sectionLinks) }
    }
}

enum SefariaOfflineMetadataResolver {
    static func metadata(
        for requestedRef: String,
        in values: [SefariaOfflineMetadataDTO]
    ) -> SefariaOfflineMetadataDTO? {
        let candidates = SefariaRef.sectionAncestors(of: requestedRef, includeNamedSection: true)
        let ranks = Dictionary(uniqueKeysWithValues: candidates.enumerated().map { ($0.element, $0.offset) })
        return values.compactMap { metadata -> (Int, Int, SefariaOfflineMetadataDTO)? in
            let sectionRef = SefariaRef.canonicalInput(metadata.sectionRef)
            let documentRef = SefariaRef.canonicalInput(metadata.ref)
            let rank = min(ranks[sectionRef] ?? .max, ranks[documentRef] ?? .max)
            guard rank != .max else {
                return nil
            }
            return (rank, -sectionRef.count, metadata)
        }.min { lhs, rhs in
            lhs.0 != rhs.0 ? lhs.0 < rhs.0 : lhs.1 < rhs.1
        }?.2
    }
}

enum SefariaOfflineRelationshipMapper {
    static func sources(
        linksBySegment: [[SefariaLink]],
        requestedRef: String,
        sectionRef: String,
        knownTitles: Set<String>
    ) -> [LibraryRelatedSource] {
        let requested = SefariaRef.canonicalInput(requestedRef)
        let rows: [SefariaLink]
        let section = SefariaRef.canonicalInput(sectionRef)
        if requested == section {
            rows = linksBySegment.flatMap { $0 }
        } else {
            guard requested.hasPrefix(SefariaRef.segmentPrefix(section)) else { return [] }
            let parts = requested.dropFirst(section.count + 1).split(separator: "-", omittingEmptySubsequences: false)
            guard (1...2).contains(parts.count), let first = Int(parts[0]), first > 0,
                  let last = Int(parts.last!), last >= first, first <= linksBySegment.count else { return [] }
            rows = (first...min(last, linksBySegment.count)).flatMap { ordinal in
                let segment = SefariaRef.segmentRef(sectionRef: section, offset: ordinal)
                return linksBySegment[ordinal - 1].filter { link in
                    let anchors = link.anchorRefExpanded?.isEmpty == false
                        ? link.anchorRefExpanded ?? [] : [link.anchorRef].compactMap { $0 }
                    return anchors.isEmpty || anchors.contains { SefariaRef.anchorReference($0, contains: segment) }
                }
            }
        }

        return sources(rows: rows, knownTitles: knownTitles)
    }

    static func sources(rows: [SefariaLink], knownTitles: Set<String>) -> [LibraryRelatedSource] {
        var seen = Set<String>()
        return rows.compactMap { link in
            guard let reference = link.sourceRef ?? link.ref else { return nil }
            let workKey = SefariaRef.workKey(from: reference, knownTitles: Array(knownTitles))
                ?? SefariaRef.inferredWorkKey(from: reference)
            let source = LibraryRelatedSource(
                locator: TextLocator(backend: .sefaria, workKey: workKey, position: .canonicalRef(reference)),
                displayRef: reference,
                heRef: link.heRef,
                category: link.category ?? "Other",
                type: link.type ?? "link",
                collectiveTitle: nil,
                heCollectiveTitle: nil,
                primaryText: nil,
                translation: nil,
                versionTitle: nil,
                heVersionTitle: nil,
                license: nil,
                anchorRefs: (link.anchorRefExpanded?.isEmpty == false)
                    ? (link.anchorRefExpanded ?? [])
                    : [link.anchorRef].compactMap { $0 }
            )
            guard seen.insert(source.id).inserted else { return nil }
            return source
        }
    }
}

enum SefariaOfflineNavigationBuilder {
    static func nodes(
        metadata: [SefariaOfflineMetadataDTO],
        workKey: String,
        localeIdentifier: String? = Locale.preferredLanguages.first
    ) -> [LibraryTOCNode] {
        var seen = Set<String>()
        return ordered(metadata).compactMap { entry -> LibraryTOCNode? in
            var ref = entry.sectionRef.isEmpty ? entry.ref : entry.sectionRef
            if ref == workKey {
                // A single-section work needs a bounded destination for the reader.
                guard metadata.count == 1 else { return nil }
                ref = SefariaRef.segmentRef(sectionRef: ref, offset: 1)
            }
            let locator = TextLocator(backend: .sefaria, workKey: workKey, position: .canonicalRef(ref))
            guard seen.insert(locator.persistenceKey).inserted else { return nil }
            return LibraryTOCNode(
                locator: locator,
                title: LibraryPresentationPolicy.reference(
                    displayRef: ref,
                    heRef: entry.heRef,
                    localeIdentifier: localeIdentifier
                ),
                children: []
            )
        }
    }

    private static func ordered(_ metadata: [SefariaOfflineMetadataDTO]) -> [SefariaOfflineMetadataDTO] {
        var byRef: [String: SefariaOfflineMetadataDTO] = [:]
        for entry in metadata { byRef[entry.sectionRef] = entry }
        var remaining = Set(byRef.keys)
        var result: [SefariaOfflineMetadataDTO] = []

        while !remaining.isEmpty {
            let start = remaining.compactMap { byRef[$0] }.filter {
                guard let previous = $0.prev else { return true }
                return !remaining.contains(previous)
            }.min { $0.sectionRef.localizedStandardCompare($1.sectionRef) == .orderedAscending }
                ?? remaining.compactMap { byRef[$0] }.min {
                    $0.sectionRef.localizedStandardCompare($1.sectionRef) == .orderedAscending
                }
            guard var current = start else { break }
            while remaining.remove(current.sectionRef) != nil {
                result.append(current)
                guard let next = current.next, let following = byRef[next], remaining.contains(next) else { break }
                current = following
            }
        }
        return result
    }
}
