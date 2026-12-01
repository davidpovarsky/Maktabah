import Foundation
struct ArabicRenderResult {
    let sourceText: String
    let attributedString: NSAttributedString
    let replacementEvents: [HonorificReplacementEvent]
    let footnoteRanges: [NSRange]
    let harakatEvents: [TextDeltaEvent]
    let cleaningEvents: [TextDeltaEvent]

    init(
        sourceText: String,
        attributedString: NSAttributedString,
        replacementEvents: [HonorificReplacementEvent],
        footnoteRanges: [NSRange],
        harakatEvents: [TextDeltaEvent] = [],
        cleaningEvents: [TextDeltaEvent] = []
    ) {
        self.sourceText = sourceText
        self.attributedString = attributedString
        self.replacementEvents = replacementEvents
        self.footnoteRanges = footnoteRanges
        self.harakatEvents = harakatEvents
        self.cleaningEvents = cleaningEvents
    }

    func displayedRange(forSourceRange range: NSRange) -> NSRange {
        let afterHarakat = TextDeltaEvent.mapRange(range, with: harakatEvents)
        let afterCleaning = TextDeltaEvent.mapRange(afterHarakat, with: cleaningEvents)
        return remapDisplayedRange(afterCleaning)
    }

    func sourceCharacterIndex(forDisplayedIndex displayedIndex: Int) -> Int {
        let afterHonorific = sourceOffset(forDisplayedOffset: displayedIndex, affinity: .leading)
        let afterCleaning = TextDeltaEvent.reverseMapOffset(afterHonorific, with: cleaningEvents)
        return TextDeltaEvent.reverseMapOffset(afterCleaning, with: harakatEvents)
    }

    func remapDisplayedRange(_ range: NSRange) -> NSRange {
        guard range.location != NSNotFound, range.location >= 0, !replacementEvents.isEmpty else { return range }

        let start = displayedOffset(forSourceOffset: range.location, affinity: .leading)
        let end = displayedOffset(forSourceOffset: range.location + range.length, affinity: .trailing)
        return NSRange(location: start, length: max(0, end - start))
    }

    func remapSourceRange(_ range: NSRange) -> NSRange {
        guard range.location != NSNotFound, range.location >= 0 else { return range }
        let start = sourceCharacterIndex(forDisplayedIndex: range.location)
        let end = sourceCharacterIndex(forDisplayedIndex: range.location + range.length)
        return NSRange(location: start, length: max(0, end - start))
    }

    func displayedOffset(forSourceOffset oldOffset: Int, affinity: HonorificBoundaryAffinity) -> Int {
        var delta = 0

        for event in replacementEvents {
            let start = event.oldRange.location
            let end = event.oldRange.location + event.oldRange.length

            if oldOffset < start {
                break
            }

            if oldOffset == start {
                return start + delta
            }

            if oldOffset < end {
                return start + delta + (affinity == .trailing ? event.newLength : 0)
            }

            delta += event.newLength - event.oldRange.length
        }

        return oldOffset + delta
    }

    func sourceOffset(forDisplayedOffset displayedOffset: Int, affinity: HonorificBoundaryAffinity) -> Int {
        var delta = 0

        for event in replacementEvents {
            let oldStart = event.oldRange.location
            let oldEnd = event.oldRange.location + event.oldRange.length
            let newStart = oldStart + delta
            let newEnd = newStart + event.newLength

            if displayedOffset < newStart {
                break
            }

            if displayedOffset == newStart {
                return oldStart
            }

            if displayedOffset < newEnd {
                return affinity == .trailing ? oldEnd : oldStart
            }

            delta += event.newLength - event.oldRange.length
        }

        return displayedOffset - delta
    }
}

struct HonorificReplacementEvent {
    let oldRange: NSRange
    let newLength: Int
}

enum HonorificBoundaryAffinity {
    case leading
    case trailing
}

final class OriginalReaderBodyPipeline {
    func processed(text: String, showHarakat: Bool, isMultiLanguage: Bool) -> ProcessedArabicContent {
        buildProcessedArabicContent(text: text, showHarakat: showHarakat,
                                    isMultiLanguage: isMultiLanguage, isImported: false)
    }
        private func buildProcessedArabicContent(
        text: String,
        showHarakat: Bool,
        isMultiLanguage: Bool,
        isImported: Bool
    ) -> ProcessedArabicContent {
        let textWithArabicDigits = text.convertToArabicDigits(isMultilingual: isMultiLanguage)
        let (harakatText, harakatEvents) = showHarakat
            ? (textWithArabicDigits, [TextDeltaEvent]())
            : textWithArabicDigits.removingHarakatWithEvents()

        // Strip <span data-type="title"> tags for imported books and collect header ranges
        let (cleanedText, importedHeaderRanges) = isImported
            ? harakatText.stripSpanTagsWithRanges()
            : (harakatText, [NSRange]())

        let cleanedResultAndMappedRanges = cleanedText.cleanedTextWithRanges(mapping: importedHeaderRanges)
        let cleanedResult = cleanedResultAndMappedRanges.result
        let footnoteRanges = cleanedResultAndMappedRanges.footnoteRanges
        let mappedImportedHeaderRanges = cleanedResultAndMappedRanges.mappedRanges ?? []
        let cleaningEvents = cleanedResultAndMappedRanges.cleaningEvents
        let replacementResult = cleanedResult.text.replacingHonorificPhrasesIfSupported()

        let remappedColoredRanges = cleanedResult.coloredRanges.map {
            replacementResult.remapDisplayedRange($0)
        }
        let remappedFootnoteRanges = footnoteRanges.map {
            replacementResult.remapDisplayedRange($0)
        }
        let remappedImportedHeaderRanges = mappedImportedHeaderRanges.map {
            replacementResult.remapDisplayedRange($0)
        }

        return ProcessedArabicContent(
            sourceText: text,
            displayText: replacementResult.text,
            coloredRanges: remappedColoredRanges + replacementResult.replacementDisplayRanges,
            footnoteRanges: remappedFootnoteRanges,
            replacementEvents: replacementResult.events,
            importedHeaderRanges: remappedImportedHeaderRanges,
            ligatureRanges: replacementResult.replacementDisplayRanges,
            harakatEvents: harakatEvents,
            cleaningEvents: cleaningEvents
        )
    }

}

struct HonorificReplacementResult {
    let sourceText: String
    let text: String
    let events: [HonorificReplacementEvent]

    func remapDisplayedRange(_ range: NSRange) -> NSRange {
        guard !events.isEmpty else { return range }

        let renderResult = ArabicRenderResult(
            sourceText: sourceText,
            attributedString: NSAttributedString(string: text),
            replacementEvents: events,
            footnoteRanges: []
        )
        return renderResult.remapDisplayedRange(range)
    }

    var replacementDisplayRanges: [NSRange] {
        guard !events.isEmpty else { return [] }

        let renderResult = ArabicRenderResult(
            sourceText: sourceText,
            attributedString: NSAttributedString(string: text),
            replacementEvents: events,
            footnoteRanges: []
        )

        return events.map { event in
            renderResult.remapDisplayedRange(event.oldRange)
        }
    }
}

extension String {
    private static let honorificReplacements: [(phrase: String, glyph: String)] = [
        (.sholawat, "\u{FDFA}"),
        ("رحمهم الله", "\u{FD4F}"),
        ("رحمه الله", "\u{FD40}"),
        ("رضي الله عنهما", "\u{FD44}"),
        ("رضي الله عنهم", "\u{FD43}"),
        ("رضي الله عنها", "\u{FD42}"),
        ("رضي الله عنه", "\u{FD41}"),
        ("سبحانه وتعالى", "\u{FDFE}"),
        ("تبارك وتعالى", "\u{FD4E}"),
        ("عليهم السلام", "\u{FD48}"),
        ("عليها السلام", "\u{FD4D}"),
        ("عليه السلام", "\u{FD47}"),
        ("عز وجل", "\u{FDFF}"),
    ]

    func replacingHonorificPhrasesIfSupported() -> HonorificReplacementResult {
        let source = self as NSString
        let normalized = normalizedArabicHonorificSearchText()
        let matches = findHonorificMatches(in: normalized)

        guard !matches.isEmpty else {
            return HonorificReplacementResult(sourceText: self, text: self, events: [])
        }

        let (finalText, events) = buildHonorificReplacedText(source: source, matches: matches)
        return HonorificReplacementResult(sourceText: self, text: finalText, events: events)
    }

    private func findHonorificMatches(in normalized: NormalizedArabicSearchText) -> [(range: NSRange, glyph: String)] {
        let normalizedSource = normalized.text as NSString
        var matches: [(range: NSRange, glyph: String)] = []
        var searchLocation = 0

        while searchLocation < normalizedSource.length {
            var nextMatch: (range: NSRange, glyph: String)?

            for replacement in String.honorificReplacements {
                let foundRange = normalizedSource.range(
                    of: replacement.phrase,
                    options: [],
                    range: NSRange(location: searchLocation, length: normalizedSource.length - searchLocation)
                )

                guard foundRange.location != NSNotFound else { continue }

                if let current = nextMatch {
                    if foundRange.location < current.range.location {
                        nextMatch = (foundRange, replacement.glyph)
                    }
                } else {
                    nextMatch = (foundRange, replacement.glyph)
                }
            }

            guard let match = nextMatch else { break }
            let originalRange = normalized.originalRange(forNormalizedRange: match.range)
            matches.append((range: originalRange, glyph: match.glyph))
            searchLocation = match.range.location + match.range.length
        }

        return matches
    }

    private func buildHonorificReplacedText(
        source: NSString,
        matches: [(range: NSRange, glyph: String)]
    ) -> (text: String, events: [HonorificReplacementEvent]) {
        var finalText = ""
        finalText.reserveCapacity(source.length)
        var events: [HonorificReplacementEvent] = []
        var currentLocation = 0

        for match in matches {
            let prefixRange = NSRange(location: currentLocation, length: match.range.location - currentLocation)
            if prefixRange.length > 0 {
                finalText += source.substring(with: prefixRange)
            }

            finalText += match.glyph
            events.append(
                HonorificReplacementEvent(
                    oldRange: match.range,
                    newLength: (match.glyph as NSString).length
                )
            )
            currentLocation = match.range.location + match.range.length
        }

        if currentLocation < source.length {
            finalText += source.substring(from: currentLocation)
        }

        return (finalText, events)
    }

    func normalizedArabicHonorificSearchText() -> NormalizedArabicSearchText {
        var text = ""
        text.reserveCapacity(utf16.count)

        var normalizedToOriginalOffsets: [Int] = []
        normalizedToOriginalOffsets.reserveCapacity(utf16.count + 1)

        var originalOffset = 0
        for scalar in unicodeScalars {
            let scalarString = String(scalar)
            let scalarLength = scalarString.utf16.count

            defer { originalOffset += scalarLength }

            if scalar.isArabicHarakat {
                continue
            }

            normalizedToOriginalOffsets.append(originalOffset)
            text.append(contentsOf: scalarString)
        }

        normalizedToOriginalOffsets.append(utf16.count)

        return NormalizedArabicSearchText(
            text: text,
            normalizedToOriginalOffsets: normalizedToOriginalOffsets
        )
    }
}

struct NormalizedArabicSearchText {
    let text: String
    let normalizedToOriginalOffsets: [Int]

    func originalRange(forNormalizedRange range: NSRange) -> NSRange {
        let start = normalizedToOriginalOffsets[range.location]
        let end = normalizedToOriginalOffsets[range.location + range.length]
        return NSRange(location: start, length: max(0, end - start))
    }
}
