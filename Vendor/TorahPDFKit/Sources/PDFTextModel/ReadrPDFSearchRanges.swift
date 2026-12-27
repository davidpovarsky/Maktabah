import Foundation

private enum SearchTextNormalizer {
    static func normalize(_ text: String) -> String {
        guard !text.isEmpty else { return "" }

        // Step 1: NFKC normalization — decomposes compatibility chars (ﬁ→fi, ０→0, Ａ→A)
        let nfkc = text.precomposedStringWithCompatibilityMapping.replacingOccurrences(of: "־", with: " ")

        // Step 2+3: Case folding + diacritic folding in one pass
        // .caseInsensitive = lowercase, .diacriticInsensitive = strip combining marks
        let folded = nfkc.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: nil  // nil = locale-independent
        )

        // Foundation deliberately retains Hebrew vowel/cantillation marks even
        // with .diacriticInsensitive. Remove those marks only from search keys;
        // original text and UTF-16 token spans remain unchanged.
        return String(String.UnicodeScalarView(folded.unicodeScalars.filter {
            !(0x0590...0x05FF).contains($0.value)
                || $0.properties.generalCategory != .nonspacingMark
        }))
    }

}

/// Pure page-text matching. The normalization map never changes the original
/// source string or its persisted locators. A match is always an original range.
package enum ReadrPDFSearchRanges {
    /// Split before tokenization and matching. Filtering afterward can hide a
    /// valid match overlapping a rejected one at the start of the next column.
    static func sections(in text: String, sectionBreaks: [Int]) -> [(start: Int, text: String)] {
        guard !sectionBreaks.isEmpty else { return [(0, text)] }
        let source = text as NSString
        var start = 0
        var parts: [(Int, String)] = []
        for boundary in sectionBreaks where boundary > start && boundary < source.length {
            parts.append((start, source.substring(with: NSRange(location: start, length: boundary - start))))
            start = boundary
        }
        parts.append((start, source.substring(from: start)))
        return parts
    }

    static func isWithinSection(_ text: String, start: Int, end: Int, sectionBreaks: [Int] = []) -> Bool {
        let source = text as NSString
        guard start >= 0, start < end, end <= source.length,
              !sectionBreaks.contains(where: { start < $0 && $0 < end }) else { return false }
        return source.range(of: "\u{2029}", options: .literal,
            range: NSRange(location: start, length: end - start)).location == NSNotFound
    }

    package static func ranges(of query: String, in text: String, normalized: Bool,
                       recoverHebrewSpacing: Bool = false, sectionBreaks: [Int] = []) -> [NSRange] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, !text.isEmpty, !needle.contains("\u{2029}") else { return [] }
        if !sectionBreaks.isEmpty {
            return sections(in: text, sectionBreaks: sectionBreaks).flatMap { part in
                ranges(of: needle, in: part.text, normalized: normalized, recoverHebrewSpacing: recoverHebrewSpacing)
                    .map { NSRange(location: part.start + $0.location, length: $0.length) }
            }
        }
        if !normalized {
            return occurrences(of: needle, in: text as NSString, options: [.caseInsensitive])
        }
        let key = SearchTextNormalizer.normalize(needle).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return [] }

        // Foundation's compatibility folding may expand a grapheme (ﬁ → fi)
        // or remove Hebrew marks. Map every resulting UTF-16 unit back to the
        // complete source grapheme; never synthesize offsets in normalized text.
        var folded = ""
        var origins: [NSRange] = []
        var offset = 0
        let characters = Array(text)
        // PDFKit may insert a space between adjacent pointed glyphs (e.g.
        // "הַ יּוֹצֵא"). The exact/normalized modes never join word boundaries.
        // This explicitly opt-in recovery treats a single ASCII space between
        // two marked Hebrew graphemes as a possible layout artifact, and only
        // for one Hebrew word. A recovered range is labelled as approximate.
        let allowRecovery = recoverHebrewSpacing && key.unicodeScalars.count >= 2
            && key.unicodeScalars.count <= 64
            && key.unicodeScalars.allSatisfy { (0x05D0...0x05EA).contains($0.value) }
        for (index, character) in characters.enumerated() {
            if index.isMultiple(of: 512), Task.isCancelled { return [] }
            let source = String(character)
            let rawRange = NSRange(location: offset, length: source.utf16.count)
            offset += rawRange.length
            if allowRecovery, character == " ", index > 0, index + 1 < characters.count,
               isPointedHebrew(characters[index - 1]), isPointedHebrew(characters[index + 1]) {
                continue
            }
            let part = SearchTextNormalizer.normalize(source)
            folded.append(part)
            origins.append(contentsOf: repeatElement(rawRange, count: part.utf16.count))
        }
        var seen = Set<NSRange>()
        return occurrences(of: key, in: folded as NSString, options: [.literal]).compactMap { hit in
            guard hit.length > 0, hit.location >= 0, NSMaxRange(hit) <= origins.count else { return nil }
            let first = origins[hit.location]
            let last = origins[NSMaxRange(hit) - 1]
            let raw = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
            return seen.insert(raw).inserted ? raw : nil
        }
    }

    /// Both adjacent graphemes must contain a Hebrew base and a mark.
    /// Compatibility decomposition includes presentation-form glyphs.
    private static func isPointedHebrew(_ character: Character) -> Bool {
        let scalars = String(character).decomposedStringWithCompatibilityMapping.unicodeScalars
        return scalars.contains { (0x05D0...0x05EA).contains($0.value) }
            && scalars.contains {
                (0x0590...0x05FF).contains($0.value)
                    && $0.properties.generalCategory == .nonspacingMark
            }
    }

    private static func occurrences(of needle: String, in source: NSString,
                                    options: NSString.CompareOptions) -> [NSRange] {
        guard !needle.isEmpty else { return [] }
        var results: [NSRange] = []
        var offset = 0
        while offset < source.length {
            let hit = source.range(of: needle, options: options,
                                   range: NSRange(location: offset, length: source.length - offset))
            guard hit.location != NSNotFound, hit.length > 0 else { break }
            results.append(hit)
            offset = NSMaxRange(hit)
        }
        return results
    }

    static func contextWindow(in source: NSString, match: NSRange, before: Int, after: Int,
                              sectionBreaks: [Int] = []) -> NSRange {
        var start = max(0, match.location - before)
        var end = NSMaxRange(match) + min(after, source.length - NSMaxRange(match))
        for boundary in sectionBreaks {
            if boundary <= match.location { start = max(start, boundary) }
            if boundary >= NSMaxRange(match) { end = min(end, boundary) }
        }
        let left = source.range(of: "\u{2029}", options: .backwards,
            range: NSRange(location: start, length: match.location - start))
        let right = source.range(of: "\u{2029}", options: [],
            range: NSRange(location: NSMaxRange(match), length: end - NSMaxRange(match)))
        if left.location != NSNotFound { start = NSMaxRange(left) }
        if right.location != NSNotFound { end = right.location }
        return NSRange(location: start, length: end - start)
    }

    /// Compact, grapheme-safe context with Readr's existing 24/32-character budget.
    /// Omit incomplete context-edge tokens, but never trim the original match.
    /// A match inside an unbroken long token keeps the bounded fragment.
    static func snippet(in text: String, range: NSRange, sectionBreaks: [Int] = []) -> String {
        guard let slice = snippetSlice(in: text, range: range, sectionBreaks: sectionBreaks) else { return "" }
        return slice.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func snippetSlice(in text: String, range: NSRange, sectionBreaks: [Int]) -> Substring? {
        let source = text as NSString
        guard range.location >= 0, range.location < source.length,
              range.length > 0, range.length <= source.length - range.location,
              isWithinSection(text, start: range.location, end: NSMaxRange(range),
                              sectionBreaks: sectionBreaks) else { return nil }
        let bounded = contextWindow(in: source, match: range, before: 24, after: 32, sectionBreaks: sectionBreaks)
        let window = source.rangeOfComposedCharacterSequences(for: bounded)
        guard let context = Range(window, in: text),
              let match = Range(source.rangeOfComposedCharacterSequences(for: range), in: text) else { return nil }
        var lower = context.lowerBound
        var upper = context.upperBound
        if lower > text.startIndex, !sectionBreaks.contains(window.location),
           !text[text.index(before: lower)].isWhitespace, !text[lower].isWhitespace,
           let boundary = text[lower..<match.lowerBound].firstIndex(where: \.isWhitespace) {
            lower = text.index(after: boundary)
        }
        if upper < text.endIndex, !sectionBreaks.contains(NSMaxRange(window)),
           !text[text.index(before: upper)].isWhitespace, !text[upper].isWhitespace,
           let boundary = text[match.upperBound..<upper].lastIndex(where: \.isWhitespace) {
            upper = boundary
        }
        return text[lower..<upper]
    }
}
