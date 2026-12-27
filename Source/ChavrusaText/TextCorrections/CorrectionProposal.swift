import Foundation

/// What a learner proposes: these words instead of those, and the words around them, by which the place is found.
struct CorrectionProposal: Hashable, Sendable {
    let old: String
    let new: String
    let before: String
    let after: String

    /// As the server will name it. A variant is what the learner says, not what the words show.
    var kind: CorrectionKind {
        let difference = CorrectionWords.of(new).count - CorrectionWords.of(old).count
        return difference > 0 ? .missingWord : difference < 0 ? .extraWord : .typo
    }

    var isOnlyPointing: Bool { CorrectionWords.onlyPointingDiffers(old, new) }
}

enum CorrectionKind: String, Codable, Sendable {
    case typo, variant
    case missingWord = "missing_word"
    case extraWord = "extra_word"
}

/// Words, as the corrections server counts and compares them (its `spec/APPLICATION.md`).
enum CorrectionWords {
    struct Word: Equatable {
        let range: NSRange
        /// Without vowels, and with an ordinary letter for a final one.
        let key: String
    }

    private static let pattern = try! NSRegularExpression(pattern: #"[\p{L}\p{N}][\p{L}\p{N}\p{M}]*"#)
    private static let finals: [Unicode.Scalar: Unicode.Scalar] = ["ך": "כ", "ם": "מ", "ן": "נ", "ף": "פ", "ץ": "צ"]

    static func of(_ text: String) -> [Word] {
        let whole = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)).map {
            Word(range: $0.range, key: key(whole.substring(with: $0.range)))
        }
    }

    static func key(_ word: String) -> String {
        let letters = withoutPointing(word.decomposedStringWithCanonicalMapping).precomposedStringWithCanonicalMapping
        return String(String.UnicodeScalarView(letters.unicodeScalars.map { finals[$0] ?? $0 }))
    }

    static func onlyPointingDiffers(_ one: String, _ other: String) -> Bool {
        one.precomposedStringWithCanonicalMapping != other.precomposedStringWithCanonicalMapping
            && withoutPointing(one) == withoutPointing(other)
    }

    private static func withoutPointing(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            !((0x0591...0x05C7).contains($0.value) && $0.properties.generalCategory == .nonspacingMark)
        }))
    }
}

/// Turns an edited line into proposals, by the steps of the corrections website (`docs/WEBSITE.md` and
/// `web/edits.js` in its repository). Two people who report one mistake, one here and one there, are counted
/// together only while the steps are the same.
enum CorrectionEdits {
    struct Change: Equatable {
        let range: NSRange
        let new: String
    }

    private static let contextWords = 5
    private static let pieces = try! NSRegularExpression(pattern: #"\S+"#)

    static func proposals(from original: String, to edited: String) -> [CorrectionProposal] {
        changes(from: original, to: edited).compactMap { proposal(in: original, $0) }
    }

    /// The separate changes, left to right, with ranges in `original`.
    static func changes(from original: String, to edited: String) -> [Change] {
        let a = split(original), b = split(edited)
        let whole = original as NSString
        var held: [(old: Range<Int>, new: Range<Int>)] = []
        for var run in runs(a.map(\.text), b.map(\.text)) {
            // An added word, or changed loose punctuation, needs a neighbouring word to hold on to.
            while !hasWord(a[run.old].map(\.text).joined(separator: " ")), run.old.lowerBound > 0 || run.old.upperBound < a.count {
                if run.old.lowerBound > 0 {
                    run.old = run.old.lowerBound - 1..<run.old.upperBound
                    run.new = run.new.lowerBound - 1..<run.new.upperBound
                } else {
                    run.old = run.old.lowerBound..<run.old.upperBound + 1
                    run.new = run.new.lowerBound..<run.new.upperBound + 1
                }
            }
            // Two changes that hold on to the same word are one change.
            if let last = held.last, run.old.lowerBound < last.old.upperBound {
                let end = max(run.old.upperBound, last.old.upperBound)
                held[held.count - 1] = (last.old.lowerBound..<end,
                                        last.new.lowerBound..<run.new.upperBound + end - run.old.upperBound)
            } else {
                held.append(run)
            }
        }
        var found: [Change] = []
        for run in held {
            guard let first = a[run.old].first, let last = a[run.old].last else { continue }
            var range = NSRange(location: first.range.location, length: NSMaxRange(last.range) - first.range.location)
            var new = b[run.new].map(\.text).joined(separator: " ")
            let old = whole.substring(with: range)
            let oldWords = CorrectionWords.of(old), newWords = CorrectionWords.of(new)
            if let oldFirst = oldWords.first, let oldLast = oldWords.last, let newFirst = newWords.first, let newLast = newWords.last {
                // Punctuation shared by both sides is not part of the mistake.
                let lead = (old as NSString).substring(to: oldFirst.range.location)
                let trail = (old as NSString).substring(from: NSMaxRange(oldLast.range))
                let sameLead = !lead.isEmpty && lead.sameUnits((new as NSString).substring(to: newFirst.range.location))
                let sameTrail = !trail.isEmpty && trail.sameUnits((new as NSString).substring(from: NSMaxRange(newLast.range)))
                if sameTrail {
                    range.length -= trail.utf16.count
                    new = (new as NSString).substring(to: NSMaxRange(newLast.range))
                }
                if sameLead {
                    range.location += lead.utf16.count
                    range.length -= lead.utf16.count
                    new = (new as NSString).substring(from: newFirst.range.location)
                }
            }
            found.append(Change(range: range, new: new))
        }
        return found
    }

    /// Five words on each side, and more only while the same words repeat in the line.
    static func proposal(in original: String, _ change: Change) -> CorrectionProposal? {
        let words = CorrectionWords.of(original), keys = words.map(\.key), whole = original as NSString
        guard let first = words.firstIndex(where: { NSMaxRange($0.range) > change.range.location }) else { return nil }
        let end = words.firstIndex { $0.range.location >= NSMaxRange(change.range) } ?? words.count
        guard first < end else { return nil }
        func text(_ part: Range<Int>) -> String {
            guard !part.isEmpty else { return "" }
            let start = words[part.lowerBound].range.location
            return whole.substring(with: NSRange(location: start, length: NSMaxRange(words[part.upperBound - 1].range) - start))
        }
        var size = contextWords
        while true {
            let from = max(0, first - size), to = min(words.count, end + size)
            if places(of: Array(keys[from..<to]), in: keys).count == 1 || (from == 0 && to == words.count) {
                return CorrectionProposal(old: whole.substring(with: change.range), new: change.new,
                                          before: text(from..<first), after: text(end..<to))
            }
            size += 1
        }
    }

    /// Where the words of a proposal stand in a line, or nil unless there is exactly one such place.
    static func range(of proposal: CorrectionProposal, in line: String) -> NSRange? {
        let words = CorrectionWords.of(line)
        let before = CorrectionWords.of(proposal.before).map(\.key), old = CorrectionWords.of(proposal.old).map(\.key)
        let found = places(of: before + old + CorrectionWords.of(proposal.after).map(\.key), in: words.map(\.key))
        guard !old.isEmpty, found.count == 1 else { return nil }
        let start = words[found[0] + before.count].range.location
        return NSRange(location: start, length: NSMaxRange(words[found[0] + before.count + old.count - 1].range) - start)
    }

    private static func places(of wanted: [String], in keys: [String]) -> [Int] {
        guard !wanted.isEmpty, wanted.count <= keys.count else { return [] }
        return (0...keys.count - wanted.count).filter { start in wanted.indices.allSatisfy { keys[start + $0] == wanted[$0] } }
    }

    private static func hasWord(_ text: String) -> Bool { !CorrectionWords.of(text).isEmpty }

    private static func split(_ text: String) -> [(range: NSRange, text: String)] {
        pieces.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map {
            ($0.range, (text as NSString).substring(with: $0.range))
        }
    }

    /// The runs of pieces that differ. Equal pieces are matched as early as possible, so that deleting one of two
    /// equal words always reports the later one, whichever the learner chose.
    private static func runs(_ old: [String], _ new: [String]) -> [(old: Range<Int>, new: Range<Int>)] {
        // Swift takes two spellings of one vowel order as equal, and the server does not.
        let a = old.map { Array($0.utf16) }, b = new.map { Array($0.utf16) }
        var head = 0, tail = 0
        while head < a.count, head < b.count, a[head] == b[head] { head += 1 }
        while tail < a.count - head, tail < b.count - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] { tail += 1 }
        let x = Array(a[head..<a.count - tail]), y = Array(b[head..<b.count - tail])
        var common = Array(repeating: Array(repeating: 0, count: y.count + 1), count: x.count + 1)
        for i in x.indices.reversed() {
            for j in y.indices.reversed() {
                common[i][j] = x[i] == y[j] ? common[i + 1][j + 1] + 1 : max(common[i + 1][j], common[i][j + 1])
            }
        }
        var found: [(old: Range<Int>, new: Range<Int>)] = []
        var i = 0, j = 0, isOpen = false
        while i < x.count || j < y.count {
            if i < x.count, j < y.count, x[i] == y[j] { isOpen = false; i += 1; j += 1; continue }
            if !isOpen { found.append((head + i..<head + i, head + j..<head + j)); isOpen = true }
            let last = found.count - 1
            if j >= y.count || (i < x.count && common[i + 1][j] >= common[i][j + 1]) {
                i += 1
                found[last].old = found[last].old.lowerBound..<head + i
            } else {
                j += 1
                found[last].new = found[last].new.lowerBound..<head + j
            }
        }
        return found
    }
}

private extension String {
    func sameUnits(_ other: String) -> Bool { utf16.elementsEqual(other.utf16) }
}

/// The words that the learner holds, in one line of a book.
struct CorrectionPlace: Equatable, Sendable {
    /// Longer than this is not a mistake in the text, and the server refuses it.
    private static let longest = 512

    let reference: String
    /// From one, as on the website. It only helps a person find the page; the place is found by the words.
    let lineNumber: Int
    let text: String
    let selection: NSRange

    /// Nil when there is no word in the selection. Part of a word becomes the whole word.
    init?(reference: String, lineNumber: Int, text: String, selection: NSRange) {
        guard selection.location >= 0, NSMaxRange(selection) <= (text as NSString).length else { return nil }
        // The reader wraps every line in invisible direction marks, which the book does not have.
        let marks = Array(text.utf16.enumerated().lazy.filter { (0x202A...0x202E).contains($0.element) }.map(\.offset))
        let line = String(text.unicodeScalars.filter { !(0x202A...0x202E).contains($0.value) }.map(Character.init))
        let start = selection.location - marks.count { $0 < selection.location }
        let end = NSMaxRange(selection) - marks.count { $0 < NSMaxRange(selection) }
        let words = CorrectionWords.of(line).filter { $0.range.location < end && NSMaxRange($0.range) > start }
        guard let first = words.first, let last = words.last else { return nil }
        let range = NSRange(location: first.range.location, length: NSMaxRange(last.range) - first.range.location)
        guard (line as NSString).substring(with: range).unicodeScalars.count <= Self.longest else { return nil }
        self.reference = reference
        self.lineNumber = lineNumber
        self.text = line
        self.selection = range
    }

    /// The place inside the book: the library writes "בראשית, א, א", and the server has the title by itself.
    static func reference(_ reference: String?, in title: String) -> String {
        guard let reference else { return "" }
        guard reference.hasPrefix(title) else { return reference }
        let rest = reference.dropFirst(title.count)
        // "ברכות" is not the title in "ברכותיך, א".
        guard rest.first.map({ !$0.isLetter }) ?? true else { return reference }
        return rest.trimmingCharacters(in: CharacterSet(charactersIn: ", "))
    }

    var selected: String { (text as NSString).substring(with: selection) }
    var wordCount: Int { CorrectionWords.of(selected).count }

    /// The two words on each side, to show where it is.
    var surroundings: (before: String, after: String) {
        let whole = text as NSString, words = CorrectionWords.of(text)
        let before = words.filter { NSMaxRange($0.range) <= selection.location }.suffix(2)
        let after = words.filter { $0.range.location >= NSMaxRange(selection) }.prefix(2)
        return (before.first.map { whole.substring(with: NSRange(location: $0.range.location, length: selection.location - $0.range.location)) } ?? "",
                after.last.map { whole.substring(with: NSRange(location: NSMaxRange(selection), length: NSMaxRange($0.range) - NSMaxRange(selection))) } ?? "")
    }

    /// One word that stands twice in a row. The one mistake that is plain without asking the server.
    /// Across the end of a sentence it is not a mistake, and the server says the same.
    var isRepeatedWord: Bool {
        let words = CorrectionWords.of(text)
        guard wordCount == 1, let at = words.firstIndex(where: { $0.range == selection }) else { return false }
        func isRepeated(_ first: Int) -> Bool {
            guard first >= 0, first + 1 < words.count, words[first].key == words[first + 1].key else { return false }
            let start = NSMaxRange(words[first].range)
            let between = (text as NSString).substring(with: NSRange(location: start, length: words[first + 1].range.location - start))
            return between.unicodeScalars.allSatisfy { $0 == "\t" || $0 == "\u{05BE}" || $0.properties.generalCategory == .spaceSeparator }
        }
        return isRepeated(at - 1) || isRepeated(at)
    }

    func proposals(replacingWith new: String) -> [CorrectionProposal] {
        let new = new.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return CorrectionEdits.proposals(from: text, to: (text as NSString).replacingCharacters(in: selection, with: new))
    }
}

extension LibraryReaderRenderModel {
    /// The line of the book that a selection on the page is in, and the selection inside its text. Nil when it reaches
    /// into another line, or into the translation below the source, which is not ours to correct.
    ///
    /// A selection up to the edge of a line, as of its last word, takes along the invisible marks around the line and the
    /// line break after it. They are not of the text, so they are left out here.
    func sourceLine(of range: NSRange) -> (line: LibraryRenderedSegment, text: String, range: NSRange)? {
        guard mode != .translation, range.location >= 0, NSMaxRange(range) <= (text as NSString).length else { return nil }
        let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{202A}"..."\u{202E}"))
        let chosen = (text as NSString).substring(with: range).unicodeScalars
        guard let first = chosen.firstIndex(where: { !edges.contains($0) }),
              let last = chosen.lastIndex(where: { !edges.contains($0) }) else { return nil }
        let start = range.location + chosen[..<first].reduce(0) { $0 + $1.utf16.count }
        let end = start + chosen[first...last].reduce(0) { $0 + $1.utf16.count }
        guard let line = renderedSegments.first(where: { NSLocationInRange(start, $0.visualRange) }) else { return nil }
        let source = line.segment.sourceText.readerPlainText
        let inLine = NSRange(location: start - line.visualRange.location, length: end - start)
        guard NSMaxRange(inLine) <= (source as NSString).length else { return nil }
        return (line, source, inLine)
    }
}
