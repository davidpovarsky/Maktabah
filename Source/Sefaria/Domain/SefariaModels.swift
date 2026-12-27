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
    var text: SefariaJSONValue?
    // The legacy language bucket is only "he"/"en"; e.g. French is "en".
    // The v3 endpoint requires this actual family name in an edition selector.
    var languageFamilyName: String? = nil
    var versionTitleInHebrew: String? = nil
    // A supplementary selector is never evidence of the provider's default.
    var namedOnly: Bool? = nil
}

extension SefariaVersion {
    private enum CodingKeys: String, CodingKey {
        case versionTitle, language, actualLanguage, versionSource, license, versionNotes
        case priority, isPrimary, isSource, direction, text, languageFamilyName, versionTitleInHebrew, namedOnly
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
        versionTitleInHebrew = try values.decodeIfPresent(String.self, forKey: .versionTitleInHebrew)
        languageFamilyName = try values.decodeIfPresent(String.self, forKey: .languageFamilyName)
        namedOnly = try values.decodeIfPresent(Bool.self, forKey: .namedOnly)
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

    func asLibrarySection(selected: LibraryTextVersionSelection? = nil) -> LibraryTextSection {
        if DefaultEditionPolicy.contains(indexTitle) {
            let locator = TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(sectionRef))
            let groups = DefaultEditionPolicy.pageChoices(for: locator)
            if !groups.isEmpty, commentarySchema != false, versions.contains(where: { $0.text?.isNestedText == true }),
               versions.allSatisfy({ $0.text?.isCommentaryRows != false }) {
                return joinedPage(groups, selected: selected)
            }
            let choices = DefaultEditionPolicy.choices(for: locator)
            let section = auditedSection(choices, alternatives: choices, selected: selected)
            if selected?.language == "he" { return section }
            return MishnahEditionPolicy.applyingDefault(to: section)
        }

        let source = versions.first(where: { $0.isSource == true })
            ?? versions.first(where: { $0.isPrimary == true })
            ?? versions.first(where: { $0.language == "he" })
            ?? versions.first
        let translation = versions.first {
            ($0.versionTitle != source?.versionTitle || $0.language != source?.language)
                && ($0.language == "en" || $0.isSource != true)
        }
        return pairedSection(source: source, translation: translation)
    }

    private func auditedSection(_ choices: [DefaultEditionPolicy.Entry], alternatives: [DefaultEditionPolicy.Entry],
                                selected: LibraryTextVersionSelection?) -> LibraryTextSection {
        var verified = selected == nil
        func pick(_ role: LibraryTextCredit.Role) -> SefariaVersion? {
            let candidates = versions.filter { ($0.isSource ?? ($0.language == "he")) == (role == .source) }
            if let selected {
                return candidates.first {
                    SefariaExactIdentity.equal($0.versionTitle, selected.title) && $0.language == selected.language
                } ?? candidates.first(where: \.hasContent)
            }
            if let rule = choices.first(where: { $0.role == role }) {
                let matches = candidates.filter { rule.matches($0) }
                if matches.count == 1 { return matches[0] }
                verified = false
            }
            // Only the original page request could coalesce a default and a named selector.
            let defaults = candidates.filter { $0.namedOnly != true }
            if defaults.isEmpty && !candidates.isEmpty { verified = false }
            let current = defaults.filter { version in
                !alternatives.contains { $0.role == role && $0.identifies(version) }
            }
            let available = current.isEmpty ? defaults : current
            return available.first(where: \.hasContent)
        }
        var section = pairedSection(source: pick(.source), translation: pick(.translation))
        if section.locator.commentaryGroup == section.locator { section.defaultEditionAuditPassed = verified }
        return section
    }

    private func joinedPage(_ rules: [DefaultEditionPolicy.Entry], selected: LibraryTextVersionSelection?) -> LibraryTextSection {
        let byRef = Dictionary(grouping: rules, by: \.sectionRef)
        let count = versions.map { version in
            if case .array(let groups) = version.text { return groups.count }
            return 0
        }.max() ?? 0
        var rows: [LibraryTextSegment] = []
        var displayed: [TextVersionMetadata] = []
        var verified = true
        for index in 0..<count {
            let group = SefariaRef.segmentRef(sectionRef: sectionRef, offset: index + 1)
            // A missing group in a version is a hole, never permission to shift later addresses.
            let slices = versions.map { version in
                var slice = version
                if case .array(let groups) = version.text, groups.indices.contains(index) {
                    slice.text = groups[index]
                } else { slice.text = nil }
                return slice
            }
            let section = SefariaSection(ref: group,
                heRef: heRef.map { SefariaRef.hebrewSegmentRef(section: $0, number: index + 1) },
                sectionRef: group, indexTitle: indexTitle, next: nil, prev: nil,
                versions: slices, linksBySegment: [], origin: origin)
                .auditedSection(byRef[group] ?? [], alternatives: rules, selected: selected)
            if section.defaultEditionAuditPassed != true { verified = false }
            rows += section.segments.filter { !$0.primaryText.isEmpty || $0.translation?.isEmpty == false }
            for version in section.versions where !displayed.contains(version) { displayed.append(version) }
        }
        var page = librarySection(segments: rows, displayed: displayed)
        page.defaultEditionAuditPassed = verified
        return page
    }

    private func pairedSection(source: SefariaVersion?, translation: SefariaVersion?) -> LibraryTextSection {
        let locator = TextLocator(backend: .sefaria, workKey: indexTitle, position: .canonicalRef(sectionRef))
        let commentary = locator.commentaryPageCandidate != nil
        func metadata(_ version: SefariaVersion?, source: Bool) -> TextVersionMetadata? {
            guard let version, !commentary || version.hasContent else { return nil }
            var value = version.metadata
            if commentary { value.isSource = source }
            return value
        }
        let original = metadata(source, source: true)
        let translatedVersion = metadata(translation, source: false)
        let displayed = [original, translatedVersion].compactMap { $0 }
        let sourceCredit = commentary ? original?.credit : nil
        let translationCredit = commentary ? translatedVersion?.credit : nil
        if source?.text?.isNestedText == true || translation?.text?.isNestedText == true {
            return nestedLibrarySection(source: source?.text, translation: translation?.text, displayed: displayed)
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
                translation: index < translated.count ? translated[index] : nil,
                sourceCredit: sourceCredit, translationCredit: translationCredit
            )
        }
        return librarySection(segments: segments, displayed: displayed)
    }

    /// Source and translation are paired by address: one of them may lack a line.
    private func nestedLibrarySection(source: SefariaJSONValue?, translation: SefariaJSONValue?, displayed: [TextVersionMetadata]) -> LibraryTextSection {
        let sourceCredit = displayed.first { $0.credit.role == .source }?.credit
        let translationCredit = displayed.first { $0.credit.role == .translation }?.credit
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
                primaryText: row.text ?? "", translation: translation,
                sourceCredit: sourceCredit, translationCredit: translationCredit)
        }, displayed: displayed)
    }

    private func librarySection(segments: [LibraryTextSegment], displayed: [TextVersionMetadata]) -> LibraryTextSection {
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
            versions: displayed,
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
            isPrimary: isPrimary == true || isSource == true,
            heTitle: versionTitleInHebrew, isSource: isSource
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
        // A failed probe can need the original group and its provider-default retry.
        static let extraRequestLimit = 2
        private var remaining = 1 + extraRequestLimit

        func reserveDefaultRequest() throws {
            guard remaining > 0 else { throw LibraryBackendError.unavailableOffline }
            remaining -= 1
        }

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
        let range = canonical.range(
            of: #"\s+[0-9]+[ab]?(?::[0-9]+[ab]?)*(?:-\S+)?$"#,
            options: [.regularExpression, .caseInsensitive]
        )
        let inferred = range.map { String(canonical[..<$0.lowerBound]) } ?? canonical
        // A comma may be part of a work title or introduce a named node.
        // Only an audited section can disambiguate a missing indexTitle.
        var candidate = inferred
        if DefaultEditionPolicy.contains(inferred) { return inferred }
        while let comma = candidate.lastIndex(of: ",") {
            candidate = String(candidate[..<comma])
            guard DefaultEditionPolicy.contains(candidate) else { continue }
            let locator = TextLocator(backend: .sefaria, workKey: candidate, position: .canonicalRef(canonical))
            if !DefaultEditionPolicy.choices(for: locator).isEmpty { return candidate }
        }
        return inferred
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

#if canImport(ZIPFoundation)
import ZIPFoundation
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

/// A read-only snapshot indexed by the provider's unchanged one-based addresses.
private struct BundledMishnah: Decodable, Sendable {
    let title, heTitle, language, license, heWork: String
    let sourceURL: URL
    let chapters: [[String]]

    var metadata: TextVersionMetadata {
        .init(title: title, language: language, actualLanguage: language, sourceURL: sourceURL,
              license: license, notes: nil, isPrimary: true, heTitle: heTitle, isSource: true)
    }

    static let books: [String: Self] = {
        #if canImport(ZIPFoundation)
        guard let url = Bundle.main.url(forResource: "Mishnah", withExtension: "bundledata"),
              let archive = try? Archive(url: url, accessMode: .read, pathEncoding: nil) else { return [:] }
        func read(_ name: String) throws -> Data {
            guard let entry = archive[name] else { throw LibraryBackendError.invalidLocator }
            var data = Data()
            let crc = try archive.extract(entry) { data.append($0) }
            guard crc == entry.checksum else { throw LibraryBackendError.invalidLocator }
            return data
        }
        guard let data = try? read("books.json") else { return [:] }
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard Data(digest.utf8) == (try? read("books.sha256")) else { return [:] }
        #endif
        guard let books = try? JSONDecoder().decode([String: Self].self, from: data),
              Set(books.keys) == MishnahEditionPolicy.works,
              books.values.allSatisfy({ $0.title == MishnahEditionPolicy.edition.title &&
                  $0.language == MishnahEditionPolicy.edition.language && $0.license == "Public Domain" })
        else { return [:] }
        return books
        #else
        return [:]
        #endif
    }()

    static let hebrewKeys = Dictionary(uniqueKeysWithValues: books.map { ($0.value.heWork, $0.key) })

    func lines(_ chapter: Int) -> [String]? {
        guard chapter > 0, chapter <= chapters.count else { return nil }
        return chapters[chapter - 1]
    }

    func text(work: String, ref: String) -> String? {
        guard ref.hasPrefix(work + " ") else { return nil }
        let parts = ref.dropFirst(work.count + 1).split(separator: ":", omittingEmptySubsequences: false)
        guard let first = parts.first, let n = Int(first), let lines = lines(n) else { return nil }
        if parts.count == 1 { return lines.joined(separator: "\n") }
        guard parts.count == 2 else { return nil }
        let range = parts[1].split(separator: "-", omittingEmptySubsequences: false)
        guard range.count <= 2, let start = Int(range[0]), let end = Int(range[range.count - 1]),
              start > 0, start <= end, end <= lines.count else { return nil }
        return lines[(start - 1)..<end].joined(separator: "\n")
    }
}

extension MishnahEditionPolicy {
    static var bundledMetadata: TextVersionMetadata? { BundledMishnah.books.values.first?.metadata }
    static var bundledCredit: LibraryTextCredit? { bundledMetadata?.credit }

    static func metadata(for workKey: String) -> TextVersionMetadata? {
        guard works.contains(workKey) else { return nil }
        return BundledMishnah.books[workKey]?.metadata
    }

    static func allowsBundle(work: String, chapter: Int) -> Bool {
        let locator = TextLocator(backend: .sefaria, workKey: work, position: .canonicalRef("\(work) \(chapter)"))
        return DefaultEditionPolicy.choices(for: locator).contains { $0.role == .source && $0.selection == edition }
    }

    static func bundledSection(at locator: TextLocator) -> LibraryTextSection? {
        let key = locator.workKey
        guard locator.backend != .otzaria, works.contains(key), let book = BundledMishnah.books[key],
              case .canonicalRef(let raw) = locator.position else { return nil }
        let ref = SefariaRef.canonicalInput(raw)
        guard ref == key || ref.hasPrefix(key + " ") else { return nil }
        let address = ref == key ? "1" : String(ref.dropFirst(key.count + 1))
        guard let first = address.split(separator: ":").first, let chapter = Int(first),
              allowsBundle(work: key, chapter: chapter), let lines = book.lines(chapter), ref == key || book.text(work: key, ref: ref) != nil else { return nil }
        func at(_ number: Int) -> TextLocator {
            .init(backend: locator.backend, workKey: key, position: .canonicalRef("\(key) \(number)"))
        }
        let sectionRef = "\(key) \(chapter)"
        let heRef = book.heWork + " " + SefariaNavigationParser.hebrewNumeral(from: chapter)
        let segments = lines.enumerated().map { index, text in
            LibraryTextSegment(locator: .init(backend: locator.backend, workKey: key,
                position: .canonicalRef("\(sectionRef):\(index + 1)")),
                heRef: SefariaRef.hebrewSegmentRef(section: heRef, number: index + 1),
                primaryText: text, translation: nil)
        }
        return .init(locator: at(chapter), displayRef: sectionRef, heRef: heRef, segments: segments,
                     previous: chapter > 1 && allowsBundle(work: key, chapter: chapter - 1) ? at(chapter - 1) : nil,
                     next: chapter < book.chapters.count && allowsBundle(work: key, chapter: chapter + 1) ? at(chapter + 1) : nil,
                     versions: [book.metadata], links: [], origin: .offline)
    }

    static func applyingDefault(to section: LibraryTextSection) -> LibraryTextSection {
        let key = section.locator.workKey
        guard section.locator.backend != .otzaria, works.contains(key), let book = BundledMishnah.books[key] else { return section }
        // Pair only by exact ref. Never carry an old primary line across an edition gap.
        // A different division of a chapter breaks anchors even when the counts agree.
        guard let local = bundledSection(at: section.locator) else { return section }
        var rows = section.segments.map { row in
            let text = book.text(work: key, ref: row.locator.position.description) ?? ""
            return LibraryTextSegment(locator: row.locator, heRef: row.heRef, primaryText: text, translation: row.translation)
        }
        if local.locator == section.locator {
            let translations = Dictionary(rows.map { ($0.locator, $0) }, uniquingKeysWith: { first, _ in first })
            let known = Set(local.segments.map(\.locator))
            rows = local.segments.map { translations[$0.locator] ?? $0 } + rows.filter { !known.contains($0.locator) }
        }
        let source = rows.contains(where: { !$0.primaryText.isEmpty }) ? [book.metadata] : []
        let versions = source + section.versions.filter { $0.isSource == false || ($0.isSource == nil && $0.language == "en") }
        return .init(locator: section.locator, displayRef: section.displayRef, heRef: section.heRef, segments: rows,
                     previous: section.previous, next: section.next, versions: versions, links: section.links, origin: section.origin)
    }

    static func applyingDefault(to source: LibraryRelatedSource) -> LibraryRelatedSource {
        let key = source.locator.workKey
        guard works.contains(key), let book = BundledMishnah.books[key],
              DefaultEditionPolicy.choices(for: source.locator).contains(where: { $0.selection == edition }),
              case .canonicalRef(let ref) = source.locator.position else { return source }
        let text = book.text(work: key, ref: SefariaRef.canonicalInput(ref))
        return .init(locator: source.locator, displayRef: source.displayRef, heRef: source.heRef,
                     category: source.category, type: source.type, collectiveTitle: source.collectiveTitle,
                     heCollectiveTitle: source.heCollectiveTitle, primaryText: text, translation: source.translation,
                     versionTitle: text == nil ? nil : book.title, heVersionTitle: text == nil ? nil : book.heTitle,
                     license: text == nil ? nil : book.license, anchorRefs: source.anchorRefs)
    }
}

extension MishnahEditionPolicy {
    private static let numerals: [String: Int] = {
        var result: [String: Int] = [:]
        for n in 1...99 {
            let marked = SefariaNavigationParser.hebrewNumeral(from: n)
            result[marked] = n
            result[marked.filter { !"׳״".contains($0) }] = n
            result[String(n)] = n
        }
        return result
    }()

    // The ordinary reference search accepts prefixes and ranges. A replacement needs both
    // the entire tractate title and exactly two complete, in-bounds address components.
    static func otzariaRef(workKey: String, heRef: String) -> String? {
        guard heRef.hasPrefix("משנה ") || heRef.hasPrefix("פרקי אבות ") || heRef.hasPrefix("פרקי אבות,") else { return nil }
        let words = heRef.replacingOccurrences(of: "'", with: "׳").replacingOccurrences(of: "\"", with: "״")
            .split { $0.isWhitespace || $0 == "," || $0 == ":" }.map(String.init)
        guard words.count >= 4, let last = words.last, let line = numerals[last] else { return nil }
        var title = words.dropLast()
        let labelled = title.last == "משנה"
        if labelled { title = title.dropLast() }
        guard let number = title.last, let chapter = numerals[number] else { return nil }
        title = title.dropLast()
        if labelled {
            guard title.last == "פרק" else { return nil }
            title = title.dropLast()
        }
        let name = title.joined(separator: " ")
        guard let key = otzariaWork(name), let book = BundledMishnah.books[key],
              allowsBundle(work: key, chapter: chapter), let lines = book.lines(chapter), line <= lines.count else { return nil }
        // An opaque book id alone is never used to authorize a substitution.
        guard otzariaWork(workKey) == key else { return nil }
        return "\(key) \(chapter):\(line)"
    }

    static func otzariaWork(_ title: String) -> String? {
        if title == "פרקי אבות" { return "Pirkei Avot" }
        guard title.hasPrefix("משנה ") else { return nil }
        return BundledMishnah.hebrewKeys[title.replacingOccurrences(of: "משנה מסכת ", with: "משנה ")]
    }

    static func otzariaLine(title: String, heRef: String?, original: String) -> (text: String, credit: LibraryTextCredit)? {
        guard let heRef, let key = otzariaWork(title), let ref = otzariaRef(workKey: title, heRef: heRef),
              let book = BundledMishnah.books[key], let text = book.text(work: key, ref: ref),
              !original.localizedCaseInsensitiveContains("<h"),
              !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (text, book.metadata.credit)
    }
}

extension SefariaVersion {
    var hasContent: Bool {
        text?.segmentStrings.contains(where: { $0?.readerPlainText.isEmpty == false }) == true
    }
}

extension DefaultEditionPolicy.Entry {
    func identifies(_ version: SefariaVersion) -> Bool {
        SefariaExactIdentity.equal(version.versionTitle, selection.title) && version.language == selection.language
    }

    func matches(_ version: SefariaVersion) -> Bool {
        guard identifies(version),
              version.languageFamilyName.map({ $0 == languageFamilyName }) ?? true,
              (version.isSource ?? (version.language == "he")) == (role == .source),
              accepts(license: version.license), let text = version.text else { return false }
        return text.segmentStrings.filter { $0?.readerPlainText.isEmpty == false }.count == expectedCount
    }

    func matches(_ page: LibraryTextSection) -> Bool {
        guard page.versions.contains(where: {
            SefariaExactIdentity.equal($0.title, selection.title) && $0.language == selection.language
                && $0.credit.role == role && accepts(license: $0.license)
        }) else { return false }
        return page.segments.filter {
            let text = role == .source ? $0.primaryText : $0.translation
            return text?.readerPlainText.isEmpty == false
        }.count == expectedCount
    }
}

extension DefaultEditionPolicy {
    static func isPreferred(_ page: LibraryTextSection) -> Bool {
        let rules = pageChoices(for: page.locator)
        guard !rules.isEmpty else {
            return page.defaultEditionAuditPassed != false && choices(for: page.locator).allSatisfy { $0.matches(page) }
        }
        guard page.isCommentaryPage, page.defaultEditionAuditPassed == true else { return false }
        let groups = Dictionary(grouping: page.segments) { $0.locator.commentaryGroup?.position.description }
        return rules.allSatisfy { rule in
            let rows = groups[rule.sectionRef, default: []].filter {
                let text = rule.role == .source ? $0.primaryText : $0.translation
                return text?.readerPlainText.isEmpty == false
            }
            guard rows.count == rule.expectedCount, let version = page.versions.first(where: {
                $0.language == rule.selection.language && SefariaExactIdentity.equal($0.title, rule.selection.title)
                    && $0.credit.role == rule.role && rule.accepts(license: $0.license)
            }) else { return false }
            let expected = version.credit
            return rows.allSatisfy { (rule.role == .source ? $0.sourceCredit : $0.translationCredit) == expected }
        }
    }

    static func snippet(for target: TextLocator, in page: LibraryTextSection) -> String? {
        guard target.backend == page.locator.backend, target.workKey == page.locator.workKey,
              case .canonicalRef(let ref) = target.position else { return nil }
        for row in page.segments where target == page.locator ||
            SefariaRef.anchorReference(ref, contains: row.locator.position.description) {
            let source = row.primaryText.readerPlainText
            if !source.isEmpty { return source }
            if let translation = row.translation?.readerPlainText, !translation.isEmpty { return translation }
        }
        return nil
    }

    /// Relationship answers have no reliable per-line version witness. Resolve a
    /// switched snippet from the normal section provider when it becomes visible.
    static func preview(_ source: LibraryRelatedSource) -> LibraryRelatedSource {
        let choices = choices(for: source.locator)
        guard !choices.isEmpty else { return source }
        let bundled = MishnahEditionPolicy.applyingDefault(to: source)
        if bundled.versionTitle == MishnahEditionPolicy.edition.title,
           MishnahEditionPolicy.works.contains(source.locator.workKey) {
            if !choices.contains(where: { $0.role == .translation }) { return bundled }
            return withoutInlineText(bundled, keepingSource: true)
        }
        return withoutInlineText(source, keepingSource: false)
    }

    private static func withoutInlineText(_ source: LibraryRelatedSource, keepingSource: Bool) -> LibraryRelatedSource {
        .init(locator: source.locator, displayRef: source.displayRef, heRef: source.heRef,
              category: source.category, type: source.type, collectiveTitle: source.collectiveTitle,
              heCollectiveTitle: source.heCollectiveTitle, primaryText: keepingSource ? source.primaryText : nil,
              translation: nil, versionTitle: keepingSource ? source.versionTitle : nil,
              heVersionTitle: keepingSource ? source.heVersionTitle : nil, license: keepingSource ? source.license : nil,
              anchorRefs: source.anchorRefs)
    }
}
