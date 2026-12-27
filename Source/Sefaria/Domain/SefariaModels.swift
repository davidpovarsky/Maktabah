import Foundation

/// Named-edition identity for exact shared-source reads. The original reader's
/// persisted LibraryTextVersionSelection and its default behavior are unchanged.
/// `language` is Sefaria's direction bucket; it never supplies a guessed family.
struct SefariaExactEdition: Sendable {
    let language: String
    let title: String
    let family: String

    func validate() throws {
        guard ["he", "en"].contains(language),
              SefariaExactIdentity.isValid(title, limit: 2_048),
              SefariaExactIdentity.isValid(family, limit: 128),
              !title.contains("|"), !family.contains("|") else {
            throw LibraryBackendError.invalidLocator
        }
    }

    func matches(_ version: SefariaVersion) -> Bool {
        SefariaExactIdentity.equal(language, version.language)
            && SefariaExactIdentity.equal(title, version.versionTitle)
            && version.languageFamilyName.map { SefariaExactIdentity.equal(family, $0) } == true
    }
}

/// All identity and classification fields below come from original API records.
/// actualLanguage is transient metadata, not a fourth persistent edition key.
struct SefariaExactSource: Sendable {
    let canonicalRef: String
    let sectionRef: String
    let bookTitle: String
    let hebrewRef: String?
    let edition: SefariaExactEdition
    let actualLanguage: String
    let direction: String
    let sourceURL: URL?
    let license: String?
}

struct SefariaExactTextSegment: Sendable {
    let canonicalRef: String
    let hebrewRef: String?
    let text: String
    /// Original one-based index, retaining holes in the selected version.
    let ordinal: Int
}

struct SefariaExactTextResult: Sendable {
    let source: SefariaExactSource
    let segments: [SefariaExactTextSegment]
    let previousSectionRef: String?
    let nextSectionRef: String?
    /// The original JSON values, bounded and re-encoded; not original wire bytes.
    let rawProviderPayload: String
}

struct SefariaExactSearchHit: Sendable {
    let source: SefariaExactSource
    let title: String
    let snippet: String
    let score: Double?
}

struct SefariaExactSearchPage: Sendable {
    let hits: [SefariaExactSearchHit]
    let total: Int
    let rawHitCount: Int
    let nextOffset: Int?
    /// The original service's relation; nil never means an exact total.
    let totalRelation: String?
}

enum SefariaExactIdentity {
    static func equal(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }

    static func isValid(_ value: String, limit: Int = 4_096) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && value.utf8.count <= limit
            && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    static var invalidResponse: LibraryBackendError {
        .invalidResponse("Sefaria did not return one complete, exact source.")
    }
}

enum SefariaCatalogIdentity {
    static func categoryID(path: [String]) -> String {
        let encodedPath = path.map {
            $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0
        }.joined(separator: "/")
        return "sefaria/category/\(encodedPath)"
    }

    static func searchPath(parentPath: [String], title: String) -> String {
        (parentPath + [title]).joined(separator: "/")
    }

    /// The shortest search paths for the given books: "Mishnah" when every book
    /// under it is chosen, single books elsewhere, in catalogue order. The
    /// server fails on a few hundred paths. `found` tells which books are known.
    static func scopePaths(for works: Set<String>, in roots: [LibraryCatalogNode]) -> (paths: [String], found: Set<String>) {
        var found = Set<String>()
        func visit(_ node: LibraryCatalogNode, parentPath: [String]) -> (paths: [String], isComplete: Bool, hasBooks: Bool) {
            if let work = node.work {
                guard works.contains(work.locator.workKey) else { return ([], false, true) }
                found.insert(work.locator.workKey)
                return ([searchPath(parentPath: parentPath, title: work.title)], true, true)
            }
            let path = parentPath + [node.title]
            let children = node.children.map { visit($0, parentPath: path) }.filter(\.hasBooks)
            guard !children.isEmpty else { return ([], false, false) }
            if children.allSatisfy(\.isComplete) { return ([path.joined(separator: "/")], true, true) }
            return (children.flatMap(\.paths), false, true)
        }
        return (roots.flatMap { visit($0, parentPath: []).paths }, found)
    }
}

enum SefariaJSONValue: Codable, Hashable, Sendable {
    case string(String), array([SefariaJSONValue]), object([String: SefariaJSONValue])
    case number(Double), bool(Bool), null

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null }
        else if let result = try? value.decode(String.self) { self = .string(result) }
        else if let result = try? value.decode([SefariaJSONValue].self) { self = .array(result) }
        else if let result = try? value.decode([String: SefariaJSONValue].self) { self = .object(result) }
        else if let result = try? value.decode(Bool.self) { self = .bool(result) }
        else if let result = try? value.decode(Double.self) { self = .number(result) }
        else { throw DecodingError.dataCorruptedError(in: value, debugDescription: "Unsupported JSON value") }
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .string(let result): try value.encode(result)
        case .array(let result): try value.encode(result)
        case .object(let result): try value.encode(result)
        case .number(let result): try value.encode(result)
        case .bool(let result): try value.encode(result)
        case .null: try value.encodeNil()
        }
    }

    var flattenedStrings: [String] {
        switch self {
        case .string(let value): return [value]
        case .array(let values): return values.flatMap(\.flattenedStrings)
        default: return []
        }
    }

    /// Section-level text while retaining null padding inserted by the iOS
    /// exporter for address offsets.
    var segmentStrings: [String?] {
        switch self {
        case .string(let value): return [value]
        case .array(let values):
            return values.flatMap { value -> [String?] in
                switch value {
                case .string(let string): return [string]
                case .null: return [nil]
                case .array: return value.segmentStrings
                default: return [nil]
                }
            }
        case .null: return [nil]
        default: return []
        }
    }

    /// The same texts with their own addresses. A whole page of a commentary
    /// comes as comments with lines, so its third text may be "2:1".
    var addressedStrings: [(address: String, text: String?)] {
        guard case .array(let values) = self else {
            return segmentStrings.enumerated().map { ("\($0.offset + 1)", $0.element) }
        }
        return values.enumerated().flatMap { index, value -> [(address: String, text: String?)] in
            guard case .array = value else {
                if case .string(let text) = value { return [("\(index + 1)", text)] }
                return [("\(index + 1)", nil)]
            }
            return value.addressedStrings.map { ("\(index + 1):\($0.address)", $0.text) }
        }
    }

    // Empty placeholders are common in bilingual editions. Reject an extra
    // nesting level even if the affected group contains no printable lines.
    var isCommentaryRows: Bool {
        if self == .null || self == .string("") { return true }
        guard case .array(let groups) = self else { return false }
        return groups.allSatisfy { group in
            if group == .null || group == .string("") { return true }
            guard case .array(let lines) = group else { return false }
            return lines.allSatisfy { line in
                if case .string = line { return true }
                return line == .null
            }
        }
    }

    var isNestedText: Bool {
        guard case .array(let values) = self else { return false }
        return values.contains { if case .array = $0 { true } else { false } }
    }

    func value(inSectionsFor reference: String) -> SefariaJSONValue? {
        guard case .object(let object) = self,
              case .object(let sections)? = object["sections"] else { return nil }
        return sections[reference]
    }
}

struct SefariaVersion: Codable, Hashable, Sendable {
    let versionTitle: String
    let language: String
    let actualLanguage: String?
    let versionSource: String?
    let license: String?
    let versionNotes: String?
    let priority: Double?
    let isPrimary: Bool?
    let isSource: Bool?
    let direction: String?
    let text: SefariaJSONValue?
    // The legacy language bucket is only "he"/"en"; e.g. French is "en".
    // The v3 endpoint requires this actual family name in an edition selector.
    var languageFamilyName: String? = nil
}

extension SefariaVersion {
    private enum CodingKeys: String, CodingKey {
        case versionTitle, language, actualLanguage, versionSource, license, versionNotes
        case priority, isPrimary, isSource, direction, text, languageFamilyName
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        versionTitle = try values.decode(String.self, forKey: .versionTitle)
        language = try values.decode(String.self, forKey: .language)
        actualLanguage = try values.decodeIfPresent(String.self, forKey: .actualLanguage)
        versionSource = try values.decodeIfPresent(String.self, forKey: .versionSource)
        license = try values.decodeIfPresent(String.self, forKey: .license)
        versionNotes = try values.decodeIfPresent(String.self, forKey: .versionNotes)
        if let numeric = try? values.decode(Double.self, forKey: .priority) {
            priority = numeric
        } else if let string = try? values.decode(String.self, forKey: .priority) {
            priority = Double(string)
        } else {
            priority = nil
        }
        isPrimary = try values.decodeIfPresent(Bool.self, forKey: .isPrimary)
        isSource = try values.decodeIfPresent(Bool.self, forKey: .isSource)
        direction = try values.decodeIfPresent(String.self, forKey: .direction)
        text = try values.decodeIfPresent(SefariaJSONValue.self, forKey: .text)
        languageFamilyName = try values.decodeIfPresent(String.self, forKey: .languageFamilyName)
    }
}

struct SefariaSection: Codable, Hashable, Sendable {
    let ref: String
    let heRef: String?
    let sectionRef: String
    let indexTitle: String
    let next: String?
    let prev: String?
    let versions: [SefariaVersion]
    let linksBySegment: [[SefariaLink]]
    let origin: LibraryTextSection.Origin
    var commentarySchema: Bool? = nil

    func asLibrarySection() -> LibraryTextSection {
        let source = versions.first(where: { $0.isSource == true })
            ?? versions.first(where: { $0.isPrimary == true })
            ?? versions.first(where: { $0.language == "he" })
            ?? versions.first
        let translation = versions.first {
            ($0.versionTitle != source?.versionTitle || $0.language != source?.language)
                && ($0.language == "en" || $0.isSource != true)
        }
        if source?.text?.isNestedText == true || translation?.text?.isNestedText == true {
            return nestedLibrarySection(source: source?.text, translation: translation?.text)
        }
        let primary = source?.text?.segmentStrings ?? []
        let translated = translation?.text?.segmentStrings ?? []
        let count = max(primary.count, translated.count)
        let isSegmentLevelRef = count == 1 && ref != sectionRef
        let segments = (0..<count).map { index in
            let segmentRef = isSegmentLevelRef ? ref : SefariaRef.segmentRef(sectionRef: sectionRef, offset: index + 1)
            let segmentHeRef = isSegmentLevelRef
                ? heRef
                : heRef.map { SefariaRef.hebrewSegmentRef(section: $0, number: index + 1) }
            return LibraryTextSegment(
                locator: TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(segmentRef)),
                heRef: segmentHeRef,
                primaryText: index < primary.count ? (primary[index] ?? "") : "",
                translation: index < translated.count ? translated[index] : nil
            )
        }
        return librarySection(segments: segments)
    }

    /// Source and translation are paired by address: one of them may lack a line.
    private func nestedLibrarySection(source: SefariaJSONValue?, translation: SefariaJSONValue?) -> LibraryTextSection {
        let primary = source?.addressedStrings ?? []
        let translated = translation?.addressedStrings ?? []
        let translations = Dictionary(translated.map { ($0.address, $0.text) }, uniquingKeysWith: { first, _ in first })
        let known = Set(primary.map(\.address))
        let onlyTranslated: [(address: String, text: String?)] = translated
            .filter { !known.contains($0.address) }
            .map { (address: $0.address, text: nil) }
        let rows = (primary + onlyTranslated)
            .sorted { $0.address.compare($1.address, options: .numeric) == .orderedAscending }
        return librarySection(segments: rows.compactMap { row in
            let translation = translations[row.address] ?? nil
            guard row.text?.isEmpty == false || translation?.isEmpty == false else { return nil }
            let ref = SefariaRef.childRef(of: sectionRef, address: row.address)
            return LibraryTextSegment(
                locator: TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(ref)),
                heRef: heRef.map { section in
                    row.address.split(separator: ":").compactMap { Int($0) }
                        .reduce(section) { SefariaRef.hebrewSegmentRef(section: $0, number: $1) }
                },
                primaryText: row.text ?? "", translation: translation)
        })
    }

    private func librarySection(segments: [LibraryTextSegment]) -> LibraryTextSection {
        let locator = TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(sectionRef))
        // Cached responses can predate the schema fields. Check every populated
        // address and the actual nesting, including pages made of empty groups.
        let page = locator.commentaryPageCandidate == locator && ref == sectionRef && commentarySchema != false
            && (versions.contains { $0.text?.isNestedText == true } || (commentarySchema == true && segments.isEmpty))
            && versions.allSatisfy { $0.text?.isCommentaryRows != false }
        let group = locator.commentaryGroup == locator && !versions.contains { $0.text?.isNestedText == true }
        func neighbor(_ ref: String) -> TextLocator? {
            let target = TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(ref))
            guard page else { return target }
            // A complex work may have an introduction outside the default branch.
            let adjacent = target.commentaryPageCandidate ?? target
            return adjacent == locator ? nil : adjacent
        }
        return LibraryTextSection(
            locator: locator,
            displayRef: ref,
            heRef: heRef,
            segments: segments,
            previous: prev.flatMap(neighbor),
            next: next.flatMap(neighbor),
            versions: versions.map(\.metadata),
            links: linksBySegment.flatMap { $0 }.map(\.libraryLink),
            origin: origin, commentaryStructure: group ? commentarySchema : page
        )
    }
}

extension SefariaVersion {
    var metadata: TextVersionMetadata {
        TextVersionMetadata(
            title: versionTitle,
            language: language,
            actualLanguage: actualLanguage,
            sourceURL: versionSource.flatMap(URL.init(string:)),
            license: license,
            notes: versionNotes,
            isPrimary: isPrimary == true || isSource == true
        )
    }
}

struct SefariaLink: Codable, Hashable, Sendable {
    let ref: String?
    let heRef: String?
    let category: String?
    let type: String?
    let anchorRef: String?
    let anchorRefExpanded: [String]?
    let sourceRef: String?
}

extension SefariaLink {
    var libraryLink: LibraryTextLink {
        .init(ref: ref, heRef: heRef, category: category, type: type,
            anchorRef: anchorRef, sourceRef: sourceRef)
    }
}

enum SefariaRef {
    // Keep speculative reads bounded. A narrowed answer must not redirect or
    // prefetch another section before the resolver chooses the original group.
    @TaskLocal static var probingPage: TextLocator?
    @TaskLocal static var commentaryRead: CommentaryRead?

    // The page probe and the original fallback share one edition lookup,
    // including its failed attempts. Never share metadata across invocations.
    actor CommentaryRead {
        let focus: TextLocator
        private var versions: Result<[SefariaVersion], Error>?

        init(focus: TextLocator) { self.focus = focus }

        func editionList(_ fetch: @Sendable () async throws -> [SefariaVersion]) async throws -> [SefariaVersion] {
            if let versions { return try versions.get() }
            do {
                let list = try await fetch()
                versions = .success(list)
                return list
            } catch {
                versions = .failure(error)
                throw error
            }
        }

        nonisolated func cachedHit(_ section: LibraryTextSection) -> Bool {
            let start = LibraryCanonicalAddress.rangeStart(focus.position.description)
            return section.locator == focus.commentaryGroup && section.segments.contains {
                $0.locator.backend == focus.backend && $0.locator.workKey == focus.workKey &&
                    $0.locator.position.description == start
            }
        }
    }

    static func commentarySchema(depth: Int?, names: [String]?, types: [String]?) -> Bool? {
        guard depth != nil || names != nil || types != nil else { return nil }
        if let depth, depth != 3 { return false }
        if let names {
            guard names.count == 3, names.last == "Comment",
                  (names[0] == "Daf" && names[1] == "Line") ||
                  (names[0] == "Chapter" && ["Verse", "Mishnah"].contains(names[1])) else { return false }
        }
        if let types {
            guard types.count == 3, types.last == "Integer",
                  ["Talmud", "Perek", "Integer"].contains(types[0]),
                  ["Integer", "Pasuk", "Mishnah"].contains(types[1]) else { return false }
        }
        return true
    }

    /// Sefaria files a few commentaries under the shelf of the book they explain,
    /// such as "David Zvi Hoffmann on Exodus" under Tanakh. No book of Tanakh is
    /// itself named "… on …"; a link that is not its comment on this verse quotes it.
    static func linkCategory(_ category: String?, type: String?, book: String) -> String? {
        guard category == "Tanakh", book.contains(" on ") else { return category }
        return type?.lowercased() == "commentary" ? "Commentary" : "Quoting Commentary"
    }

    static func canonicalInput(_ input: String) -> String {
        var value = input.removingPercentEncoding ?? input
        value = value.replacingOccurrences(of: "_", with: " ")
        if let firstSectionDot = value.range(of: #"\.(?=\d)"#, options: .regularExpression) {
            value.replaceSubrange(firstSectionDot, with: " ")
            let suffix = firstSectionDot.lowerBound..<value.endIndex
            value = value.replacingOccurrences(of: ".", with: ":", options: [], range: suffix)
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    /// "בראשית א׳:ה׳", as Sefaria itself writes it: the verse in letters too.
    static func hebrewSegmentRef(section: String, number: Int) -> String {
        let letters = SefariaNavigationParser.hebrewNumeral(from: number)
        let marked = letters.count == 1 ? letters + "׳" : letters
        return "\(section):\(marked)"
    }

    static func segmentRef(sectionRef: String, offset: Int) -> String {
        childRef(of: sectionRef, address: String(offset))
    }

    /// "Genesis 1" + "3" is "Genesis 1:3"; a book or part without chapters is
    /// "Megillat Antiochus" + "3", which Sefaria writes "Megillat Antiochus 3".
    static func childRef(of sectionRef: String, address: String) -> String {
        addressDepth(of: sectionRef) > 0 ? "\(sectionRef):\(address)" : "\(sectionRef) \(address)"
    }

    static func addressDepth(of ref: String) -> Int { LibraryCanonicalAddress.depth(of: canonicalInput(ref)) }
    static func rangeStart(_ ref: String) -> String { LibraryCanonicalAddress.rangeStart(canonicalInput(ref)) }

    static func workKey(from canonicalRef: String, knownTitles: [String]) -> String? {
        knownTitles.filter { canonicalRef == $0 || canonicalRef.hasPrefix($0 + " ") }
            .max(by: { $0.count < $1.count })
    }

    /// The same for a page of results: looks up the reference's own beginnings
    /// instead of comparing every title with it.
    static func workKey(from canonicalRef: String, among titles: Set<String>) -> String? {
        if titles.contains(canonicalRef) { return canonicalRef }
        var end = canonicalRef.endIndex
        while let space = canonicalRef[..<end].lastIndex(of: " ") {
            let title = String(canonicalRef[..<space])
            if titles.contains(title) { return title }
            end = space
        }
        return nil
    }

    static func talmudAddress(offset: Int) -> String {
        "\(offset / 2 + 2)\(offset.isMultiple(of: 2) ? "a" : "b")"
    }

    static func sectionMatches(_ lhs: String, _ rhs: String) -> Bool {
        let lhs = canonicalInput(lhs)
        let rhs = canonicalInput(rhs)
        return lhs == rhs || lhs.hasPrefix(rhs + ":") || rhs.hasPrefix(lhs + ":")
    }

    // Both v3 and the export can name the first/last inner group of the neighboring page.
    static func neighbor(_ ref: String, atLevelOf section: String) -> String {
        let depth = addressDepth(of: section)
        guard depth > 0, addressDepth(of: ref) > depth else { return ref }
        return sectionAncestors(of: ref).first { addressDepth(of: $0) == depth } ?? ref
    }

    static func sectionAncestors(of input: String) -> [String] {
        var current = canonicalInput(input)
        var result = [current]
        while let range = current.range(
            of: #":[0-9]+[ab]?(?:-[^:\s]+)?$"#,
            options: [.regularExpression, .caseInsensitive]
        ) {
            current.removeSubrange(range)
            result.append(current)
        }
        return result
    }

    static func inferredWorkKey(from input: String) -> String {
        let canonical = canonicalInput(input)
        guard let range = canonical.range(
            of: #"\s+[0-9]+[ab]?(?::[0-9]+[ab]?)*(?:-\S+)?$"#,
            options: [.regularExpression, .caseInsensitive]
        ) else { return canonical }
        return String(canonical[..<range.lowerBound])
    }

    static func segmentOffset(in input: String, relativeTo sectionRef: String) -> Int? {
        let input = canonicalInput(input)
        let section = canonicalInput(sectionRef)
        guard input.hasPrefix(section + ":") else { return nil }
        let suffix = input.dropFirst(section.count + 1)
        guard !suffix.contains(":"), let first = suffix.split(separator: "-").first else { return nil }
        return Int(first)
    }

    static func anchorReference(_ anchor: String, contains requestedRef: String) -> Bool {
        let anchor = canonicalInput(anchor)
        let requested = canonicalInput(requestedRef)
        if anchor == requested { return true }
        guard let dash = anchor.lastIndex(of: "-") else { return false }
        let startText = String(anchor[..<dash])
        let endText = String(anchor[anchor.index(after: dash)...])
        guard let start = finalNumericAddress(startText),
              let requestedAddress = finalNumericAddress(requested) else { return false }
        let end: (prefix: String, value: Int)
        if let value = Int(endText) {
            end = (start.prefix, value)
        } else if let fullEnd = finalNumericAddress(endText) {
            end = fullEnd
        } else {
            return false
        }
        guard start.prefix == requestedAddress.prefix,
              end.prefix == requestedAddress.prefix else { return false }
        return requestedAddress.value >= min(start.value, end.value)
            && requestedAddress.value <= max(start.value, end.value)
    }

    private static func finalNumericAddress(_ input: String) -> (prefix: String, value: Int)? {
        let canonical = canonicalInput(input)
        guard let range = canonical.range(of: #"[0-9]+$"#, options: .regularExpression),
              let value = Int(canonical[range]) else { return nil }
        return (String(canonical[..<range.lowerBound]), value)
    }
}
