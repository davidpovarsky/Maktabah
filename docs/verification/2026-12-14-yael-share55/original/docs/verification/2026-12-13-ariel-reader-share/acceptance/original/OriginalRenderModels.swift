import Foundation

struct LibraryReaderDestination: Codable, Hashable, Sendable {
    /// The section to load (e.g., "Genesis 1" or a reading-unit locator).
    let sectionLocator: TextLocator
    /// An optional segment within the section to highlight/scroll to
    /// (e.g., "Genesis 1:3" or a specific line index).
    let focusLocator: TextLocator?
}


struct TextVersionMetadata: Codable, Hashable, Sendable {
    let title: String
    let language: String
    let actualLanguage: String?
    let sourceURL: URL?
    let license: String?
    let notes: String?
    let isPrimary: Bool
}

struct LibraryTextSegment: Codable, Hashable, Identifiable, Sendable {
    let locator: TextLocator
    let heRef: String?
    let primaryText: String
    let translation: String?
    var id: String { locator.persistenceKey }

    /// Backend-neutral name used by the reader. `primaryText` remains encoded for
    /// compatibility with already persisted values.
    var sourceText: String { primaryText }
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

    /// Pure Foundation preprocessing runs outside the UI actor. UIKit/TextKit
    /// mutation stays with the original reader after its request-token fence.
    nonisolated static func prepare(
        section: LibraryTextSection, preferredMode: LibraryReaderTextMode
    ) async throws -> LibraryReaderRenderModel {
        try Task.checkCancellation()
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let model = try LibraryReaderRenderModel(
                section: section, preferredMode: preferredMode, checkCancellation: Task.checkCancellation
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

    init(section: LibraryTextSection, preferredMode: LibraryReaderTextMode) {
        self.init(section: section, preferredMode: preferredMode, checkCancellation: {})
    }

    init(
        section: LibraryTextSection, preferredMode: LibraryReaderTextMode, checkCancellation: () throws -> Void
    ) rethrows {
        let hasSource = try section.segments.contains {
            try checkCancellation()
            return !$0.sourceText.readerPlainText.isEmpty
        }
        let hasTranslation = try section.segments.contains {
            try checkCancellation()
            return !($0.translation?.readerPlainText ?? "").isEmpty
        }
        var modes: [LibraryReaderTextMode] = []
        if hasSource { modes.append(.source) }
        if hasTranslation { modes.append(.translation) }
        if hasSource && hasTranslation { modes.append(.both) }
        if modes.isEmpty { modes = [.source] }

        let resolvedMode = modes.contains(preferredMode) ? preferredMode : (hasSource ? .source : .translation)
        let sourceVersion = section.versions.first(where: { $0.isPrimary })
            ?? section.versions.first(where: { LibraryTextDirection.inferred(from: $0.actualLanguage ?? $0.language) == .rightToLeft })
            ?? section.versions.first
        let translationVersion = section.versions.first(where: { version in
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
        for segment in section.segments {
            try checkCancellation()
            let source = segment.sourceText.readerPlainText
            let translation = segment.translation?.readerPlainText ?? ""
            let block: String
            switch resolvedMode {
            case .source:
                block = Self.directional(source, direction: capabilities.sourceDirection)
            case .translation:
                block = Self.directional(translation, direction: capabilities.translationDirection)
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

    func renderedSegment(for locator: TextLocator?) -> LibraryRenderedSegment? {
        guard let locator else { return nil }
        return renderedSegments.first { $0.locator == locator }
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
}


public enum OtzariaUnitMode: String, Equatable, Codable, Sendable {
    case line
    case paragraph
    case chapter

    public var storageValue: String {
        switch self {
        case .line: return "line"
        case .paragraph: return "paragraph"
        case .chapter: return "chapter"
        }
    }

    public init(storageValue: String) {
        switch storageValue {
        case "line", "sourceLine":
            self = .line
        case "chapter":
            self = .chapter
        case "paragraph", "leaf", "automatic":
            self = .paragraph
        default:
            if storageValue.hasPrefix("tocLevel:") {
                self = .chapter
            } else {
                self = .paragraph
            }
        }
    }
}


enum ReaderScrollTarget: Equatable, Sendable {
    case top
    case bottom
}

