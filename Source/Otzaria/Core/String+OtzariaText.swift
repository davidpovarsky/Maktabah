import Foundation

private enum OtzariaPlainTextPatterns {
    static let lineBreaks = try! NSRegularExpression(
        pattern: #"<br[\t\n\f\r ]*/?>|</(?:p|h[1-4])[\t\n\f\r ]*>"#,
        options: .caseInsensitive
    )
    static let tags = try! NSRegularExpression(pattern: #"<[^>]+>"#)
    static let repeatedNewlines = try! NSRegularExpression(pattern: #"\n{3,}"#)
}

extension String {
    var otsariaPlainText: String {
        var text = self
        // Preserve the existing transformation order. Most TOC/source rows are
        // already plain text, so do not run every replacement/regex on them.
        if text.utf8.contains(0x3C) { // <
            text = text.replacingOtzariaMatches(of: OtzariaPlainTextPatterns.lineBreaks, with: "\n")
            text = text.replacingOtzariaMatches(of: OtzariaPlainTextPatterns.tags, with: "")
        }

        if text.utf8.contains(0x26) { // &
            let entities: [(String, String)] = [
                ("&nbsp;", " "),
                ("&quot;", "\""),
                ("&apos;", "'"),
                ("&#39;", "'"),
                ("&lt;", "<"),
                ("&gt;", ">"),
                ("&amp;", "&")
            ]
            for (source, replacement) in entities {
                text = text.replacingOccurrences(of: source, with: replacement)
            }
        }

        if text.utf8.contains(0xE2) {
            // Strip explicit Unicode bidi override/embedding controls (LRO/RLO/LRE/RLE/PDF/LRI/RLI/FSI/PDI)
            // that reverse Hebrew characters in SwiftUI Text cards (e.g. Even HaEzel quotes).
            let stripped = text.unicodeScalars.filter { scalar in
                let v = scalar.value
                return !(v >= 0x202A && v <= 0x202E) && !(v >= 0x2066 && v <= 0x2069)
            }
            if stripped.count != text.unicodeScalars.count {
                text = String(String.UnicodeScalarView(stripped))
            }
        }

        if text.utf8.contains(0x0A) { // newline
            text = text.replacingOtzariaMatches(of: OtzariaPlainTextPatterns.repeatedNewlines, with: "\n\n")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func replacingOtzariaMatches(of pattern: NSRegularExpression, with replacement: String) -> String {
        pattern.stringByReplacingMatches(
            in: self,
            range: NSRange(location: 0, length: utf16.count),
            withTemplate: replacement
        )
    }

    var otsariaLooksLikeHTMLHeading: Bool {
        let lowered = trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lowered.hasPrefix("<h1") || lowered.hasPrefix("<h2")
                || lowered.hasPrefix("<h3") || lowered.hasPrefix("<h4"),
              let delimiter = lowered.utf8.dropFirst(3).first else { return false }
        switch delimiter {
        case 0x09, 0x0A, 0x0C, 0x0D, 0x20, 0x2F, 0x3E:
            return true
        default:
            return false
        }
    }

    var containsHebrewCharacters: Bool {
        unicodeScalars.contains { ($0.value >= 0x0590 && $0.value <= 0x05FF) || ($0.value >= 0xFB1D && $0.value <= 0xFB4F) }
    }

    func removingHebrewNikudAndTaamim() -> String {
        String(unicodeScalars.filter { !$0.isHebrewNikudOrTaamim })
    }

    /// `matchedTerms` are words the engine itself found, written without final
    /// letters ("לרעכ") and beside shorter forms of them ("לרע"). They mark whole
    /// words, as in the engine's own excerpt; inside words only if none stands alone.
    func findHebrewMatchingRanges(keywords: [String], matchedTerms: [String] = []) -> [NSRange] {
        let inside = hebrewRanges(of: keywords, wholeWords: false)
        var matched = hebrewRanges(of: matchedTerms, wholeWords: true)
        if matched.isEmpty { matched = hebrewRanges(of: matchedTerms, wholeWords: false) }
        let all = Array(Set(inside + matched)).sorted {
            $0.location != $1.location ? $0.location < $1.location : $0.length > $1.length
        }
        // "לרע" inside a marked "לרעך" is the same find.
        var end = 0
        return all.filter { range in
            guard NSMaxRange(range) > end else { return false }
            end = NSMaxRange(range)
            return true
        }
    }

    private func hebrewRanges(of keywords: [String], wholeWords: Bool) -> [NSRange] {
        guard !keywords.isEmpty, !self.isEmpty else { return [] }

        var normalizedScalars: [UnicodeScalar] = []
        var indexMap: [Int] = []
        var utf16Offset = 0

        for scalar in self.unicodeScalars {
            let len = scalar.utf16.count
            if scalar.isHebrewNikudOrTaamim {
                utf16Offset += len
                continue
            }
            // Foundation match ranges use UTF16 offsets. A displayed Character
            // can contain several scalars (combining marks, flags or ZWJ emoji),
            // and a scalar can occupy two UTF16 units. Preserve every source unit.
            for unitOffset in 0..<len { indexMap.append(utf16Offset + unitOffset) }
            normalizedScalars.append(scalar.hebrewBaseLetter)
            utf16Offset += len
        }

        let normText = String(String.UnicodeScalarView(normalizedScalars)) as NSString
        var ranges: [NSRange] = []
        var seenRanges: Set<NSRange> = []

        for keyword in keywords {
            var normKeyScalars: [UnicodeScalar] = []
            for scalar in keyword.unicodeScalars {
                if !scalar.isHebrewNikudOrTaamim {
                    normKeyScalars.append(scalar.hebrewBaseLetter)
                }
            }
            let normKey = String(String.UnicodeScalarView(normKeyScalars))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normKey.isEmpty else { continue }

            var searchOffset = 0
            while searchOffset < normText.length {
                let remaining = NSRange(location: searchOffset, length: normText.length - searchOffset)
                let normalizedRange = normText.range(of: normKey, options: .caseInsensitive, range: remaining)
                guard normalizedRange.location != NSNotFound else { break }
                let endOffset = NSMaxRange(normalizedRange)

                if normalizedRange.location < indexMap.count, endOffset <= indexMap.count,
                   !wholeWords || normText.isWholeWord(normalizedRange) {
                    let startUtf16 = indexMap[normalizedRange.location]
                    let endUtf16 = endOffset < indexMap.count ? indexMap[endOffset] : self.utf16.count
                    let range = NSRange(location: startUtf16, length: max(0, endUtf16 - startUtf16))
                    if seenRanges.insert(range).inserted {
                        ranges.append(range)
                    }
                }

                searchOffset = endOffset
            }
        }

        return ranges.sorted { $0.location < $1.location }
    }
}

private extension NSString {
    func isWholeWord(_ range: NSRange) -> Bool {
        func isLetter(at index: Int) -> Bool {
            guard index >= 0, index < length, let scalar = UnicodeScalar(character(at: index)) else { return false }
            return CharacterSet.alphanumerics.contains(scalar)
        }
        return !isLetter(at: range.location - 1) && !isLetter(at: NSMaxRange(range))
    }
}

extension UnicodeScalar {
    /// ך ם ן ף ץ as כ מ נ פ צ, each still one letter.
    var hebrewBaseLetter: UnicodeScalar {
        switch self {
        case "ך": "כ"
        case "ם": "מ"
        case "ן": "נ"
        case "ף": "פ"
        case "ץ": "צ"
        default: self
        }
    }

    var isHebrewNikudOrTaamim: Bool {
        return ((value >= 0x0591 && value <= 0x05AF) || (value >= 0x05B0 && value <= 0x05C7))
            && value != 0x05BE && value != 0x05C0 && value != 0x05C3 && value != 0x05C6
    }
}

/// Which colour a found word is marked with: one for each searched word, the same wherever that word is found.
/// The original Maktabah gives every find the next colour, so one word came out in five.
enum SearchMarkColorOrder {
    /// For each found word, the place of its word in `searched`, which is in the order it was typed.
    /// A find may be another form ("תפיליו" for "תפילין"), so the most similar searched word wins.
    static func indexes(of found: [String], searched: [String]) -> [Int] {
        let words = searched.map(letters)
        var known: [String: Int] = [:]
        return found.map { text in
            let key = letters(text)
            if let index = known[key] { return index }
            var best = (index: 0, score: 0.0)
            if words.count > 1 {
                for (index, word) in words.enumerated() {
                    let score = similarity(key, word)
                    if score > best.score { best = (index, score) }
                }
            }
            known[key] = best.index
            return best.index
        }
    }

    /// Without vowel points, and with a final letter as its plain form, as the search engines write words.
    private static func letters(_ text: String) -> String {
        String(String.UnicodeScalarView(text.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars
            .filter { $0.properties.generalCategory != .nonspacingMark }
            .map(\.hebrewBaseLetter)))
    }

    /// 1 for the same word, 0 for nothing in common: the letters both have in the same order.
    private static func similarity(_ first: String, _ second: String) -> Double {
        let a = Array(first), b = Array(second)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = [Int](repeating: 0, count: b.count + 1)
        for x in a {
            var diagonal = 0
            for (index, y) in b.enumerated() {
                let above = row[index + 1]
                row[index + 1] = x == y ? diagonal + 1 : max(above, row[index])
                diagonal = above
            }
        }
        return Double(2 * row[b.count]) / Double(a.count + b.count)
    }
}
