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

    /// Preserve every array coordinate, including null holes and nested commentary.
    var addressedSegments: [([Int], String?)] {
        func visit(_ value: Self, at path: [Int]) -> [([Int], String?)] {
            if case .array(let values) = value {
                return values.enumerated().flatMap { visit($1, at: path + [$0 + 1]) }
            }
            let address = path.isEmpty ? [1] : path
            if case .string(let text) = value { return [(address, text)] }
            return [(address, nil)]
        }
        return visit(self, at: [])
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

    func asLibrarySection() -> LibraryTextSection {
        let source = versions.first(where: { $0.isSource == true })
            ?? versions.first(where: { $0.isPrimary == true })
            ?? versions.first(where: { $0.language == "he" })
            ?? versions.first
        let translation = versions.first {
            ($0.versionTitle != source?.versionTitle || $0.language != source?.language)
                && ($0.language == "en" || $0.isSource != true)
        }
        let primary = Dictionary(uniqueKeysWithValues: source?.text?.addressedSegments ?? [])
        let translated = Dictionary(uniqueKeysWithValues: translation?.text?.addressedSegments ?? [])
        let addresses = Set(primary.keys).union(translated.keys).sorted { $0.lexicographicallyPrecedes($1) }
        let isSegmentLevelRef = addresses.count == 1 && ref != sectionRef
        let segmentPrefix = origin == .offline ? SefariaRef.segmentPrefix(sectionRef) : sectionRef + ":"
        let segments = addresses.map { address in
            let suffix = address.map(String.init).joined(separator: ":")
            let segmentRef = isSegmentLevelRef ? ref : segmentPrefix + suffix
            let segmentHeRef = isSegmentLevelRef ? heRef : heRef.map { "\($0):\(suffix)" }
            return LibraryTextSegment(
                locator: TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(segmentRef)),
                heRef: segmentHeRef,
                primaryText: (primary[address] ?? nil) ?? "",
                translation: translated[address] ?? nil
            )
        }
        let locator = TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(sectionRef))
        return LibraryTextSection(
            locator: locator,
            displayRef: ref,
            heRef: heRef,
            segments: segments,
            previous: prev.map { TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef($0)) },
            next: next.map { TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef($0)) },
            versions: versions.map(\.metadata),
            links: linksBySegment.flatMap { $0 }.map(\.libraryLink),
            origin: origin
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
    // Reverse the same Sefaria-Mobile address rendering used by the reader.
    // Keep Hebrew punctuation optional, including ASCII keyboard equivalents.
    private static let numeralValues = Dictionary(uniqueKeysWithValues: (1...999).map {
        (bareNumeral(SefariaNavigationParser.hebrewNumeral(from: $0)), $0)
    })

    private static func bareNumeral(_ word: String) -> String {
        word.filter { !"׳״'\"".contains($0) }
    }

    /// A catalog candidate only. The caller must prove the exact text and,
    /// for an archive, rebind the selected edition to the requested row.
    static func localReference(_ input: String, works: [LibraryWork]) -> TextLocator? {
        guard input.count <= 1_000 else { return nil }
        let text = canonicalInput(input)
        var matched: LibraryWork?
        var length = 0
        var ambiguous = false
        for work in works where work.locator.backend != .otzaria {
            for name in [work.title, work.heTitle].compactMap({ $0 }) where !name.isEmpty {
                guard text.hasPrefix(name + " "), name.count >= length else { continue }
                if name.count == length {
                    if matched?.locator != work.locator { ambiguous = true }
                } else {
                    matched = work
                    length = name.count
                    ambiguous = false
                }
            }
        }
        guard !ambiguous, let work = matched else { return nil }
        let tail = String(text.dropFirst(length + 1))
        let address: String
        if tail.range(of: #"^[1-9][0-9]*[ab]?(?::[1-9][0-9]*)*$"#, options: .regularExpression) != nil {
            address = tail
        } else {
            let parts = tail.replacingOccurrences(of: ":", with: " ").split(separator: " ").map { bareNumeral(String($0)) }
            guard (1...4).contains(parts.count) else { return nil }
            var numbers = [String]()
            for part in parts {
                guard let number = numeralValues[part] ?? Int(part), number > 0, number <= 999_999 else { return nil }
                numbers.append(String(number))
            }
            if work.categories.starts(with: ["Talmud", "Bavli"]) {
                guard parts.count >= 2, let daf = Int(numbers[0]), daf >= 2,
                      parts[1] == "א" || parts[1] == "ב" else { return nil }
                let offset = (daf - 2) * 2 + (parts[1] == "ב" ? 1 : 0)
                numbers.replaceSubrange(0...1, with: [talmudAddress(offset: offset)])
            }
            address = numbers.joined(separator: ":")
        }
        return TextLocator(backend: work.locator.backend, workKey: work.locator.workKey,
                           position: .canonicalRef(work.title + " " + address),
                           archiveSelection: work.locator.archiveSelection)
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

    /// A named section takes its first address after a space. Subsequent
    /// levels follow an existing numeric chapter or folio after a colon.
    static func segmentPrefix(_ section: String) -> String {
        let addressed = section.range(of: #"(?:^|[ :])[0-9]+[ab]?$"#, options: .regularExpression) != nil
        return section + (addressed ? ":" : " ")
    }

    static func segmentRef(sectionRef: String, offset: Int) -> String {
        segmentPrefix(sectionRef) + String(offset)
    }

    static func workKey(from canonicalRef: String, knownTitles: [String]) -> String? {
        knownTitles.filter { canonicalRef == $0 || canonicalRef.hasPrefix($0 + " ") || canonicalRef.hasPrefix($0 + ", ") }
            .max(by: { $0.count < $1.count })
    }

    static func talmudAddress(offset: Int) -> String {
        "\(offset / 2 + 2)\(offset.isMultiple(of: 2) ? "a" : "b")"
    }

    static func sectionMatches(_ lhs: String, _ rhs: String) -> Bool {
        let lhs = canonicalInput(lhs)
        let rhs = canonicalInput(rhs)
        return lhs == rhs || lhs.hasPrefix(rhs + ":") || rhs.hasPrefix(lhs + ":")
    }

    static func sectionAncestors(of input: String, includeNamedSection: Bool = false) -> [String] {
        var current = canonicalInput(input)
        var result = [current]
        while let range = current.range(
            of: #":[0-9]+[ab]?(?:-[^:\s]+)?$"#,
            options: [.regularExpression, .caseInsensitive]
        ) {
            current.removeSubrange(range)
            result.append(current)
        }
        if includeNamedSection, let firstAddress = current.range(of: #" [0-9]+(?:-[0-9]+)?$"#, options: .regularExpression) {
            let named = String(current[..<firstAddress.lowerBound])
            if !named.isEmpty && segmentPrefix(named) == named + " " { result.append(named) }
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
        guard input.hasPrefix(segmentPrefix(section)) else { return nil }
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
