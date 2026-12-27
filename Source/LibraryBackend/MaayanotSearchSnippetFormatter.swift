import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// How the words a search found are marked inside a result, in every engine.
public enum SearchMatchStyle {
    /// Set on found words by the formatter below.
    static let marker = NSAttributedString.Key("MaktabahSearchHighlight")

    #if canImport(UIKit)
    /// The mark of the original archives' snippets. A system colour, because
    /// saved results archive it.
    static var attributes: [NSAttributedString.Key: Any] {
        [.backgroundColor: UIColor.systemYellow.withAlphaComponent(0.4)]
    }

    /// The app's own search mark, softer on the light card.
    static let background = UIColor { traits in
        let color = UIColor(named: "HighlightText") ?? .systemYellow
        return color.resolvedColor(with: traits)
            .withAlphaComponent(traits.userInterfaceStyle == .dark ? 1 : 0.45)
    }
    #endif
}

/// The text of a search result's found line, as plain characters, so that it can be tested by itself.
enum SearchFoundLineText {
    /// `pieces` of one line with every run of spaces and line breaks made one space, also where two pieces
    /// meet, and none at either end. A verse printed in short lines otherwise breaks the card's three lines.
    static func singleSpaced(_ pieces: [String]) -> [String] {
        var endsInSpace = true
        var result = pieces.map { piece in
            var text = ""
            for character in piece where !(character.isWhitespace && endsInSpace) {
                endsInSpace = character.isWhitespace
                text.append(endsInSpace ? " " : character)
            }
            return text
        }
        if endsInSpace, let last = result.lastIndex(where: { !$0.isEmpty }) { result[last].removeLast() }
        return result
    }

    /// The part a folded card shows: from shortly before the first found word (`mark`), about `count`
    /// characters, cut between words and never inside a short parenthesis such as "(דברים ל, יב)".
    static func shown(of line: [Character], mark: Range<Int>?, charactersBefore: Int, count: Int) -> Range<Int> {
        let references = references(in: line)
        var from = 0
        if let mark {
            if mark.lowerBound > charactersBefore {
                let cut = mark.lowerBound - charactersBefore
                from = line[cut..<mark.lowerBound].firstIndex(where: \.isWhitespace).map { $0 + 1 } ?? cut
            }
            // A fragment the search engine cut inside a reference starts with the reference's end.
            if let split = references.first(where: { $0.lowerBound < from && from < $0.upperBound }) {
                if split.upperBound <= mark.lowerBound {
                    from = line[split.upperBound..<mark.lowerBound].firstIndex(where: \.isWhitespace).map { $0 + 1 }
                        ?? split.upperBound
                } else {
                    from = max(0, split.lowerBound)
                }
            }
        }
        guard line.count - from > count else { return from..<line.count }
        let limit = from + count
        // Never before the end of the first found words.
        let floor = max(mark?.upperBound ?? from, from)
        var to = line[floor..<max(floor, limit)].lastIndex(where: \.isWhitespace)
            ?? (limit > floor ? limit : line[floor...].firstIndex(where: \.isWhitespace) ?? line.count)
        if let split = references.first(where: { $0.lowerBound < to && to < $0.upperBound }) {
            to = split.lowerBound > floor ? split.lowerBound
                : line[split.upperBound...].firstIndex(where: \.isWhitespace) ?? line.count
            while to > floor, line[to - 1].isWhitespace { to -= 1 }
        }
        return from..<to
    }

    /// Where the words of a folded card stand in the book's own line, which also has the references that the
    /// search index leaves out. nil when the wording differs, as between two editions.
    static func place(of folded: [Character], in line: [Character], marks: [Range<Int>]) -> Range<Int>? {
        let wanted = words(of: folded).map(\.key), words = words(of: line)
        guard !wanted.isEmpty, words.count >= wanted.count else { return nil }
        let places = (0...(words.count - wanted.count)).lazy
            .filter { start in wanted.indices.allSatisfy { words[start + $0].key == wanted[$0] } }
            .map { words[$0].range.lowerBound..<words[$0 + wanted.count - 1].range.upperBound }
        // Short words may come twice in a line; the card shows the ones around the found word.
        guard var place = places.first(where: { place in marks.contains { $0.overlaps(place) } }) ?? places.first
        else { return nil }
        // Punctuation alone is not a piece of its own.
        func hasWord(_ range: Range<Int>) -> Bool { line[range].contains { $0.isLetter || $0.isNumber } }
        if !hasWord(0..<place.lowerBound) { place = 0..<place.upperBound }
        if !hasWord(place.upperBound..<line.count) { place = place.lowerBound..<line.count }
        return place
    }

    /// Short parentheses. One whose beginning is missing from the text starts before 0.
    private static func references(in line: [Character]) -> [Range<Int>] {
        let longest = 60
        var found: [Range<Int>] = []
        var open: Int?
        for (index, character) in line.enumerated() {
            if character == "(" || character == "[" {
                open = index
            } else if character == ")" || character == "]" {
                if let start = open {
                    if index - start <= longest { found.append(start..<index + 1) }
                } else if found.isEmpty, index <= longest {
                    found.append(-1..<index + 1)
                }
                open = nil
            }
        }
        return found
    }

    /// The words outside short parentheses, compared without vowel points and punctuation.
    private static func words(of line: [Character]) -> [(key: String, range: Range<Int>)] {
        let references = references(in: line)
        var result: [(key: String, range: Range<Int>)] = []
        var start = 0
        while start < line.count {
            guard !line[start].isWhitespace else { start += 1; continue }
            let end = line[start...].firstIndex(where: \.isWhitespace) ?? line.count
            let range = start..<end
            let key = String(String.UnicodeScalarView(line[range].flatMap(\.unicodeScalars).filter {
                $0.properties.generalCategory != .nonspacingMark
                    && ($0.properties.isAlphabetic || $0.properties.numericType != nil)
            })).lowercased()
            if !key.isEmpty, !references.contains(where: { $0.overlaps(range) }) { result.append((key, range)) }
            start = end
        }
        return result
    }
}

/// Which of the found words a result leads to. The folded card, the open card and the reader all ask here: each used to
/// take the first mark of its own text, and in a long paragraph that was another passage than the one the card showed.
enum SearchFoundSpot {
    /// Words further apart than about the three lines of a card are not one find.
    private static let closeness = 240

    /// The marks that hold the most of the `searched` words closest together; the first such place.
    static func best(of marks: [Range<Int>], in line: [Character], searched: [String]) -> Range<Int>? {
        // Neighbouring words can be one mark.
        let words = marks.flatMap { mark in
            line[mark].split(whereSeparator: \.isWhitespace).map { $0.startIndex..<$0.endIndex }
        }.sorted { $0.lowerBound < $1.lowerBound }
        let kinds = SearchMarkColorOrder.indexes(of: words.map { String(line[$0]) }, searched: searched)
        var best: (count: Int, range: Range<Int>)?
        for start in words.indices {
            var seen: Set<Int> = []
            for end in start..<words.count {
                let range = words[start].lowerBound..<max(words[start].upperBound, words[end].upperBound)
                guard end == start || range.count <= closeness else { break }
                guard seen.insert(kinds[end]).inserted else { continue }
                if best.map({ seen.count > $0.count || (seen.count == $0.count && range.count < $0.range.count) }) ?? true {
                    best = (seen.count, range)
                }
            }
        }
        // One word alone: its first find, not its shortest form.
        return best.flatMap { $0.count == 1 ? words.first : $0.range }
    }

    /// The words around the best find of a result, by which it is recognized in the book's own text.
    static func passage(of line: [Character], marks: [Range<Int>], searched: [String]) -> String {
        guard let found = best(of: marks, in: line, searched: searched) else { return "" }
        return String(line[SearchFoundLineText.shown(of: line, mark: found, charactersBefore: 40, count: found.count + 80)])
    }

    /// Where the found words of a result stand in the book's text: inside its `passage`, or, when the wording differs, the
    /// best find of the whole text.
    static func find(in text: String, marks: [NSRange], passage: String?, searched: [String]) -> NSRange? {
        let line = Array(text)
        var offsets = [0]
        for character in line { offsets.append(offsets[offsets.count - 1] + character.utf16.count) }
        // Marks cover whole letters with their vowel points; a bound inside a character moves out to it.
        func index(_ offset: Int) -> Int {
            var low = 0, high = offsets.count - 1
            while low < high { let middle = (low + high) / 2; if offsets[middle] < offset { low = middle + 1 } else { high = middle } }
            return low
        }
        let marks = marks.compactMap { mark -> Range<Int>? in
            guard mark.length > 0, mark.location >= 0, NSMaxRange(mark) <= offsets[offsets.count - 1] else { return nil }
            let end = index(NSMaxRange(mark)), start = index(mark.location)
            return min(offsets[start] > mark.location ? start - 1 : start, end - 1)..<end
        }
        var candidates = marks
        if let passage, let place = SearchFoundLineText.place(of: Array(passage), in: line, marks: marks) {
            let inside = marks.filter { $0.overlaps(place) }
            if !inside.isEmpty { candidates = inside }
        }
        guard let found = best(of: candidates, in: line, searched: searched) else { return nil }
        return NSRange(location: offsets[found.lowerBound], length: offsets[found.upperBound] - offsets[found.lowerBound])
    }
}

public enum MaayanotSearchSnippetFormatter {
    public static func formatSnippet(_ html: String) -> (attributedString: NSAttributedString, highlightTerms: [String]) {
        var highlightTerms: [String] = []
        let mutable = NSMutableAttributedString(string: "")
        
        let pattern = "<(/?[a-zA-Z0-9]+)(?:\\s+[^>]*)?/?>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return (NSAttributedString(string: html), [])
        }
        
        let nsString = html as NSString
        var currentIndex = 0
        var isBold = false
        var isItalic = false
        
        let matches = regex.matches(in: html, options: [], range: NSRange(location: 0, length: nsString.length))
        
        for match in matches {
            let tagRange = match.range
            if tagRange.location > currentIndex {
                let textChunk = nsString.substring(with: NSRange(location: currentIndex, length: tagRange.location - currentIndex))
                let decoded = decodeEntities(textChunk)
                if !decoded.isEmpty {
                    let attrs = attributes(isBold: isBold, isItalic: isItalic)
                    mutable.append(NSAttributedString(string: decoded, attributes: attrs))
                    if isBold || isItalic {
                        highlightTerms.append(contentsOf: extractWords(from: decoded))
                    }
                }
            }
            
            let tagMatch = nsString.substring(with: tagRange)
            let isClosing = tagMatch.hasPrefix("</")
            let rawTagName = nsString.substring(with: match.range(at: 1)).lowercased()
            let tagName = rawTagName.hasPrefix("/") ? String(rawTagName.dropFirst()) : rawTagName
            
            switch tagName {
            case "b", "strong":
                isBold = !isClosing
            case "em", "i":
                isItalic = !isClosing
            case "br", "p":
                if !isClosing || tagName == "p" {
                    mutable.append(NSAttributedString(string: "\n"))
                }
            default:
                break
            }
            
            currentIndex = tagRange.location + tagRange.length
        }
        
        if currentIndex < nsString.length {
            let textChunk = nsString.substring(with: NSRange(location: currentIndex, length: nsString.length - currentIndex))
            let decoded = decodeEntities(textChunk)
            if !decoded.isEmpty {
                let attrs = attributes(isBold: isBold, isItalic: isItalic)
                mutable.append(NSAttributedString(string: decoded, attributes: attrs))
                if isBold || isItalic {
                    highlightTerms.append(contentsOf: extractWords(from: decoded))
                }
            }
        }
        
        var seen = Set<String>()
        let uniqueTerms = highlightTerms.filter { seen.insert($0).inserted }
        
        return (mutable, uniqueTerms)
    }
    
    public static func attributes(isBold: Bool, isItalic: Bool) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [:]
        if isBold || isItalic {
            attrs[SearchMatchStyle.marker] = true
        }
        if isBold {
            attrs[NSAttributedString.Key("NSBold")] = true
        }
        if isItalic {
            attrs[NSAttributedString.Key("NSItalic")] = true
        }
        #if canImport(UIKit)
        if isBold || isItalic { attrs.merge(SearchMatchStyle.attributes) { _, new in new } }
        var traits: UIFontDescriptor.SymbolicTraits = []
        if isBold { traits.insert(.traitBold) }
        if isItalic { traits.insert(.traitItalic) }
        if !traits.isEmpty {
            let base = UIFont.systemFont(ofSize: 15)
            if let descriptor = base.fontDescriptor.withSymbolicTraits(traits) {
                attrs[.font] = UIFont(descriptor: descriptor, size: 15)
            } else if isBold {
                attrs[.font] = UIFont.boldSystemFont(ofSize: 15)
            }
        }
        #elseif canImport(AppKit)
        if isBold || isItalic { attrs[.foregroundColor] = NSColor.systemRed }
        if isBold {
            attrs[.font] = NSFont.boldSystemFont(ofSize: 15)
        }
        #endif
        return attrs
    }
    
    public static func decodeEntities(_ text: String) -> String {
        var res = text
        let entities: [(String, String)] = [
            ("&quot;", "\""),
            ("&apos;", "'"),
            ("&#39;", "'"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&nbsp;", " "),
            ("&amp;", "&")
        ]
        // Match the original input once so decoded ampersands stay literal.
        let pattern = "&(?:quot|apos|lt|gt|nbsp|amp|#([0-9]+)|#x([0-9a-fA-F]+));"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed()
            for match in matches {
                let entity = ns.substring(with: match.range)
                let replacement: String?
                if let named = entities.first(where: { $0.0 == entity })?.1 {
                    replacement = named
                } else {
                    let decimalRange = match.range(at: 1)
                    let isDecimal = decimalRange.location != NSNotFound
                    let codeRange = isDecimal ? decimalRange : match.range(at: 2)
                    let codeStr = ns.substring(with: codeRange)
                    if let code = UInt32(codeStr, radix: isDecimal ? 10 : 16), let scalar = UnicodeScalar(code) {
                        replacement = String(Character(scalar))
                    } else {
                        replacement = nil
                    }
                }
                if let replacement {
                    res = (res as NSString).replacingCharacters(in: match.range, with: replacement)
                }
            }
        }
        return res
    }
    
    public static func extractWords(from text: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        let characters = Array(text)
        func hebrewLetter(at index: Int) -> Bool {
            guard characters.indices.contains(index), let base = characters[index].unicodeScalars.first else { return false }
            return (0x05D0...0x05EA).contains(base.value)
        }

        // Splitting רש״י makes the reader mark unrelated occurrences of רש and י.
        let words = characters.indices.split { index in
            let character = characters[index]
            if "׳״'\"‘’“”".contains(character), hebrewLetter(at: index - 1), hebrewLetter(at: index + 1) {
                return false
            }
            return character.unicodeScalars.contains(where: separators.contains)
        }.map { String(characters[$0]) }
        return words
    }
}
