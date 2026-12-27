import Foundation

enum BackendID: String, Codable, CaseIterable, Identifiable, Sendable {
    case otzaria
    case sefaria
    case sefariaEmbedded

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .otzaria: return "אוצריא"
        case .sefaria: return "ספריא (ישן)"
        case .sefariaEmbedded: return "ספריא"
        }
    }

    var englishDisplayName: String {
        switch self {
        case .otzaria: return "Otzaria"
        case .sefaria: return "Sefaria (Legacy)"
        case .sefariaEmbedded: return "Sefaria"
        }
    }
}

struct BackendCapabilities: OptionSet, Codable, Sendable {
    let rawValue: Int

    static let catalog = Self(rawValue: 1 << 0)
    static let reading = Self(rawValue: 1 << 1)
    static let navigation = Self(rawValue: 1 << 2)
    static let search = Self(rawValue: 1 << 3)
    static let authors = Self(rawValue: 1 << 4)
    static let links = Self(rawValue: 1 << 5)
    static let versions = Self(rawValue: 1 << 6)
    static let offlineLibrary = Self(rawValue: 1 << 7)
    static let offlineSearch = Self(rawValue: 1 << 8)
    static let workMetadata = Self(rawValue: 1 << 9)
}

enum TextPosition: Codable, Hashable, Sendable, CustomStringConvertible {
    case legacyLine(Int)
    case canonicalRef(String)

    private enum CodingKeys: String, CodingKey { case kind, integer, string }
    private enum Kind: String, Codable { case legacyLine, canonicalRef }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .legacyLine: self = .legacyLine(try values.decode(Int.self, forKey: .integer))
        case .canonicalRef: self = .canonicalRef(try values.decode(String.self, forKey: .string))
        }
    }

    var description: String {
        switch self {
        case .legacyLine(let value): return "line:\(value)"
        case .canonicalRef(let value): return value
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .legacyLine(let value):
            try values.encode(Kind.legacyLine, forKey: .kind)
            try values.encode(value, forKey: .integer)
        case .canonicalRef(let value):
            try values.encode(Kind.canonicalRef, forKey: .kind)
            try values.encode(value, forKey: .string)
        }
    }
}

struct TextLocator: Codable, Hashable, Sendable {
    let backend: BackendID
    let workKey: String
    let position: TextPosition

    var persistenceKey: String {
        let positionKey: String
        switch position {
        case .legacyLine(let value): positionKey = "line:\(value)"
        case .canonicalRef(let value): positionKey = "ref:\(value)"
        }
        return "\(backend.rawValue)|\(workKey)|\(positionKey)"
    }
}

extension TextLocator {
    /// An address only identifies a possible page. Only a loaded section
    /// can establish that the middle level groups comments.
    var commentaryPageCandidate: TextLocator? {
        guard backend == .sefaria, case .canonicalRef(let ref) = position,
              workKey.contains(" on "), !workKey.contains(","), ref.hasPrefix(workKey + " ") else { return nil }
        let address = LibraryCanonicalAddress.rangeStart(ref).dropFirst(workKey.count + 1)
        let levels = address.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(levels.count), let page = levels.first,
              levels.dropFirst().allSatisfy({ (Int($0) ?? 0) > 0 }) else { return nil }
        let number = page.last == "a" || page.last == "b" ? page.dropLast() : page
        guard (Int(number) ?? 0) > 0 else { return nil }
        return TextLocator(backend: backend, workKey: workKey, position: .canonicalRef(workKey + " " + page))
    }

    var commentaryGroup: TextLocator? {
        guard let page = commentaryPageCandidate, case .canonicalRef(let ref) = position else { return nil }
        let start = LibraryCanonicalAddress.rangeStart(ref)
        let prefix = page.position.description + ":"
        guard start.hasPrefix(prefix), let group = start.dropFirst(prefix.count).split(separator: ":").first else { return nil }
        return TextLocator(backend: backend, workKey: workKey, position: .canonicalRef(prefix + group))
    }
}

/// A canonical reader destination: load the section, optionally focus on a
/// specific segment within it.  Used by TOC, search-hit-to-reader routing,
/// and history restoration.
struct LibraryReaderDestination: Codable, Hashable, Sendable {
    /// The section to load (e.g., "Genesis 1" or a reading-unit locator).
    let sectionLocator: TextLocator
    /// An optional segment within the section to highlight/scroll to
    /// (e.g., "Genesis 1:3" or a specific line index).
    let focusLocator: TextLocator?
}

/// A navigable unit within a work, supplied by the backend provider.
/// The bottom-bar navigator uses these to show a picker/stepper of
/// chapters, folios, or reading-units instead of the legacy part/page sliders.
struct LibraryNavigationItem: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let title: String
    let index: Int

    var id: String { locator.persistenceKey }
}

/// The numeric end of a canonical reference, such as the "2a:7" of "Tosafot on Berakhot 2a:7".
enum LibraryCanonicalAddress {
    /// How many levels the address has: "Berakhot 2a:7" has two.
    static func depth(of ref: String) -> Int {
        let start = rangeStart(ref)
        guard let range = start.range(of: #"\s[0-9]+[ab]?(?::[0-9]+[ab]?)*$"#, options: .regularExpression) else { return 0 }
        return start[range].split(separator: ":").count
    }

    /// "Genesis 1:3-5" and "Genesis 1:3-2:4" begin at "Genesis 1:3".
    static func rangeStart(_ ref: String) -> String {
        guard let end = ref.range(of: #"(?<=[0-9ab])-[0-9]+[ab]?(?::[0-9]+[ab]?)*$"#, options: .regularExpression)
        else { return ref }
        return String(ref[..<end.lowerBound])
    }

    /// Where a passage is among the lines of a loaded section. A range is found
    /// by its first line, and a whole comment ("2a:7") by its own first line.
    static func index(of ref: String, in lines: [String]) -> Int? {
        if let exact = lines.firstIndex(of: ref) { return exact }
        let start = rangeStart(ref)
        if let first = lines.firstIndex(of: start) { return first }
        guard depth(of: start) > 1 else { return nil }
        return lines.firstIndex { $0.hasPrefix(start + ":") }
    }
}

enum LibraryReadingUnitPolicy {
    static func isWorkRoot(_ locator: TextLocator) -> Bool {
        switch locator.position {
        case .canonicalRef(let ref):
            return ref == locator.workKey
        case .legacyLine(let line):
            return line == 0
        }
    }

    static func resolve(_ locator: TextLocator, navigationItems: [LibraryNavigationItem]) throws -> TextLocator {
        guard isWorkRoot(locator) else { return locator }
        guard let first = navigationItems.first(where: { !isWorkRoot($0.locator) }) else {
            throw LibraryBackendError.invalidResponse("work root has no bounded reading unit")
        }
        return first.locator
    }

    static func requiresBoundedResolution(_ locator: TextLocator, hasExplicitLocator: Bool) -> Bool {
        isWorkRoot(locator) && !hasExplicitLocator
    }

    static func preferringRecent(_ locator: TextLocator, recentLocator: TextLocator?) -> TextLocator {
        guard isWorkRoot(locator), let recentLocator,
              recentLocator.backend == locator.backend,
              recentLocator.workKey == locator.workKey,
              !isWorkRoot(recentLocator) else { return locator }
        return recentLocator
    }
}

struct LibraryWork: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let title: String
    let heTitle: String?
    let categories: [String]
    let description: String?
    /// Backend-authored path used for scoped search. This must come from the
    /// backend catalog rather than localized presentation category labels.
    var searchPath: String? = nil

    var id: String { locator.persistenceKey }
}

struct LibraryAuthor: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let biography: String?
}

struct LibraryCatalogNode: Codable, Hashable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable { case category, work }
    let id: String
    let kind: Kind
    let title: String
    let heTitle: String?
    let work: LibraryWork?
    let children: [LibraryCatalogNode]
}

struct LibraryCatalogIdentityCollision: Equatable, Sendable {
    enum Kind: String, Sendable { case categoryIdentifier, workLocator }

    let kind: Kind
    let identifier: String
    let title: String
    let paths: [[String]]
}

enum LibraryCatalogIntegrityAudit {
    static func collisions(in roots: [LibraryCatalogNode]) -> [LibraryCatalogIdentityCollision] {
        struct Occurrence {
            let kind: LibraryCatalogIdentityCollision.Kind
            let identifier: String
            let title: String
            let path: [String]
        }

        var occurrences: [Occurrence] = []
        func collect(_ nodes: [LibraryCatalogNode], parentPath: [String]) {
            for node in nodes {
                if let work = node.work {
                    occurrences.append(.init(
                        kind: .workLocator,
                        identifier: work.locator.persistenceKey,
                        title: work.title,
                        path: parentPath
                    ))
                } else {
                    let path = parentPath + [node.title]
                    occurrences.append(.init(
                        kind: .categoryIdentifier,
                        identifier: node.id,
                        title: node.title,
                        path: path
                    ))
                    collect(node.children, parentPath: path)
                }
            }
        }
        collect(roots, parentPath: [])

        return Dictionary(grouping: occurrences) { "\($0.kind.rawValue)|\($0.identifier)" }
            .values
            .filter { $0.count > 1 }
            .map { group in
                LibraryCatalogIdentityCollision(
                    kind: group[0].kind,
                    identifier: group[0].identifier,
                    title: group[0].title,
                    paths: group.map(\.path)
                )
            }
            .sorted { lhs, rhs in
                if lhs.kind.rawValue != rhs.kind.rawValue { return lhs.kind.rawValue < rhs.kind.rawValue }
                return lhs.identifier < rhs.identifier
            }
    }
}

struct LibraryTOCNode: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let title: String
    let children: [LibraryTOCNode]
    var id: String { locator.persistenceKey }
}

struct LibraryNavigationStructure: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: String
    let nodes: [LibraryTOCNode]
}

/// A durable TOC preference is scoped to its provider and work, never a row
/// index or a process-local book identity. Older sessions omit this value.
struct ReaderTOCStructureSelection: Codable, Equatable, Sendable {
    let backend: BackendID
    let workKey: String
    let structureID: String

    func normalized(for locator: TextLocator?) -> Self? {
        guard let locator, locator.backend == backend, locator.workKey == workKey else { return nil }
        return self
    }
}

struct LibraryMetadataField: Codable, Hashable, Identifiable, Sendable {
    let key: String
    let label: String
    let value: String

    var id: String { key }

    init(key: String, label: String, value: String) {
        self.key = key
        self.label = label
        self.value = value
    }
}

struct LibraryWorkMetadata: Codable, Hashable, Sendable {
    let workKey: String
    let title: String
    let heTitle: String?
    let authors: [String]
    let description: String?
    let categories: [String]
    let factualFields: [LibraryMetadataField]

    init(
        workKey: String,
        title: String,
        heTitle: String? = nil,
        authors: [String] = [],
        description: String? = nil,
        categories: [String] = [],
        factualFields: [LibraryMetadataField] = []
    ) {
        self.workKey = workKey
        self.title = title
        self.heTitle = heTitle
        self.authors = authors
        self.description = description
        self.categories = categories
        self.factualFields = factualFields
    }
}

struct TextVersionMetadata: Codable, Hashable, Sendable {
    let title: String
    let language: String
    let actualLanguage: String?
    let sourceURL: URL?
    let license: String?
    let notes: String?
    let isPrimary: Bool
    var heTitle: String? = nil
    var isSource: Bool? = nil

    var credit: LibraryTextCredit {
        LibraryTextCredit(title: title, heTitle: heTitle, language: actualLanguage ?? language,
            role: (isSource ?? (isPrimary || language == "he")) ? .source : .translation,
            publisher: "Sefaria", sourceURL: sourceURL, rawLicense: license, notes: notes)
    }
}

struct LibraryTextSegment: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let heRef: String?
    let primaryText: String
    let translation: String?
    // Otzaria can mix the original lines and the bundled edition in a single unit.
    var sourceCredit: LibraryTextCredit? = nil
    var translationCredit: LibraryTextCredit? = nil
    var id: String { locator.persistenceKey }

    /// Backend-neutral name used by the reader. `primaryText` remains encoded for
    /// compatibility with already persisted values.
    var sourceText: String { primaryText }
}

enum LibraryReaderTextMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case source
    case translation
    case both

    var id: String { rawValue }
}

enum LibraryPresentationPolicy {
    static func prefersHebrew(localeIdentifier: String? = Locale.preferredLanguages.first) -> Bool {
        guard let language = localeIdentifier?.lowercased() else { return false }
        return language.hasPrefix("he") || language.hasPrefix("iw")
    }

    static func defaultReaderMode(localeIdentifier: String? = Locale.preferredLanguages.first) -> LibraryReaderTextMode {
        prefersHebrew(localeIdentifier: localeIdentifier) ? .source : .translation
    }

    static func text(
        source: String,
        translation: String?,
        mode: LibraryReaderTextMode
    ) -> String {
        let source = source.readerPlainText
        let translation = translation?.readerPlainText ?? ""
        switch mode {
        case .source:
            return source.isEmpty ? translation : source
        case .translation:
            return translation.isEmpty ? source : translation
        case .both:
            return [source, translation].filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }
}

enum LibraryTextDirection: String, Codable, Hashable, Sendable {
    case leftToRight
    case rightToLeft
    case natural

    static func inferred(from language: String?) -> Self {
        switch language?.lowercased() {
        case "he", "hebrew", "ar", "arabic", "arc", "aramaic": .rightToLeft
        case nil, "": .natural
        default: .leftToRight
        }
    }
}

struct LibraryReaderCapabilities: Codable, Hashable, Sendable {
    let availableModes: [LibraryReaderTextMode]
    let sourceDirection: LibraryTextDirection
    let translationDirection: LibraryTextDirection

    var supportsTranslation: Bool { availableModes.contains(.translation) }
}

public struct TextDeltaEvent: Codable, Hashable, Sendable {
    public let oldOffset: Int
    public let delta: Int

    public init(oldOffset: Int, delta: Int) {
        self.oldOffset = oldOffset
        self.delta = delta
    }

    public static func mapRange(_ range: NSRange, with events: [TextDeltaEvent]) -> NSRange {
        guard !events.isEmpty else { return range }
        var locDelta = 0
        for event in events {
            if range.location >= event.oldOffset {
                locDelta = event.delta
            } else {
                break
            }
        }
        let newLocation = range.location + locDelta

        var endDelta = 0
        let rangeEnd = range.location + range.length
        for event in events {
            if rangeEnd >= event.oldOffset {
                endDelta = event.delta
            } else {
                break
            }
        }
        let newEnd = rangeEnd + endDelta
        let newLength = max(0, newEnd - newLocation)
        return NSRange(location: max(0, newLocation), length: newLength)
    }

    public static func reverseMapOffset(_ displayedOffset: Int, with events: [TextDeltaEvent]) -> Int {
        var currentDelta = 0
        for event in events {
            let newPoint = event.oldOffset + event.delta
            if displayedOffset < newPoint {
                let oldPoint = event.oldOffset + currentDelta
                if displayedOffset >= oldPoint {
                    return max(0, event.oldOffset - 1)
                }
                break
            }
            currentDelta = event.delta
        }
        return max(0, displayedOffset - currentDelta)
    }
}

struct LibraryRenderedSegment: Codable, Hashable, Identifiable, Sendable {
    let rangeLocation: Int
    let rangeLength: Int
    let visualRangeLocation: Int
    let visualRangeLength: Int
    let segment: LibraryTextSegment

    var id: String { segment.id }
    var range: NSRange { NSRange(location: rangeLocation, length: rangeLength) }
    var visualRange: NSRange { NSRange(location: visualRangeLocation, length: visualRangeLength) }
    var locator: TextLocator { segment.locator }

    init(
        rangeLocation: Int,
        rangeLength: Int,
        visualRangeLocation: Int? = nil,
        visualRangeLength: Int? = nil,
        segment: LibraryTextSegment
    ) {
        self.rangeLocation = rangeLocation
        self.rangeLength = rangeLength
        self.visualRangeLocation = visualRangeLocation ?? rangeLocation
        self.visualRangeLength = visualRangeLength ?? rangeLength
        self.segment = segment
    }

    func contains(characterIndex: Int) -> Bool {
        characterIndex >= rangeLocation && characterIndex < rangeLocation + rangeLength
    }
}

/// Immutable reader payload that keeps semantic identity alongside the legacy
/// plain string consumed by Maktabah's existing text view.
struct LibraryReaderRenderModel: Codable, Hashable, Sendable {
    let text: String
    let mode: LibraryReaderTextMode
    let capabilities: LibraryReaderCapabilities
    let renderedSegments: [LibraryRenderedSegment]
    private(set) var commentaryPage: TextLocator?
    private(set) var cachedGroup: TextLocator?
    private(set) var focusInsertion: NSRange?

    /// Pure Foundation preprocessing runs outside the UI actor. UIKit/TextKit
    /// mutation stays with the original reader after its request-token fence.
    nonisolated static func prepare(
        section: LibraryTextSection, preferredMode: LibraryReaderTextMode, focus: TextLocator? = nil
    ) async throws -> LibraryReaderRenderModel {
        try Task.checkCancellation()
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let model = try LibraryReaderRenderModel(
                section: section, preferredMode: preferredMode, focus: focus, checkCancellation: Task.checkCancellation
            )
            try Task.checkCancellation()
            return model
        }
        return try await withTaskCancellationHandler {
            let model = try await task.value
            try Task.checkCancellation()
            return model
        } onCancel: { task.cancel() }
    }

    init(section: LibraryTextSection, preferredMode: LibraryReaderTextMode, focus: TextLocator? = nil) {
        self.init(section: section, preferredMode: preferredMode, focus: focus, checkCancellation: {})
    }

    init(
        section: LibraryTextSection, preferredMode: LibraryReaderTextMode, focus: TextLocator? = nil, checkCancellation: () throws -> Void
    ) rethrows {
        let rows = try section.segments.map { segment in
            try checkCancellation()
            return (segment.sourceText.readerPlainText, segment.translation?.readerPlainText ?? "")
        }
        let hasSource = rows.contains { !$0.0.isEmpty }
        let hasTranslation = rows.contains { !$0.1.isEmpty }
        var modes: [LibraryReaderTextMode] = []
        if hasSource { modes.append(.source) }
        if hasTranslation { modes.append(.translation) }
        if hasSource && hasTranslation { modes.append(.both) }
        if modes.isEmpty { modes = [.source] }

        let resolvedMode = modes.contains(preferredMode) ? preferredMode : (hasSource ? .source : .translation)
        let sourceVersion = section.versions.first(where: { $0.isSource == true })
            ?? section.versions.first(where: { $0.isPrimary })
            ?? section.versions.first(where: { LibraryTextDirection.inferred(from: $0.actualLanguage ?? $0.language) == .rightToLeft })
            ?? section.versions.first
        let translationVersion = section.versions.first(where: { $0.isSource == false }) ?? section.versions.first(where: { version in
            guard let sourceVersion else { return true }
            return version.title != sourceVersion.title || version.language != sourceVersion.language
        })
        capabilities = LibraryReaderCapabilities(
            availableModes: modes,
            sourceDirection: .inferred(from: sourceVersion?.actualLanguage ?? sourceVersion?.language),
            translationDirection: .inferred(from: translationVersion?.actualLanguage ?? translationVersion?.language)
        )
        mode = resolvedMode

        var output = ""
        var currentUTF16Offset = 0
        var mappings: [LibraryRenderedSegment] = []
        let commentaryPage = section.isCommentaryPage ? section.locator : nil
        self.commentaryPage = commentaryPage
        let cachedGroup = section.isCommentaryGroup ? section.locator : nil
        self.cachedGroup = cachedGroup
        let focusedIndex = focus.flatMap { target -> Int? in
            guard (commentaryPage != nil && target.commentaryPageCandidate == commentaryPage)
                || (cachedGroup != nil && target.commentaryGroup == cachedGroup) else { return nil }
            return LibraryCanonicalAddress.index(of: target.position.description,
                in: section.segments.map(\.locator.position.description))
        }
        // Resolve missing languages as when each group opened separately.
        // A hit missing from that language is the sole exception within a mixed group.
        var groupsWithText = Set<TextLocator>()
        if commentaryPage != nil, resolvedMode != .both {
            for (index, segment) in section.segments.enumerated() {
                try checkCancellation()
                let preferred = resolvedMode == .source ? rows[index].0 : rows[index].1
                if !preferred.isEmpty, let group = segment.locator.commentaryGroup { groupsWithText.insert(group) }
            }
        }
        for (index, segment) in section.segments.enumerated() {
            try checkCancellation()
            let (source, translation) = rows[index]
            let fallback = index == focusedIndex || (commentaryPage != nil &&
                segment.locator.commentaryGroup.map { !groupsWithText.contains($0) } == true)
            let block: String
            switch resolvedMode {
            case .source:
                block = fallback && source.isEmpty
                    ? Self.directional(translation, direction: capabilities.translationDirection)
                    : Self.directional(source, direction: capabilities.sourceDirection)
            case .translation:
                block = fallback && translation.isEmpty
                    ? Self.directional(source, direction: capabilities.sourceDirection)
                    : Self.directional(translation, direction: capabilities.translationDirection)
            case .both:
                let parts = [
                    Self.directional(source, direction: capabilities.sourceDirection),
                    Self.directional(translation, direction: capabilities.translationDirection)
                ].filter { !$0.isEmpty }
                block = parts.joined(separator: "\n")
            }
            guard !block.isEmpty else { continue }
            if !output.isEmpty {
                output += "\n\n"
                currentUTF16Offset += 2
            }
            let location = currentUTF16Offset
            output += block
            let utf16 = block.utf16
            let fullLength = utf16.count
            // A missing language supplied solely for focus was absent from
            // the original group. Remember its block separately from the text.
            if index == focusedIndex, (resolvedMode == .source && source.isEmpty ||
                resolvedMode == .translation && translation.isEmpty),
               cachedGroup != nil || segment.locator.commentaryGroup.map(groupsWithText.contains) == true {
                focusInsertion = NSRange(location: location, length: fullLength)
            }
            currentUTF16Offset += fullLength

            var leadTrim = 0
            for codeUnit in utf16 {
                if codeUnit == 0x202A || codeUnit == 0x202B || codeUnit == 0x202C {
                    leadTrim += 1
                } else {
                    break
                }
            }
            var trailTrim = 0
            for codeUnit in utf16.reversed() {
                if (leadTrim + trailTrim) >= fullLength { break }
                if codeUnit == 0x202A || codeUnit == 0x202B || codeUnit == 0x202C {
                    trailTrim += 1
                } else {
                    break
                }
            }
            let visualLocation = location + leadTrim
            let visualLength = max(0, fullLength - leadTrim - trailTrim)

            mappings.append(LibraryRenderedSegment(
                rangeLocation: location,
                rangeLength: fullLength,
                visualRangeLocation: visualLocation,
                visualRangeLength: visualLength,
                segment: segment
            ))
        }
        text = output
        renderedSegments = mappings
    }

    func renderedSegment(at characterIndex: Int) -> LibraryRenderedSegment? {
        renderedSegments.first { $0.contains(characterIndex: characterIndex) }
    }

    /// "בראשית, א, ב" for words chosen inside a page, or "בראשית, א, ב–ד" across
    /// verses. The section's own reference names only the place the page opened at.
    func sourceName(of range: NSRange, hebrew: Bool) -> String? {
        let names = renderedSegments.compactMap { rendered -> String? in
            guard NSIntersectionRange(rendered.range, range).length > 0 else { return nil }
            var name = rendered.segment.heRef
            if !hebrew, case .canonicalRef(let reference) = rendered.locator.position { name = reference }
            return name.flatMap { $0.isEmpty ? nil : $0 }
        }
        guard let first = names.first, let last = names.last else { return nil }
        guard first != last else { return first }
        // Verses of one chapter differ only after the last separator.
        let divides: (Character) -> Bool = { " :,".contains($0) }
        if let one = first.lastIndex(where: divides), let two = last.lastIndex(where: divides),
           first[...one] == last[...two] {
            return "\(first)–\(last[last.index(after: two)...])"
        }
        return "\(first) – \(last)"
    }

    /// Group-relative UTF-16 coordinates start at the full first block,
    /// including its direction marker, and end before the next group separator.
    func groupRange(_ group: TextLocator?, visual: Bool = false) -> NSRange? {
        guard let group, group == cachedGroup || (commentaryPage != nil && group.commentaryPageCandidate == commentaryPage),
              let first = renderedSegments.first(where: { $0.locator.commentaryGroup == group }),
              let last = renderedSegments.last(where: { $0.locator.commentaryGroup == group }) else { return nil }
        // Quote recovery excludes the outer controls from the displayed selection.
        return visual ? NSUnionRange(first.visualRange, last.visualRange) : NSUnionRange(first.range, last.range)
    }

    func storedGroupRange(_ range: NSRange, group: TextLocator?) -> NSRange? {
        guard let bounds = groupRange(group), var mapped = pageRange(range, within: bounds) else { return nil }
        if let extra = focusInsertion, NSLocationInRange(extra.location, bounds) {
            // Each block adds one two-newline separator. A selection split
            // by the extra block cannot safely be drawn as one range.
            if mapped.location >= extra.location {
                mapped.location += extra.length + 2
                guard NSMaxRange(mapped) <= NSMaxRange(bounds) else { return nil }
            } else if NSMaxRange(mapped) > extra.location { return nil }
        }
        return mapped
    }

    func pageRange(_ range: NSRange, within bounds: NSRange) -> NSRange? {
        guard range.location >= 0, range.location < bounds.length, range.length > 0,
              range.length <= bounds.length - range.location else { return nil }
        return NSRange(location: bounds.location + range.location, length: range.length)
    }

    /// Use a rendered comment for history, mode changes and the contents slider.
    func commentaryFocus(in section: TextLocator, requested: TextLocator?) -> TextLocator? {
        guard (commentaryPage == section && requested?.commentaryPageCandidate == section)
            || (cachedGroup == section && requested?.commentaryGroup == section) else { return nil }
        return renderedSegment(for: requested)?.locator
    }

    func renderedSegment(for locator: TextLocator?) -> LibraryRenderedSegment? {
        guard let locator else { return nil }
        if let exact = renderedSegments.first(where: { $0.locator == locator }) { return exact }
        // Links and quotations often name a range or a whole comment.
        guard locator.backend != .otzaria, case .canonicalRef(let ref) = locator.position else { return nil }
        let lines = renderedSegments.filter { $0.locator.workKey == locator.workKey && $0.locator.backend == locator.backend }
        return LibraryCanonicalAddress.index(of: ref, in: lines.map(\.locator.position.description)).map { lines[$0] }
    }

    private static func directional(_ value: String, direction: LibraryTextDirection) -> String {
        guard !value.isEmpty else { return "" }
        switch direction {
        case .rightToLeft: return "\u{202B}\(value)\u{202C}"
        case .leftToRight: return "\u{202A}\(value)\u{202C}"
        case .natural: return value
        }
    }
}

extension String {
    /// Where the source prints its text in bold (דיבור המתחיל and other quoted
    /// words), as ranges of `readerPlainText`.
    var readerBoldRanges: [NSRange] {
        guard utf8.contains(0x3C) else { return [] }
        let start: UInt16 = 0xE000, end: UInt16 = 0xE001
        let marked = replacingOccurrences(of: #"(?i)<(b|strong)>"#, with: "\u{E000}", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</(b|strong)>"#, with: "\u{E001}", options: .regularExpression)
            .readerPlainText
        var plain: [UInt16] = [], ranges: [NSRange] = [], open: Int?
        for unit in marked.utf16 {
            if unit == start { open = open ?? plain.count }
            else if unit == end {
                if let from = open, plain.count > from { ranges.append(NSRange(location: from, length: plain.count - from)) }
                open = nil
            } else { plain.append(unit) }
        }
        // Markers beside outer spaces can shift the text; then claim nothing.
        return String(decoding: plain, as: UTF16.self) == readerPlainText ? ranges : []
    }

    /// The same for a commentary. Rashi and Tosafot on the Talmud, and others,
    /// are not marked but always part the quoted words with a dash.
    var readerCommentaryEmphasis: [NSRange] {
        let bold = readerBoldRanges
        guard bold.isEmpty else { return bold }
        let text = readerPlainText
        guard let match = text.range(of: #"^[^\n–—]{2,120}?(?=\s[-–—]\s)"#, options: .regularExpression) else { return [] }
        return [NSRange(match, in: text)]
    }

    var readerPlainText: String {
        var value = self
        // Preserve transformation order: decoded literal markup must not be
        // stripped, and entities produced by later passes are not re-decoded.
        if value.utf8.contains(0x3C) { // <
            value = value.replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
                .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        }
        if value.utf8.contains(0x26) { // &
            value = value.replacingOccurrences(of: "&nbsp;", with: " ")
                .replacingOccurrences(of: "&thinsp;", with: "\u{2009}")
                .replacingOccurrences(of: "&#8201;", with: "\u{2009}")
                .replacingOccurrences(of: "&ensp;", with: "\u{2002}")
                .replacingOccurrences(of: "&emsp;", with: "\u{2003}")
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"")
        }
        if value.utf8.contains(0x7B) { // {
            value = value.replacingOccurrences(of: #"\{[psפס]\}"#, with: "\n", options: .regularExpression)
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct LibraryTextLink: Codable, Hashable, Sendable {
    let ref: String?
    let heRef: String?
    let category: String?
    let type: String?
    let anchorRef: String?
    let sourceRef: String?
}

struct LibraryRelatedSource: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let displayRef: String
    let heRef: String?
    let category: String
    let type: String
    let collectiveTitle: String?
    let heCollectiveTitle: String?
    let primaryText: String?
    let translation: String?
    let versionTitle: String?
    let heVersionTitle: String?
    let license: String?
    let anchorRefs: [String]

    init(
        locator: TextLocator,
        displayRef: String,
        heRef: String?,
        category: String,
        type: String,
        collectiveTitle: String?,
        heCollectiveTitle: String?,
        primaryText: String?,
        translation: String?,
        versionTitle: String?,
        heVersionTitle: String?,
        license: String?,
        anchorRefs: [String] = []
    ) {
        self.locator = locator
        self.displayRef = displayRef
        self.heRef = heRef
        self.category = category
        self.type = type
        self.collectiveTitle = collectiveTitle
        self.heCollectiveTitle = heCollectiveTitle
        self.primaryText = primaryText
        self.translation = translation
        self.versionTitle = versionTitle
        self.heVersionTitle = heVersionTitle
        self.license = license
        self.anchorRefs = anchorRefs
    }

    var id: String {
        "\(locator.persistenceKey)|\(type)|\(category)|\(versionTitle ?? "")|\(anchorRefs.joined(separator: ","))"
    }
}

struct LibraryRelatedTopic: Codable, Hashable, Identifiable, Sendable {
    let slug: String
    let titleHe: String?
    let titleEn: String?

    var id: String { slug }
}

struct LibraryTextSection: Codable, Hashable, Sendable {
    enum Origin: String, Codable, Sendable { case offline, remote, diskCache }
    let locator: TextLocator
    let displayRef: String
    let heRef: String?
    let segments: [LibraryTextSegment]
    let previous: TextLocator?
    let next: TextLocator?
    let versions: [TextVersionMetadata]
    let links: [LibraryTextLink]
    let origin: Origin

    // nil on older payloads. A negative schema must win even if a partial
    // response happens to look like a page of comments.
    var commentaryStructure: Bool? = nil
    var fallbackPassage: TextLocator? = nil
    // Display credits alone cannot prove language family or selector provenance.
    var defaultEditionAuditPassed: Bool? = nil

    var isCommentaryGroup: Bool {
        guard locator.commentaryGroup == locator, commentaryStructure != false else { return false }
        return !segments.isEmpty && segments.allSatisfy {
            $0.locator != locator && $0.locator.commentaryGroup == locator
        }
    }

    func replacesSavedGroup(_ group: TextLocator?) -> Bool {
        isCommentaryPage && group?.commentaryPageCandidate == locator
    }

    var isCommentaryPage: Bool {
        guard locator.commentaryPageCandidate == locator else { return false }
        if let commentaryStructure { return commentaryStructure }
        return !segments.isEmpty && segments.allSatisfy {
            $0.locator.commentaryPageCandidate == locator && $0.locator.commentaryGroup != $0.locator
        }
    }
}

struct LibrarySearchRequest: Codable, Hashable, Sendable {
    let query: String
    let offset: Int
    let limit: Int
    var filters: [String] = []
    /// Canonical work identities for backends that need a safe unfiltered
    /// fallback when no authoritative server-side filter is available.
    var scopeWorkKeys: [String] = []
    var options = LibrarySearchOptions()
}

enum ReaderSearchHighlightPolicy {
    static func clear(
        searchText: inout String,
        highlightTerms: inout [String]?,
        focusLocator: inout TextLocator?,
        selectedLocator: inout TextLocator?,
        inspectorIsVisible: Bool
    ) {
        searchText = ""
        highlightTerms = nil
        if !inspectorIsVisible, selectedLocator == focusLocator {
            selectedLocator = nil
        }
        focusLocator = nil
    }

    static func shouldClearAfterManualScroll(
        startOffsetY: Double?,
        currentOffsetY: Double,
        viewportHeight: Double,
        hasActiveHighlight: Bool
    ) -> Bool {
        guard hasActiveHighlight, let startOffsetY else { return false }
        return abs(currentOffsetY - startOffsetY) >= max(96, viewportHeight * 0.2)
    }
}

enum LibrarySearchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case phrase
    case contains
    case or
    case near

    var id: Self { self }
}

enum LibrarySearchMatchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case exact
    case hebrewLemmatized

    var id: Self { self }
}

enum LibrarySearchSortOrder: String, Codable, CaseIterable, Identifiable, Sendable {
    case relevance
    case canonical
    case chronological

    var id: Self { self }
}

struct LibrarySearchOptions: Codable, Hashable, Sendable {
    var searchMode: LibrarySearchMode = .phrase
    var matchMode: LibrarySearchMatchMode = .hebrewLemmatized
    var wordDistance: Int = 10
    var sortOrder: LibrarySearchSortOrder = .relevance
    var reverseSort = false
}

struct LibrarySearchHit: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let displayRef: String
    let heRef: String?
    let snippet: String
    let score: Double?
    var versionTitle: String? = nil
    var language: String? = nil
    /// Whether this edition translates the work, when the source says so; nil when it does not say.
    var isTranslation: Bool? = nil
    var id: String {
        "\(locator.persistenceKey)|\(versionTitle ?? "")|\(language ?? "")"
    }
}

struct LibrarySearchPage: Codable, Hashable, Sendable {
    struct SourceEvidence: Codable, Hashable, Sendable {
        let backend: BackendID
        let rawHitCount: Int
        let allRowsMapped: Bool
        /// Verbatim source relation. Missing/unrecognized is never inferred eq.
        let totalRelation: String?
    }
    let hits: [LibrarySearchHit]
    let total: Int
    let nextOffset: Int?
    var sourceEvidence: SourceEvidence? = nil
}

/// Encapsulates generic backend pagination continuation state, truthful monotonic totals,
/// and protection against non-advancing offset loops.
public struct BackendPaginationState: Sendable, Equatable {
    public private(set) var nextOffset: Int?
    public private(set) var totalResults: Int
    public private(set) var loadedCount: Int
    public private(set) var lastCommittedOffset: Int?

    public var lastRequestedOffset: Int? { lastCommittedOffset }

    public init(
        nextOffset: Int? = nil,
        totalResults: Int = 0,
        loadedCount: Int = 0,
        lastCommittedOffset: Int? = nil
    ) {
        self.nextOffset = nextOffset
        self.totalResults = totalResults
        self.loadedCount = loadedCount
        self.lastCommittedOffset = lastCommittedOffset
    }

    /// `nextOffset` is the authoritative continuation signal, validated against non-advancing loops.
    public var hasMore: Bool {
        guard let next = nextOffset, next > 0 else { return false }
        if let last = lastCommittedOffset, next <= last { return false }
        return true
    }

    /// Resets state for a new search generation.
    public mutating func reset() {
        nextOffset = nil
        totalResults = 0
        loadedCount = 0
        lastCommittedOffset = nil
    }

    /// Applies the first page of results from the backend.
    public mutating func applyInitialPage(pageTotal: Int, nextOffset: Int?, count: Int) {
        self.lastCommittedOffset = 0
        self.loadedCount = count
        if let next = nextOffset, next > 0 {
            self.nextOffset = next
        } else {
            self.nextOffset = nil
        }
        let lowerBound = count + (self.nextOffset != nil ? 1 : 0)
        self.totalResults = max(pageTotal, lowerBound)
    }

    /// Applies a subsequent page of results from the backend, validating continuation against the requested offset.
    public mutating func applyNextPage(requestedOffset: Int, pageTotal: Int, nextOffset: Int?, count: Int) {
        self.lastCommittedOffset = requestedOffset
        self.loadedCount += count

        // Loop protection: if the backend returned a non-advancing offset, terminate safely.
        if let next = nextOffset, next > requestedOffset {
            self.nextOffset = next
        } else {
            self.nextOffset = nil
        }

        // Monotonic total: totals never shrink on later pages, and lower bound respects loaded count.
        let lowerBound = self.loadedCount + (self.nextOffset != nil ? 1 : 0)
        self.totalResults = max(self.totalResults, max(pageTotal, lowerBound))
    }

    public mutating func applyNextPage(pageTotal: Int, nextOffset: Int?, count: Int) {
        let req = self.nextOffset ?? 0
        applyNextPage(requestedOffset: req, pageTotal: pageTotal, nextOffset: nextOffset, count: count)
    }
}

enum LibraryBackendError: LocalizedError, Equatable, Sendable {
    case capabilityUnavailable
    case staleRequest
    case invalidLocator
    case unavailableOffline
    case unsupportedSchema(found: String, supported: [String])
    case invalidResponse(String)
    case httpStatus(Int)
    case corruptData(String)
    case insufficientDiskSpace(required: Int64, available: Int64)

    var errorDescription: String? {
        switch self {
        case .capabilityUnavailable:
            return NSLocalizedString("This library source does not provide that capability.", comment: "")
        case .staleRequest:
            return NSLocalizedString("The library source changed before the request completed.", comment: "")
        case .invalidLocator:
            return NSLocalizedString("The saved text location is invalid.", comment: "")
        case .unavailableOffline:
            return NSLocalizedString("This text is not downloaded and the network is unavailable.", comment: "")
        case .unsupportedSchema(let found, let supported):
            return String(format: NSLocalizedString(
                "Sefaria offline schema %@ requires an app update (supported: %@).", comment: ""
            ), found, supported.joined(separator: ", "))
        case .invalidResponse(let reason):
            return String(format: NSLocalizedString("Invalid server response: %@", comment: ""), reason)
        case .httpStatus(let status) where (500...599).contains(status):
            // A server fault, already retried once: plain words and a retry, not a status code.
            return NSLocalizedString("The server could not answer right now. Try again.", comment: "")
        case .httpStatus(let status):
            return String(format: NSLocalizedString("The server returned HTTP %lld.", comment: ""), Int64(status))
        case .corruptData(let reason):
            return String(format: NSLocalizedString("Downloaded library data is corrupt: %@", comment: ""), reason)
        case .insufficientDiskSpace(let required, let available):
            return String(format: NSLocalizedString(
                "Not enough free space (requires %lld bytes; %lld available).", comment: ""
            ), required, available)
        }
    }
}

/// A missing title means the edition is unknown, even when the project is known.
struct LibraryTextCredit: Codable, Hashable, Sendable {
    enum Role: String, Codable, Sendable { case source, translation }
    enum License: String, Codable, Sendable {
        case publicDomain = "Public Domain"
        case cc0 = "CC0"
        case ccBY = "CC BY"
        case ccBYSA = "CC BY-SA"
        case ccBYND = "CC BY-ND"
        case ccBYNC = "CC BY-NC"
        case ccBYNCSA = "CC BY-NC-SA"
        case ccBYNCND = "CC BY-NC-ND"
        case copyright = "Copyright"
        case unknown = "Unknown"
    }

    let title: String?
    let heTitle: String?
    let language: String?
    let role: Role
    let publisher: String?
    let sourceURL: URL?
    let rawLicense: String?
    let notes: String?
    let licenseEvidenceURL: URL?

    init(
        title: String? = nil, heTitle: String? = nil, language: String? = nil,
        role: Role, publisher: String? = nil, sourceURL: URL? = nil,
        rawLicense: String? = nil, notes: String? = nil, licenseEvidenceURL: URL? = nil
    ) {
        self.title = Self.nonempty(title) == nil ? nil : title
        self.heTitle = Self.nonempty(heTitle)
        self.language = Self.nonempty(language)
        self.role = role
        self.publisher = Self.nonempty(publisher)
        self.sourceURL = sourceURL
        self.rawLicense = rawLicense
        self.notes = notes
        self.licenseEvidenceURL = licenseEvidenceURL
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text.lowercased() != "unknown" else { return nil }
        return text
    }

    var license: License { parsedLicense.0 }
    var licenseVersion: String? { parsedLicense.1 }

    private var parsedLicense: (License, String?) {
        guard let label = Self.nonempty(rawLicense)?.uppercased() else { return (.unknown, nil) }
        switch label {
        case "PD", "PUBLIC DOMAIN": return (.publicDomain, nil)
        case "COPYRIGHT", "ALL RIGHTS RESERVED", "כל הזכויות שמורות לתא שמע",
             "כל הזכויות שמורות למכון בית אהרן וישראל": return (.copyright, nil)
        default: break
        }

        // Require a whole label. Prefix matching could silently drop NC, ND or a custom restriction.
        var parts = label.split { $0 == "-" || $0.isWhitespace }
        var version: String?
        if parts.last == "INTERNATIONAL" || parts.last == "UNIVERSAL" { parts.removeLast() }
        if let last = parts.last, ["1.0", "2.0", "2.5", "3.0", "4.0"].contains(last) {
            version = String(parts.removeLast())
        }
        let family: License
        switch parts.joined(separator: "-") {
        case "CC0", "CC-0": family = .cc0
        case "CC-BY": family = .ccBY
        case "CC-BY-SA": family = .ccBYSA
        case "CC-BY-ND": family = .ccBYND
        case "CC-BY-NC": family = .ccBYNC
        case "CC-BY-NC-SA": family = .ccBYNCSA
        case "CC-BY-NC-ND": family = .ccBYNCND
        default: return (.unknown, nil)
        }
        return (family, version)
    }

    var licenseURL: URL? {
        let (family, version) = parsedLicense
        guard let version else { return nil }
        if family == .cc0 {
            return version == "1.0" ? URL(string: "https://creativecommons.org/publicdomain/zero/1.0/") : nil
        }
        guard family.rawValue.hasPrefix("CC "), version != "1.0" else { return nil }
        let code = family.rawValue.dropFirst(3).lowercased()
        return URL(string: "https://creativecommons.org/licenses/\(code)/\(version)/")
    }

    /// Exact source.name aliases only. Otzaria's metadata does not identify a Sefaria edition.
    static func otzaria(sourceName: String?) -> Self {
        let project = nonempty(sourceName)
        let terms = "https://github.com/Otzaria/otzaria-library/blob/962105f5db6ec6e5d96c5eb2cb3654f8fd7916c3/README.md"
        func source(_ site: String, _ label: String? = nil, evidence: String? = nil) -> Self {
            Self(role: .source, publisher: project, sourceURL: URL(string: site),
                 rawLicense: label, licenseEvidenceURL: evidence.flatMap { URL(string: $0) })
        }
        switch project?.lowercased() {
        case "sefaria", "sefariatootzaria", "ספריא":
            return source("https://www.sefaria.org/")
        case "dicta", "dictatootzaria", "דיקטה":
            return source("https://library.dicta.org.il/", "CC BY-SA 4.0",
                          evidence: "https://github.com/Dicta-Israel-Center-for-Text-Analysis/Dicta-Library-Download")
        case "wikisource", "wikisourcetootzaria", "ויקיטקסט":
            return source("https://he.wikisource.org/", "CC BY-SA 4.0",
                          evidence: "https://he.wikisource.org/wiki/ויקיטקסט:זכויות_יוצרים")
        case "toratemet", "toratemettootzaria", "torat emet", "תורת אמת":
            return source("https://www.toratemetfreeware.com/online/", "CC BY-NC-SA 2.5", evidence: terms)
        case "tashma", "tashmatootzaria", "תא שמע":
            return source("https://tashma.co.il/", "כל הזכויות שמורות לתא שמע", evidence: terms)
        case "beit-aharon-veyisrael", "beitaharonveyisraeltootzaria":
            return source("https://machon.co.il/", "כל הזכויות שמורות למכון בית אהרן וישראל", evidence: terms)
        case "pninim", "pninimtootzaria", "פנינים":
            return source("https://pninim.org/", "GNU FDL v1.3", evidence: terms)
        case "national-library", "national-librarytootzaria", "הספרייה הלאומית":
            return source("https://www.nli.org.il/", "CC BY-NC-SA 4.0", evidence: terms)
        case "wiki_jewish_books", "wikijewishbookstootzaria", "אוצר הספרים היהודי השיתופי":
            return source("https://wiki.jewishbooks.org.il/", evidence: terms)
        case "ben-yehuda", "ben-yehudatootzaria", "ben yehuda", "בן יהודה", "בן־יהודה":
            return source("https://benyehuda.org/", evidence: "https://benyehuda.org/page/about")
        case "morebooks", "otzaria", "אוצריא":
            // The project's terms changed and the source field gives no release date.
            return Self(role: .source, publisher: "Otzaria", sourceURL: URL(string: "https://otzaria.org/"),
                        licenseEvidenceURL: URL(string: terms))
        default:
            return Self(role: .source, publisher: project)
        }
    }
}

struct LibraryDisplayedTextVersion: Hashable, Sendable {
    let title: String
    let language: String
    let credit: LibraryTextCredit
}

extension LibraryTextSection {
    func credits(mode: LibraryReaderTextMode, otzaria: LibraryTextCredit? = nil,
                 rendered: LibraryReaderRenderModel? = nil) -> [LibraryTextCredit] {
        var result: [LibraryTextCredit] = []
        // A focused comment or a group missing one language may draw the other column.
        let model = rendered ?? (isCommentaryPage || isCommentaryGroup
            ? LibraryReaderRenderModel(section: self, preferredMode: mode) : nil)
        let mode = model?.mode ?? mode
        let rows = model?.renderedSegments.map(\.segment) ?? segments
        let source = otzaria ?? soleCredit(for: .source) ?? LibraryTextCredit(role: .source)
        let translation = soleCredit(for: .translation) ?? LibraryTextCredit(role: .translation)
        for segment in rows where !segment.primaryText.readerPlainText.isEmpty {
            if mode == .translation && (model == nil || segment.translation?.readerPlainText.isEmpty == false) { continue }
            let credit = segment.sourceCredit ?? source
            if !result.contains(credit) { result.append(credit) }
        }
        for segment in rows where segment.translation?.readerPlainText.isEmpty == false {
            if mode == .source && (model == nil || !segment.primaryText.readerPlainText.isEmpty) { continue }
            let credit = segment.translationCredit ?? translation
            if !result.contains(credit) { result.append(credit) }
        }
        return result
    }

    // A page can identify a missing segment credit only when that role has one edition.
    private func soleCredit(for role: LibraryTextCredit.Role) -> LibraryTextCredit? {
        // The historic "Otzaria local library" placeholder is not an edition.
        guard role != .source || locator.backend != .otzaria else { return nil }
        let matches = versions.filter { $0.credit.role == role }
        return matches.count == 1 ? matches.first?.credit : nil
    }

    func displayedTextVersion(for line: TextLocator, in model: LibraryReaderRenderModel) -> LibraryDisplayedTextVersion? {
        guard line.backend == locator.backend, line.workKey == locator.workKey,
              let segment = model.renderedSegments.first(where: { $0.locator == line })?.segment,
              // A rendered row without a translation shows its source even in translation mode.
              model.mode != .translation || segment.translation?.readerPlainText.isEmpty != false,
              !segment.primaryText.readerPlainText.isEmpty, segments.contains(segment),
              let credit = segment.sourceCredit ?? soleCredit(for: .source), let title = credit.title,
              let language = credit.language else { return nil }
        // The corrections server counts code points, so a vowel point counts too.
        return .init(title: String(title.unicodeScalars.prefix(200)), language: language, credit: credit)
    }
}
